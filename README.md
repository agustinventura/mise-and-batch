# Mise and Batch

Aplicación móvil de planificación semanal de menús y compra compartida para hogares, construida como **Walking Skeleton (Slice 0)** con Flutter, Dart 3 y Supabase.

## Estado actual

- **Slice activo:** Slice 0 (*Walking Skeleton* — *dogfooding* doméstico en 2 móviles Android).
- **Fase 0:** `T0.1`–`T0.11` cerradas (`[x]`); `T0.12` (*scaffolding*, CI y base de despliegue) en curso (`[~]`).
- **Consulta el mapa completo de tareas en:** [docs/slice-0/backlog.md](docs/slice-0/backlog.md).

## Stack y arquitectura

- **Cliente:** Flutter (`stable`) + Dart 3 puro en el núcleo, Material 3 vertical (*portrait*), `minSdk = 26` (Android únicamente en el Slice 0).
- **Estado y navegación:** `flutter_riverpod` (`^2.6.1` manual, sin `build_runner`), `go_router` (`^14.6.0` manual) y `shared_preferences` (`^2.3.0`).
- **Backend y sincronización:** Supabase (PostgreSQL con 7 tablas, RLS activo por `household_id`, 4 RPCs `SECURITY INVOKER` y Realtime).
- **Arquitectura:** Monolito modular hexagonal con 5 módulos acíclicos bajo `lib/src/` (`shared ← household ← recipes ← weekly_menu ← shopping_list`) y raíz de composición en `lib/app/`.

## Prerrequisitos locales

- [mise](https://mise.jdx.dev/) para instalar las versiones fijadas en [mise.toml](mise.toml) (`flutter 3.50.4`, `java temurin-21`, `supabase 3.8.0`).
- **Docker** activo y accesible para tu usuario (requerido para `supabase start` y pruebas de Nivel 3).
- **Android SDK** (`platform-tools`, `build-tools`, `adb`, imagen `x86_64` API 34+ y AVD con KVM) para compilar el `.apk` y ejecutar Nivel 4 (`integration_test/`).

## Arranque rápido en local

```bash
# 1. Instalar herramientas fijadas y dependencias Dart/Flutter
mise trust && mise install
mise exec -- flutter pub get

# 2. Levantar Supabase local, aplicar migraciones/seed y generar JSON locales ignorados por Git
./scripts/setup_local_env.sh
```

El script genera `config/supabase-credentials.local.json` y `config/bootstrap.local.json` (excluidos de Git en `.gitignore`).

## Pruebas y guardrails

### Verificación rápida (formato, análisis estático, G1–G5, Niveles 1 y 2)

```bash
dart format --output=none --set-exit-if-changed . && \
dart analyze --fatal-infos --fatal-warnings && \
flutter test --exclude-tags integration
```

### Integración con PostgreSQL local, RLS y Realtime (Nivel 3)

```bash
flutter test --tags integration
```

### Suite E2E automatizada en Android (Nivel 4)

```bash
adb reverse tcp:54321 tcp:54321
flutter test integration_test/ \
  --dart-define-from-file=config/supabase-credentials.local.json \
  --dart-define-from-file=config/bootstrap.local.json
```

## Despliegue privado en los 2 móviles Android (dogfooding)

> Este repositorio es público. Los binarios `.apk` de *dogfooding* incluyen `config/bootstrap.json`, por lo que está **prohibido** subirlos a GitHub Releases o a artefactos públicos de CI.

1. Crea `config/supabase-credentials.json` y `config/bootstrap.json` a partir de sus plantillas `config/*.example.json`.
2. Ejecuta el *seed* idempotente en Supabase Cloud (lee `SUPABASE_SERVICE_ROLE_KEY` solo en memoria, nunca en disco):
   ```bash
   ./scripts/seed_cloud_household.sh
   ```
3. Genera una única vez tu keystore persistente fuera de Git y crea `config/key.properties` apuntando a `storeFile=config/upload-keystore.jks` (mantiene intacto el perfil local `CU-01` entre actualizaciones).
4. Verifica que el proyecto Cloud no esté pausado en Free Tier:
   ```bash
   ./scripts/check_cloud_health.sh
   ```
5. Compila e instala *in-place* por USB/ADB Wi-Fi o red LAN doméstica:
   ```bash
   ./scripts/build_dogfood_apk.sh
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

## Gestión del proyecto

La forma de trabajo, los estados (`[ ]`, `[~]`, `[x]`), el flujo híbrido secuencial/paralelo con *git worktrees*, las fichas de tarea *just-in-time* (`docs/slice-0/tasks/`) y las convenciones de commits (*Conventional Commits* en español) se rigen por [docs/project-management.md](docs/project-management.md).

## Documentación clave

- [Gestión del proyecto](docs/project-management.md)
- [Definición funcional del Slice 0](docs/product/slice-0-definition.md)
- [Índice de ADRs (ADR-001 a ADR-010)](docs/adrs/README.md)
- [Especificación técnica del Slice 0](docs/slice-0/tech-spec.md)
- [Backlog maestro del Slice 0](docs/slice-0/backlog.md)
- [Guía para agentes de IA](AGENTS.md)
