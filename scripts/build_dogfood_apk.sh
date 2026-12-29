#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

REQUIRED_FILES=(
  "config/key.properties"
  "config/upload-keystore.jks"
  "config/supabase-credentials.json"
  "config/bootstrap.json"
)

for file in "${REQUIRED_FILES[@]}"; do
  if [[ ! -f "$ROOT_DIR/$file" ]]; then
    echo "Error: falta el archivo obligatorio '$file'." >&2
    exit 1
  fi
done

flutter build apk --release \
  --dart-define-from-file=config/supabase-credentials.json \
  --dart-define-from-file=config/bootstrap.json

APK_PATH="build/app/outputs/flutter-apk/app-release.apk"
echo "APK compilado en: ${APK_PATH}"
echo "Para instalar o actualizar in-place (conservando CU-01):"
echo "  adb install -r ${APK_PATH}"
echo "AVISO DE SEGURIDAD: el APK contiene config/bootstrap.json; NO lo subas a GitHub Releases ni a artefactos públicos."
