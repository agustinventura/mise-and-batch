-- =============================================================================
-- Mise and Batch — Slice 0 Schema (ADR-003, ADR-004, ADR-006)
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Funciones auxiliares
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_catalog
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.current_household_id()
RETURNS uuid
LANGUAGE sql
STABLE
SET search_path = public, pg_catalog
AS $$
  SELECT NULLIF(auth.jwt() -> 'app_metadata' ->> 'household_id', '')::uuid;
$$;

-- 2. Tablas del Slice 0 (7 tablas exactas, sin columnas especulativas)
CREATE TABLE public.households (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (char_length(btrim(name)) > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  display_name text NOT NULL CHECK (char_length(btrim(display_name)) > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, household_id)
);

CREATE TABLE public.recipes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  title text NOT NULL CHECK (char_length(btrim(title)) > 0),
  instructions text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, household_id)
);

CREATE TABLE public.recipe_ingredients (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  recipe_id uuid NOT NULL,
  household_id uuid NOT NULL,
  sort_order smallint NOT NULL CHECK (sort_order >= 0),
  name text NOT NULL CHECK (char_length(btrim(name)) > 0),
  canonical_unit text NOT NULL CHECK (
    canonical_unit IN (
      'unidades', 'gramos', 'kilos', 'mililitros', 'litros', 'cucharadas', 'al_gusto'
    )
  ),
  quantity numeric(12, 4),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (recipe_id, sort_order),
  FOREIGN KEY (recipe_id, household_id)
    REFERENCES public.recipes(id, household_id) ON DELETE CASCADE,
  CONSTRAINT chk_recipe_ingredients_quantity CHECK (
    (canonical_unit = 'al_gusto' AND quantity IS NULL)
    OR (canonical_unit <> 'al_gusto' AND quantity IS NOT NULL AND quantity > 0)
  )
);

CREATE TABLE public.dish_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  day_of_week smallint NOT NULL CHECK (day_of_week BETWEEN 1 AND 7),
  meal_slot text NOT NULL CHECK (
    meal_slot IN ('desayuno', 'almuerzo', 'merienda', 'cena')
  ),
  recipe_id uuid NOT NULL,
  multiplier numeric(2, 1) NOT NULL DEFAULT 1.0 CHECK (multiplier IN (0.5, 1.0, 2.0)),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, household_id),
  FOREIGN KEY (recipe_id, household_id)
    REFERENCES public.recipes(id, household_id) ON DELETE RESTRICT
);

CREATE TABLE public.dish_assignment_members (
  dish_assignment_id uuid NOT NULL,
  member_id uuid NOT NULL,
  household_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (dish_assignment_id, member_id),
  FOREIGN KEY (dish_assignment_id, household_id)
    REFERENCES public.dish_assignments(id, household_id) ON DELETE CASCADE,
  FOREIGN KEY (member_id, household_id)
    REFERENCES public.members(id, household_id) ON DELETE CASCADE
);

CREATE TABLE public.shopping_list_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  origin text NOT NULL CHECK (origin IN ('menu', 'free')),
  display_name text NOT NULL CHECK (char_length(btrim(display_name)) > 0),
  quantity numeric(12, 4),
  canonical_unit text,
  is_purchased boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT chk_shopping_items_origin_unit_qty CHECK (
    (origin = 'free' AND canonical_unit IS NULL AND quantity IS NULL)
    OR (
      origin = 'menu'
      AND canonical_unit IN (
        'unidades', 'gramos', 'kilos', 'mililitros', 'litros', 'cucharadas', 'al_gusto'
      )
      AND (
        (canonical_unit = 'al_gusto' AND quantity IS NULL)
        OR (canonical_unit <> 'al_gusto' AND quantity IS NOT NULL AND quantity > 0)
      )
    )
  )
);

-- 3. Índices
CREATE INDEX idx_members_household_id ON public.members(household_id);
CREATE INDEX idx_recipes_household_title ON public.recipes(household_id, title);
CREATE INDEX idx_recipe_ingredients_household_recipe
  ON public.recipe_ingredients(household_id, recipe_id, sort_order);
CREATE INDEX idx_dish_assignments_household_slot
  ON public.dish_assignments(household_id, day_of_week, meal_slot);
CREATE INDEX idx_dish_assignments_recipe_id ON public.dish_assignments(recipe_id);
CREATE INDEX idx_dish_assignment_members_household
  ON public.dish_assignment_members(household_id, dish_assignment_id);
CREATE INDEX idx_shopping_list_items_household_state
  ON public.shopping_list_items(household_id, is_purchased, origin);

