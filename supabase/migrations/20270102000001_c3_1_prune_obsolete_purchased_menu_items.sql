-- =============================================================================
-- Mise and Batch — C3.1 (Variante B): Limpieza selectiva de ítems de menú
-- comprados obsoletos al regenerar la lista
-- (Enmiendas ADR-003 y ADR-004, 2027-01-02)
-- =============================================================================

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

  -- 1. Eliminar todos los ítems pendientes de origen 'menu'
  DELETE FROM public.shopping_list_items
  WHERE household_id = p_household_id
    AND origin = 'menu'
    AND is_purchased = false;

  -- 2. Depurar ítems comprados de origen 'menu' cuya clave
  --    (nombre normalizado, familia de unidad) ya no exista en p_items
  DELETE FROM public.shopping_list_items AS s
  WHERE s.household_id = p_household_id
    AND s.origin = 'menu'
    AND s.is_purchased = true
    AND NOT EXISTS (
      SELECT 1
      FROM jsonb_array_elements(p_items) AS elem
      WHERE lower(btrim(elem ->> 'display_name')) = lower(btrim(s.display_name))
        AND CASE elem ->> 'canonical_unit'
          WHEN 'gramos' THEN 'weight'
          WHEN 'kilos' THEN 'weight'
          WHEN 'mililitros' THEN 'volume'
          WHEN 'litros' THEN 'volume'
          WHEN 'unidades' THEN 'units'
          WHEN 'cucharadas' THEN 'tablespoons'
          WHEN 'al_gusto' THEN 'to_taste'
          ELSE elem ->> 'canonical_unit'
        END = CASE s.canonical_unit
          WHEN 'gramos' THEN 'weight'
          WHEN 'kilos' THEN 'weight'
          WHEN 'mililitros' THEN 'volume'
          WHEN 'litros' THEN 'volume'
          WHEN 'unidades' THEN 'units'
          WHEN 'cucharadas' THEN 'tablespoons'
          WHEN 'al_gusto' THEN 'to_taste'
          ELSE s.canonical_unit
        END
    );

  -- 3. Insertar nuevos ítems pendientes de menú omitiendo los que ya existen
  --    como comprados vigentes (sin duplicar en pendientes)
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
  FROM jsonb_array_elements(p_items) AS elem
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.shopping_list_items AS s
    WHERE s.household_id = p_household_id
      AND s.origin = 'menu'
      AND s.is_purchased = true
      AND lower(btrim(s.display_name)) = lower(btrim(elem ->> 'display_name'))
      AND CASE s.canonical_unit
        WHEN 'gramos' THEN 'weight'
        WHEN 'kilos' THEN 'weight'
        WHEN 'mililitros' THEN 'volume'
        WHEN 'litros' THEN 'volume'
        WHEN 'unidades' THEN 'units'
        WHEN 'cucharadas' THEN 'tablespoons'
        WHEN 'al_gusto' THEN 'to_taste'
        ELSE s.canonical_unit
      END = CASE elem ->> 'canonical_unit'
        WHEN 'gramos' THEN 'weight'
        WHEN 'kilos' THEN 'weight'
        WHEN 'mililitros' THEN 'volume'
        WHEN 'litros' THEN 'volume'
        WHEN 'unidades' THEN 'units'
        WHEN 'cucharadas' THEN 'tablespoons'
        WHEN 'al_gusto' THEN 'to_taste'
        ELSE elem ->> 'canonical_unit'
      END
  );
END;
$$;

REVOKE ALL ON FUNCTION public.replace_pending_menu_items(uuid, jsonb)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.replace_pending_menu_items(uuid, jsonb)
TO authenticated;
