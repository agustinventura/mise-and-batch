#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: falta el comando requerido '$1'." >&2
    exit 1
  fi
}

require_cmd supabase
require_cmd jq

if ! supabase status >/dev/null 2>&1; then
  echo "Arrancando entorno local de Supabase..."
  supabase start
else
  echo "Reiniciando base de datos local con migraciones y seed.sql..."
  supabase db reset
fi

STATUS_JSON="$(supabase status --output json)"
API_URL="$(printf '%s' "$STATUS_JSON" | jq -r '.API_URL // .api_url // empty')"
ANON_KEY="$(printf '%s' "$STATUS_JSON" | jq -r '.ANON_KEY // .anon_key // .PUBLISHABLE_KEY // .publishable_key // empty')"

if [[ -z "$API_URL" || -z "$ANON_KEY" ]]; then
  echo "Error: no se pudo extraer API_URL o ANON_KEY desde 'supabase status --output json'." >&2
  exit 1
fi

mkdir -p "$ROOT_DIR/config"

jq -n \
  --arg url "$API_URL" \
  --arg key "$ANON_KEY" \
  '{SUPABASE_URL: $url, SUPABASE_ANON_KEY: $key}' \
  > "$ROOT_DIR/config/supabase-credentials.local.json"

jq -n \
  --arg hid "11111111-1111-4111-8111-111111111111" \
  --arg email "dogfood-local@miseandbatch.local" \
  --arg pass "local-dogfood-pass-2026" \
  '{BOOTSTRAP_HOUSEHOLD_ID: $hid, BOOTSTRAP_TECH_EMAIL: $email, BOOTSTRAP_TECH_PASSWORD: $pass}' \
  > "$ROOT_DIR/config/bootstrap.local.json"

echo "Entorno local listo:"
echo "  - config/supabase-credentials.local.json"
echo "  - config/bootstrap.local.json"