-- 4. Triggers updated_at
CREATE TRIGGER trg_households_updated_at
  BEFORE UPDATE ON public.households
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER trg_members_updated_at
  BEFORE UPDATE ON public.members
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER trg_recipes_updated_at
  BEFORE UPDATE ON public.recipes
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER trg_recipe_ingredients_updated_at
  BEFORE UPDATE ON public.recipe_ingredients
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER trg_dish_assignments_updated_at
  BEFORE UPDATE ON public.dish_assignments
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER trg_shopping_list_items_updated_at
  BEFORE UPDATE ON public.shopping_list_items
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 5. REPLICA IDENTITY FULL y publicación Realtime (ADR-003, ADR-004)
ALTER TABLE public.recipes REPLICA IDENTITY FULL;
ALTER TABLE public.recipe_ingredients REPLICA IDENTITY FULL;
ALTER TABLE public.dish_assignments REPLICA IDENTITY FULL;
ALTER TABLE public.dish_assignment_members REPLICA IDENTITY FULL;
ALTER TABLE public.shopping_list_items REPLICA IDENTITY FULL;

ALTER PUBLICATION supabase_realtime ADD TABLE
  public.members,
  public.recipes,
  public.recipe_ingredients,
  public.dish_assignments,
  public.dish_assignment_members,
  public.shopping_list_items;

-- 6. Row-Level Security (ADR-006: bloqueo total a anon, aislamiento por household_id)
ALTER TABLE public.households ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recipe_ingredients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dish_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dish_assignment_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shopping_list_items ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.households, public.members, public.recipes,
  public.recipe_ingredients, public.dish_assignments,
  public.dish_assignment_members, public.shopping_list_items FROM anon;

CREATE POLICY households_select_own ON public.households
  FOR SELECT TO authenticated
  USING (id = public.current_household_id());

CREATE POLICY members_select_own ON public.members
  FOR SELECT TO authenticated
  USING (household_id = public.current_household_id());

CREATE POLICY recipes_all_own ON public.recipes
  FOR ALL TO authenticated
  USING (household_id = public.current_household_id())
  WITH CHECK (household_id = public.current_household_id());

CREATE POLICY recipe_ingredients_all_own ON public.recipe_ingredients
  FOR ALL TO authenticated
  USING (household_id = public.current_household_id())
  WITH CHECK (household_id = public.current_household_id());

CREATE POLICY dish_assignments_all_own ON public.dish_assignments
  FOR ALL TO authenticated
  USING (household_id = public.current_household_id())
  WITH CHECK (household_id = public.current_household_id());

CREATE POLICY dish_assignment_members_all_own ON public.dish_assignment_members
  FOR ALL TO authenticated
  USING (household_id = public.current_household_id())
  WITH CHECK (household_id = public.current_household_id());

CREATE POLICY shopping_list_items_all_own ON public.shopping_list_items
  FOR ALL TO authenticated
  USING (household_id = public.current_household_id())
  WITH CHECK (household_id = public.current_household_id());

-- 7. Cuatro funciones RPC transaccionales (SECURITY INVOKER, ADR-003)

