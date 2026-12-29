#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CREDS_FILE="$ROOT_DIR/config/supabase-credentials.json"

for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: falta el comando requerido '$cmd'." >&2
    exit 1
  fi
done

if [[ ! -f "$CREDS_FILE" ]]; then
  echo "Error: no existe $CREDS_FILE." >&2
  exit 1
fi

SUPABASE_URL="$(jq -r '.SUPABASE_URL // empty' "$CREDS_FILE")"
SUPABASE_URL="${SUPABASE_URL%/}"
SUPABASE_ANON_KEY="$(jq -r '.SUPABASE_ANON_KEY // empty' "$CREDS_FILE")"

if [[ -z "$SUPABASE_URL" || -z "$SUPABASE_ANON_KEY" ]]; then
  echo "Error: SUPABASE_URL o SUPABASE_ANON_KEY vacíos en $CREDS_FILE." >&2
  exit 1
fi

HTTP_CODE="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
  -H "apikey: ${SUPABASE_ANON_KEY}" \
  "${SUPABASE_URL}/auth/v1/health" || echo "000")"

if [[ "$HTTP_CODE" == "200" ]]; then
  echo "OK: Supabase Cloud responde HTTP 200."
  exit 0
fi

echo "AVISO: Supabase Cloud devolvió HTTP ${HTTP_CODE}. Es posible que el proyecto esté pausado tras >7 días de inactividad en Free Tier; reactívalo en el panel de Supabase." >&2
exit 1
