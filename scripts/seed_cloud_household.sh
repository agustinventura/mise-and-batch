#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CREDS_FILE="$ROOT_DIR/config/supabase-credentials.json"
BOOTSTRAP_FILE="$ROOT_DIR/config/bootstrap.json"

for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: falta el comando requerido '$cmd'." >&2
    exit 1
  fi
done

for file in "$CREDS_FILE" "$BOOTSTRAP_FILE"; do
  if [[ ! -f "$file" ]]; then
    echo "Error: no existe $file. Crea el archivo a partir de su plantilla *.example.json." >&2
    exit 1
  fi
done

SUPABASE_URL="$(jq -r '.SUPABASE_URL // empty' "$CREDS_FILE")"
SUPABASE_URL="${SUPABASE_URL%/}"
HOUSEHOLD_ID="$(jq -r '.BOOTSTRAP_HOUSEHOLD_ID // empty' "$BOOTSTRAP_FILE")"
TECH_EMAIL="$(jq -r '.BOOTSTRAP_TECH_EMAIL // empty' "$BOOTSTRAP_FILE")"
TECH_PASSWORD="$(jq -r '.BOOTSTRAP_TECH_PASSWORD // empty' "$BOOTSTRAP_FILE")"

if [[ -z "$SUPABASE_URL" || -z "$HOUSEHOLD_ID" || -z "$TECH_EMAIL" || -z "$TECH_PASSWORD" ]]; then
  echo "Error: faltan campos obligatorios en los archivos JSON de config/." >&2
  exit 1
fi

if [[ -z "${SUPABASE_SERVICE_ROLE_KEY:-}" ]]; then
  read -rsp "Introduce Secret Key (sb_secret_...) o SUPABASE_SERVICE_ROLE_KEY (no se guardará en disco): " SUPABASE_SERVICE_ROLE_KEY
  echo
fi

if [[ -z "${SUPABASE_SERVICE_ROLE_KEY:-}" ]]; then
  echo "Error: SUPABASE_SERVICE_ROLE_KEY no puede estar vacía." >&2
  exit 1
fi

trap 'unset SUPABASE_SERVICE_ROLE_KEY TECH_PASSWORD' EXIT

AUTH_HEADERS=(-H "apikey: ${SUPABASE_SERVICE_ROLE_KEY}")
if [[ "$SUPABASE_SERVICE_ROLE_KEY" != sb_secret_* ]]; then
  AUTH_HEADERS+=(-H "Authorization: Bearer ${SUPABASE_SERVICE_ROLE_KEY}")
fi

HOUSEHOLD_NAME="${SEED_HOUSEHOLD_NAME:-Casa}"
MEMBER_1_ID="${SEED_MEMBER_1_ID:-22222222-2222-4222-8222-222222222221}"
MEMBER_1_NAME="${SEED_MEMBER_1_NAME:-Agustín}"
MEMBER_2_ID="${SEED_MEMBER_2_ID:-22222222-2222-4222-8222-222222222222}"
MEMBER_2_NAME="${SEED_MEMBER_2_NAME:-María}"

# 1. Crear o actualizar cuenta técnica con app_metadata.household_id
USERS_JSON="$(curl -fsS --max-time 15 \
  "${AUTH_HEADERS[@]}" \
  "${SUPABASE_URL}/auth/v1/admin/users?page=1&per_page=1000")"

EXISTING_USER_ID="$(printf '%s' "$USERS_JSON" | jq -r --arg email "$TECH_EMAIL" '(.users // [])[] | select(.email == $email) | .id' | head -n 1)"

USER_PAYLOAD="$(jq -n \
  --arg email "$TECH_EMAIL" \
  --arg password "$TECH_PASSWORD" \
  --arg hid "$HOUSEHOLD_ID" \
  '{email: $email, password: $password, email_confirm: true, app_metadata: {household_id: $hid}}')"

if [[ -n "$EXISTING_USER_ID" ]]; then
  curl -fsS --max-time 15 -X PUT \
    "${AUTH_HEADERS[@]}" \
    -H "Content-Type: application/json" \
    -d "$USER_PAYLOAD" \
    "${SUPABASE_URL}/auth/v1/admin/users/${EXISTING_USER_ID}" >/dev/null
  echo "Cuenta técnica actualizada con household_id=${HOUSEHOLD_ID}."
else
  curl -fsS --max-time 15 -X POST \
    "${AUTH_HEADERS[@]}" \
    -H "Content-Type: application/json" \
    -d "$USER_PAYLOAD" \
    "${SUPABASE_URL}/auth/v1/admin/users" >/dev/null
  echo "Cuenta técnica creada con household_id=${HOUSEHOLD_ID}."
fi

# 2. Upsert idempotente no destructivo de hogar y 2 miembros iniciales
HOUSEHOLD_PAYLOAD="$(jq -n --arg id "$HOUSEHOLD_ID" --arg name "$HOUSEHOLD_NAME" '[{id: $id, name: $name}]')"
curl -fsS --max-time 15 -X POST \
  "${AUTH_HEADERS[@]}" \
  -H "Content-Type: application/json" \
  -H "Prefer: resolution=ignore-duplicates" \
  -d "$HOUSEHOLD_PAYLOAD" \
  "${SUPABASE_URL}/rest/v1/households" >/dev/null

MEMBERS_PAYLOAD="$(jq -n \
  --arg hid "$HOUSEHOLD_ID" \
  --arg m1id "$MEMBER_1_ID" \
  --arg m1name "$MEMBER_1_NAME" \
  --arg m2id "$MEMBER_2_ID" \
  --arg m2name "$MEMBER_2_NAME" \
  '[{id: $m1id, household_id: $hid, display_name: $m1name}, {id: $m2id, household_id: $hid, display_name: $m2name}]')"
curl -fsS --max-time 15 -X POST \
  "${AUTH_HEADERS[@]}" \
  -H "Content-Type: application/json" \
  -H "Prefer: resolution=ignore-duplicates" \
  -d "$MEMBERS_PAYLOAD" \
  "${SUPABASE_URL}/rest/v1/members" >/dev/null

echo "Seed Cloud idempotente completado sin modificar recetas, menú ni lista."