-- 7.1. Guardar (crear o editar) receta + ingredientes con bloqueo FOR UPDATE (CU-02, CU-03.1, CU-03.3)
CREATE OR REPLACE FUNCTION public.save_recipe_with_ingredients(
  p_id uuid,
  p_household_id uuid,
  p_title text,
  p_instructions text,
  p_ingredients jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_catalog
AS $$
BEGIN
  IF p_household_id IS DISTINCT FROM public.current_household_id() THEN
    RAISE EXCEPTION 'FORBIDDEN_HOUSEHOLD' USING ERRCODE = '42501';
  END IF;

  IF p_ingredients IS NULL
     OR jsonb_typeof(p_ingredients) <> 'array'
     OR jsonb_array_length(p_ingredients) < 1 THEN
    RAISE EXCEPTION 'EMPTY_RECIPE_INGREDIENTS' USING ERRCODE = '22023';
  END IF;

  PERFORM 1
  FROM public.recipes
  WHERE id = p_id AND household_id = p_household_id
  FOR UPDATE;

  IF FOUND THEN
    IF EXISTS (
      SELECT 1
      FROM public.dish_assignments
      WHERE recipe_id = p_id AND household_id = p_household_id
    ) THEN
      RAISE EXCEPTION 'RECIPE_IN_USE' USING ERRCODE = '23503';
    END IF;

    UPDATE public.recipes
    SET title = p_title,
        instructions = COALESCE(p_instructions, '')
    WHERE id = p_id AND household_id = p_household_id;

    DELETE FROM public.recipe_ingredients
    WHERE recipe_id = p_id AND household_id = p_household_id;
  ELSE
    INSERT INTO public.recipes (id, household_id, title, instructions)
    VALUES (p_id, p_household_id, p_title, COALESCE(p_instructions, ''));
  END IF;

  INSERT INTO public.recipe_ingredients (
    id, recipe_id, household_id, sort_order, name, canonical_unit, quantity
  )
  SELECT
    COALESCE((elem ->> 'id')::uuid, gen_random_uuid()),
    p_id,
    p_household_id,
    (ord - 1)::smallint,
    elem ->> 'name',
    elem ->> 'canonical_unit',
    NULLIF(elem ->> 'quantity', '')::numeric(12, 4)
  FROM jsonb_array_elements(p_ingredients) WITH ORDINALITY AS t(elem, ord);
END;
$$;

-- 7.2. Añadir asignación de plato con 1..N miembros atómicamente (CU-04)
CREATE OR REPLACE FUNCTION public.add_dish_assignment_with_members(
  p_id uuid,
  p_household_id uuid,
  p_day_of_week smallint,
  p_meal_slot text,
  p_recipe_id uuid,
  p_multiplier numeric,
  p_member_ids uuid[]
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_catalog
AS $$
BEGIN
  IF p_household_id IS DISTINCT FROM public.current_household_id() THEN
    RAISE EXCEPTION 'FORBIDDEN_HOUSEHOLD' USING ERRCODE = '42501';
  END IF;

  IF p_member_ids IS NULL OR cardinality(p_member_ids) < 1 THEN
    RAISE EXCEPTION 'EMPTY_ASSIGNED_MEMBERS' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.dish_assignments (
    id, household_id, day_of_week, meal_slot, recipe_id, multiplier
  )
  VALUES (
    p_id, p_household_id, p_day_of_week, p_meal_slot, p_recipe_id, p_multiplier
  );

  INSERT INTO public.dish_assignment_members (
    dish_assignment_id, member_id, household_id
  )
  SELECT DISTINCT p_id, m_id, p_household_id
  FROM unnest(p_member_ids) AS m_id;
END;
$$;

-- 7.3. Sustituir solo los ítems pendientes de origen 'menu' (CU-06, CU-06.5, CU-10.4)
CREATE OR REPLACE FUNCTION public.replace_pending_menu_items(
  p_household_id uuid,
  p_items jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_catalog
AS $$
BEGIN
  IF p_household_id IS DISTINCT FROM public.current_household_id() THEN
    RAISE EXCEPTION 'FORBIDDEN_HOUSEHOLD' USING ERRCODE = '42501';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'INVALID_ITEMS_PAYLOAD' USING ERRCODE = '22023';
  END IF;

  DELETE FROM public.shopping_list_items
  WHERE household_id = p_household_id
    AND origin = 'menu'
    AND is_purchased = false;

  INSERT INTO public.shopping_list_items (
    id, household_id, origin, display_name, canonical_unit, quantity, is_purchased
  )
  SELECT
    COALESCE((elem ->> 'id')::uuid, gen_random_uuid()),
    p_household_id,
    'menu',
    elem ->> 'display_name',
    elem ->> 'canonical_unit',
    NULLIF(elem ->> 'quantity', '')::numeric(12, 4),
    false
  FROM jsonb_array_elements(p_items) AS elem;
END;
$$;

-- 7.4. Vaciar menú activo y limpiar únicamente los ítems comprados (CU-09.2)
CREATE OR REPLACE FUNCTION public.reset_active_menu_and_clear_purchased(
  p_household_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_catalog
AS $$
BEGIN
  IF p_household_id IS DISTINCT FROM public.current_household_id() THEN
    RAISE EXCEPTION 'FORBIDDEN_HOUSEHOLD' USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.dish_assignments
  WHERE household_id = p_household_id;

  DELETE FROM public.shopping_list_items
  WHERE household_id = p_household_id
    AND is_purchased = true;
END;
$$;

REVOKE ALL ON FUNCTION
  public.save_recipe_with_ingredients(uuid, uuid, text, text, jsonb),
  public.add_dish_assignment_with_members(uuid, uuid, smallint, text, uuid, numeric, uuid[]),
  public.replace_pending_menu_items(uuid, jsonb),
  public.reset_active_menu_and_clear_purchased(uuid)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
  public.save_recipe_with_ingredients(uuid, uuid, text, text, jsonb),
  public.add_dish_assignment_with_members(uuid, uuid, smallint, text, uuid, numeric, uuid[]),
  public.replace_pending_menu_items(uuid, jsonb),
  public.reset_active_menu_and_clear_purchased(uuid)
TO authenticated;
