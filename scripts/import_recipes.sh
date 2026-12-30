#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
USE_LOCAL=0
DRY_RUN=0
RECIPES_FILE=""

usage() {
  cat <<'EOF'
Uso: ./scripts/import_recipes.sh [--local] [--dry-run] [ruta_json]

Opciones:
  --local    Usa config/supabase-credentials.local.json y config/bootstrap.local.json.
  --dry-run  Solo valida el archivo JSON sin autenticar ni escribir en Supabase.
  -h, --help Muestra esta ayuda.

Por defecto lee config/dogfood-recipes.json y apunta a Supabase Cloud.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --local)
      USE_LOCAL=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "Error: opción desconocida '$1'." >&2
      usage >&2
      exit 1
      ;;
    *)
      if [[ -n "$RECIPES_FILE" ]]; then
        echo "Error: solo se admite una ruta de archivo JSON." >&2
        exit 1
      fi
      RECIPES_FILE="$1"
      shift
      ;;
  esac
done

if [[ $# -gt 0 ]]; then
  if [[ -n "$RECIPES_FILE" ]]; then
    echo "Error: demasiados argumentos." >&2
    exit 1
  fi
  RECIPES_FILE="$1"
fi

if [[ -z "$RECIPES_FILE" ]]; then
  RECIPES_FILE="$ROOT_DIR/config/dogfood-recipes.json"
elif [[ "$RECIPES_FILE" != /* ]]; then
  RECIPES_FILE="$ROOT_DIR/$RECIPES_FILE"
fi

for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: falta el comando requerido '$cmd'." >&2
    exit 1
  fi
done

if [[ ! -f "$RECIPES_FILE" ]]; then
  echo "Error: no existe el archivo de recetas '$RECIPES_FILE'." >&2
  exit 1
fi

# Validación estructural estricta acorde a supabase/migrations/20261227000001_slice0_schema.sql
VALIDATION_ERROR="$(jq -r '
  def is_uuid:
    (type == "string") and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
  def trimmed:
    gsub("^\\s+|\\s+$"; "");
  def valid_units:
    ["unidades", "gramos", "kilos", "mililitros", "litros", "cucharadas", "al_gusto"];
  def valid_meal_slots:
    ["desayuno", "almuerzo", "merienda", "cena"];
  def positive_decimal:
    (type == "string") and test("^[0-9]+(\\.[0-9]{1,4})?$") and ((tonumber) > 0);

  if (type != "object") or ((.recipes | type) != "array") or ((.recipes | length) == 0) then
    "La raíz debe ser un objeto con un array .recipes no vacío."
  else
    .recipes as $recipes
    | ([ $recipes[] | .id ] | if (length != (unique | length)) then "Hay IDs de receta duplicados." else empty end),
      ([ $recipes[] | (.title | if type == "string" then trimmed else "" end) ] | if (length != (unique | length)) then "Hay títulos de receta duplicados." else empty end),
      (
        $recipes | to_entries[] | .key as $ri | .value as $r
        | if ($r.id | is_uuid | not) then
            "Receta [\($ri)]: id UUID inválido (\($r.id // "null"))."
          elif (($r.title | type) != "string") or (($r.title | trimmed | length) == 0) then
            "Receta [\($ri)]: title vacío o inválido."
          elif (($r.instructions // "") | type) != "string" then
            "Receta \"\($r.title)\": instructions debe ser string."
          elif (($r.meal_slots | type) != "array") or (($r.meal_slots | length) < 1) or (($r.meal_slots | length) > 4) then
            "Receta \"\($r.title)\": meal_slots debe ser un array de entre 1 y 4 franjas."
          elif ($r.meal_slots | length) != ($r.meal_slots | unique | length) then
            "Receta \"\($r.title)\": meal_slots contiene franjas duplicadas."
          elif ([$r.meal_slots[] | ((type == "string") and ((valid_meal_slots | index(.)) != null))] | all) | not then
            "Receta \"\($r.title)\": meal_slots contiene valores inválidos (admitidos: desayuno, almuerzo, merienda, cena)."
          elif (($r.ingredients | type) != "array") or (($r.ingredients | length) == 0) then
            "Receta \"\($r.title)\": debe tener al menos un ingrediente."
          else
            $r.ingredients | to_entries[] | .key as $ii | .value as $ing
            | if (($ing.id // "") != "") and ($ing.id | is_uuid | not) then
                "Receta \"\($r.title)\" ingrediente [\($ii)]: id UUID inválido."
              elif (($ing.name | type) != "string") or (($ing.name | trimmed | length) == 0) then
                "Receta \"\($r.title)\" ingrediente [\($ii)]: name vacío o inválido."
              elif (valid_units | index($ing.canonical_unit)) == null then
                "Receta \"\($r.title)\" ingrediente \"\($ing.name)\": canonical_unit inválida (\($ing.canonical_unit // "null"))."
              elif ($ing.canonical_unit == "al_gusto") and ($ing.quantity != null) then
                "Receta \"\($r.title)\" ingrediente \"\($ing.name)\": al_gusto exige quantity=null."
              elif ($ing.canonical_unit != "al_gusto") and (($ing.quantity | positive_decimal) | not) then
                "Receta \"\($r.title)\" ingrediente \"\($ing.name)\": quantity debe ser string decimal positiva (hasta 4 decimales)."
              else empty end
          end
      )
  end
' "$RECIPES_FILE")"

if [[ -n "$VALIDATION_ERROR" ]]; then
  echo "Error de validación en $RECIPES_FILE:" >&2
  echo "$VALIDATION_ERROR" >&2
  exit 1
fi

TOTAL_RECIPES="$(jq '.recipes | length' "$RECIPES_FILE")"
TOTAL_INGREDIENTS="$(jq '[.recipes[].ingredients | length] | add' "$RECIPES_FILE")"
echo "Validación OK: ${TOTAL_RECIPES} recetas y ${TOTAL_INGREDIENTS} ingredientes en $(basename "$RECIPES_FILE")."

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "Modo --dry-run: no se ha realizado ninguna petición a Supabase."
  exit 0
fi

if [[ "$USE_LOCAL" -eq 1 ]]; then
  CREDS_FILE="$ROOT_DIR/config/supabase-credentials.local.json"
  BOOTSTRAP_FILE="$ROOT_DIR/config/bootstrap.local.json"
  TARGET_LABEL="local"
else
  CREDS_FILE="$ROOT_DIR/config/supabase-credentials.json"
  BOOTSTRAP_FILE="$ROOT_DIR/config/bootstrap.json"
  TARGET_LABEL="Cloud"
fi

for file in "$CREDS_FILE" "$BOOTSTRAP_FILE"; do
  if [[ ! -f "$file" ]]; then
    echo "Error: no existe $file." >&2
    exit 1
  fi
done

SUPABASE_URL="$(jq -r '.SUPABASE_URL // empty' "$CREDS_FILE")"
SUPABASE_URL="${SUPABASE_URL%/}"
SUPABASE_ANON_KEY="$(jq -r '.SUPABASE_ANON_KEY // empty' "$CREDS_FILE")"
HOUSEHOLD_ID="$(jq -r '.BOOTSTRAP_HOUSEHOLD_ID // empty' "$BOOTSTRAP_FILE")"
TECH_EMAIL="$(jq -r '.BOOTSTRAP_TECH_EMAIL // empty' "$BOOTSTRAP_FILE")"
TECH_PASSWORD="$(jq -r '.BOOTSTRAP_TECH_PASSWORD // empty' "$BOOTSTRAP_FILE")"
ACCESS_TOKEN=""
RESP_BODY_FILE="$(mktemp)"

trap 'rm -f "$RESP_BODY_FILE"; unset SUPABASE_ANON_KEY TECH_PASSWORD ACCESS_TOKEN' EXIT

if [[ -z "$SUPABASE_URL" || -z "$SUPABASE_ANON_KEY" || -z "$HOUSEHOLD_ID" || -z "$TECH_EMAIL" || -z "$TECH_PASSWORD" ]]; then
  echo "Error: faltan campos obligatorios en los archivos JSON de config/." >&2
  exit 1
fi

# 1. Autenticación silenciosa con la cuenta técnica del hogar
AUTH_PAYLOAD="$(jq -n --arg email "$TECH_EMAIL" --arg password "$TECH_PASSWORD" '{email: $email, password: $password}')"
AUTH_HTTP="$(curl -sS -o "$RESP_BODY_FILE" -w '%{http_code}' --max-time 15 \
  -X POST "${SUPABASE_URL}/auth/v1/token?grant_type=password" \
  -H "apikey: ${SUPABASE_ANON_KEY}" \
  -H "Content-Type: application/json" \
  -d "$AUTH_PAYLOAD")"

if [[ "$AUTH_HTTP" -lt 200 || "$AUTH_HTTP" -ge 300 ]]; then
  echo "Error al autenticar en Supabase ${TARGET_LABEL} (HTTP ${AUTH_HTTP})." >&2
  exit 1
fi

ACCESS_TOKEN="$(jq -r '.access_token // empty' "$RESP_BODY_FILE")"
if [[ -z "$ACCESS_TOKEN" ]]; then
  echo "Error: respuesta de autenticación sin access_token." >&2
  exit 1
fi

# 2. Importación idempotente receta a receta vía RPC save_recipe_with_ingredients
SAVED_COUNT=0
SKIPPED_IN_USE=0

while IFS= read -r recipe_json; do
  TITLE="$(printf '%s' "$recipe_json" | jq -r '.title')"
  RPC_PAYLOAD="$(printf '%s' "$recipe_json" | jq --arg hid "$HOUSEHOLD_ID" '{
    p_id: .id,
    p_household_id: $hid,
    p_title: .title,
    p_instructions: (.instructions // ""),
    p_meal_slots: .meal_slots,
    p_ingredients: .ingredients
  }')"

  HTTP_CODE="$(curl -sS -o "$RESP_BODY_FILE" -w '%{http_code}' --max-time 15 \
    -X POST "${SUPABASE_URL}/rest/v1/rpc/save_recipe_with_ingredients" \
    -H "apikey: ${SUPABASE_ANON_KEY}" \
    -H "Authorization: Bearer ${ACCESS_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$RPC_PAYLOAD")"

  if [[ "$HTTP_CODE" -ge 200 && "$HTTP_CODE" -lt 300 ]]; then
    SAVED_COUNT=$((SAVED_COUNT + 1))
    continue
  fi

  PG_CODE="$(jq -r '.code // empty' "$RESP_BODY_FILE" 2>/dev/null || true)"
  PG_MSG="$(jq -r '.message // empty' "$RESP_BODY_FILE" 2>/dev/null || true)"

  if [[ "$PG_CODE" == "23503" ]]; then
    echo "AVISO: omitida \"${TITLE}\" porque está en uso en el menú activo (23503)." >&2
    SKIPPED_IN_USE=$((SKIPPED_IN_USE + 1))
    continue
  fi

  echo "Error al guardar \"${TITLE}\" (HTTP ${HTTP_CODE}, code=${PG_CODE:-desconocido}): ${PG_MSG:-sin detalle}" >&2
  exit 1
done < <(jq -c '.recipes[]' "$RECIPES_FILE")

# 3. Verificación de total en el hogar
CHECK_HTTP="$(curl -sS -o "$RESP_BODY_FILE" -w '%{http_code}' --max-time 15 \
  -H "apikey: ${SUPABASE_ANON_KEY}" \
  -H "Authorization: Bearer ${ACCESS_TOKEN}" \
  "${SUPABASE_URL}/rest/v1/recipes?select=id&household_id=eq.${HOUSEHOLD_ID}")"

if [[ "$CHECK_HTTP" -ge 200 && "$CHECK_HTTP" -lt 300 ]]; then
  REMOTE_TOTAL="$(jq 'length' "$RESP_BODY_FILE")"
  echo "Importación en Supabase ${TARGET_LABEL} completada: ${SAVED_COUNT} guardadas, ${SKIPPED_IN_USE} omitidas (en uso). Total en el hogar: ${REMOTE_TOTAL} recetas."
else
  echo "Importación completada: ${SAVED_COUNT} guardadas, ${SKIPPED_IN_USE} omitidas (en uso). Aviso: no se pudo leer el total final (HTTP ${CHECK_HTTP})." >&2
fi
