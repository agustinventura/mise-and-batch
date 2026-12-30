-- =============================================================================
-- Mise and Batch — C1.1: Clasificación de recetas por franja de comida
-- (Enmienda ADR-003 2026-12-30)
-- =============================================================================

-- 1. Columna aditiva meal_slots en public.recipes (mantiene las 7 tablas)
ALTER TABLE public.recipes
  ADD COLUMN meal_slots text[] NOT NULL DEFAULT ARRAY['almuerzo']::text[];

ALTER TABLE public.recipes
  ADD CONSTRAINT chk_recipes_meal_slots CHECK (
    cardinality(meal_slots) BETWEEN 1 AND 4
    AND meal_slots <@ ARRAY['desayuno', 'almuerzo', 'merienda', 'cena']::text[]
    AND array_position(meal_slots, NULL) IS NULL
  );

-- Retirar default transitorio para exigir clasificación explícita en altas
ALTER TABLE public.recipes
  ALTER COLUMN meal_slots DROP DEFAULT;

-- 2. Reemplazar RPC save_recipe_with_ingredients evitando sobrecarga en PostgREST
DROP FUNCTION public.save_recipe_with_ingredients(uuid, uuid, text, text, jsonb);

CREATE OR REPLACE FUNCTION public.save_recipe_with_ingredients(
  p_id uuid,
  p_household_id uuid,
  p_title text,
  p_instructions text,
  p_meal_slots text[],
  p_ingredients jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_catalog
AS $$
DECLARE
  v_normalized_meal_slots text[];
BEGIN
  IF p_household_id IS DISTINCT FROM public.current_household_id() THEN
    RAISE EXCEPTION 'FORBIDDEN_HOUSEHOLD' USING ERRCODE = '42501';
  END IF;

  IF p_meal_slots IS NULL
     OR cardinality(p_meal_slots) < 1
     OR array_position(p_meal_slots, NULL) IS NOT NULL
     OR NOT (p_meal_slots <@ ARRAY['desayuno', 'almuerzo', 'merienda', 'cena']::text[]) THEN
    RAISE EXCEPTION 'INVALID_RECIPE_MEAL_SLOTS' USING ERRCODE = '22023';
  END IF;

  -- Deduplicar y normalizar en orden canónico de la jornada
  SELECT array_agg(slot ORDER BY ord)
  INTO v_normalized_meal_slots
  FROM (
    SELECT DISTINCT s.slot,
      CASE s.slot
        WHEN 'desayuno' THEN 0
        WHEN 'almuerzo' THEN 1
        WHEN 'merienda' THEN 2
        WHEN 'cena' THEN 3
      END AS ord
    FROM unnest(p_meal_slots) AS s(slot)
  ) AS normalized;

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
        instructions = COALESCE(p_instructions, ''),
        meal_slots = v_normalized_meal_slots
    WHERE id = p_id AND household_id = p_household_id;

    DELETE FROM public.recipe_ingredients
    WHERE recipe_id = p_id AND household_id = p_household_id;
  ELSE
    INSERT INTO public.recipes (id, household_id, title, instructions, meal_slots)
    VALUES (
      p_id,
      p_household_id,
      p_title,
      COALESCE(p_instructions, ''),
      v_normalized_meal_slots
    );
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

REVOKE ALL ON FUNCTION
  public.save_recipe_with_ingredients(uuid, uuid, text, text, text[], jsonb)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
  public.save_recipe_with_ingredients(uuid, uuid, text, text, text[], jsonb)
TO authenticated;
