# AGENTS.md — Índice operativo para agentes de IA

## 1. Fuentes de verdad y precedencia

Lee antes de editar; en caso de divergencia prevalece este orden:

1. [docs/product/slice-0-definition.md](docs/product/slice-0-definition.md) — verdad funcional (`CU-01`–`CU-10`).
2. [docs/adrs/README.md](docs/adrs/README.md) — decisiones arquitectónicas aprobadas (`ADR-001`–`ADR-010`).
3. [docs/slice-0/tech-spec.md](docs/slice-0/tech-spec.md) — contratos Dart, SQL, sync, UI y *file ownership*.
4. [docs/slice-0/tasks/](docs/slice-0/tasks/) — ficha activa *just-in-time* de la tarea asignada.

Gobernanza, estados (`[ ]` / `[~]` / `[x]`), paralelismo y commits en español: [docs/project-management.md](docs/project-management.md).
Cambios de alcance urgentes del slice activo: requieren ficha `C<fase>.<n>` con aprobación humana explícita y cascada documental previa en las fuentes de verdad (nunca como incidencia `I<fase>.<n>` ni directos a código).
Estado maestro del slice: [docs/slice-0/backlog.md](docs/slice-0/backlog.md).

## 2. Arquitectura y DAG modular

Monolito modular Flutter (único `pubspec.yaml`, Android en Slice 0):

- `lib/main.dart` y `lib/app/` — única raíz de composición (`ProviderScope` overrides, `GoRouter`, bootstrap y barrera global).
- `lib/src/<modulo>/{domain,application,infrastructure,presentation}/` — `domain` y `application` son Dart 3 puro; todos los puertos (*ports*) viven en `application/ports/` (prohibidos en `domain/`).
- DAG estricto: `shared ← household ← recipes ← weekly_menu ← shopping_list`.
- Cruces inter-módulo permitidos solo hacia `domain` y `application/ports/` aguas arriba (`shared/presentation` desde `presentation`, `shared/infrastructure` desde `infrastructure`).
- Inversión de dependencias DIP: `RecipeUsageQueryPort` y `WeeklyMenuCyclePort`.
- Reglas `G1`–`G5` verificadas automáticamente en `test/architecture/architecture_test.dart`.

## 3. Guardrails negativos del Slice 0 (prohibido)

- NO añadir pantallas de login, registro, *Magic Links* (`PH-7`) ni columnas especulativas (`auth_user_id`, `notes`, `tags`, `weekly_menus`).
- NO usar `build_runner`, `freezed`, `json_serializable`, `riverpod_generator`, `go_router_builder`, `mockito`, `mocktail`, `fpdart`, `dartz`, `drift` ni `powersync`.
- NO adelantar *offline-first* (`PH-9`), diccionario (`PH-2`), *drag-and-drop* (`PH-3`), repetir en días (`PH-4`), Revisión de Despensa, `PH-1` ni `PH-5`.
- NO añadir SDKs de telemetría ni *crash reporting* remoto (Crashlytics, Sentry, PostHog).
- NO crear targets `ios/`, `web/`, `linux/`, `macos/`, `windows/` ni carpetas vacías con `.gitkeep`.
- NO romper `always_use_package_imports`, no usar `dart:io` fuera de `infrastructure/` ni subir secretos/APKs a GitHub.

## 4. Comandos de verificación

Verificación rápida (obligatoria antes de cerrar cualquier tarea de código):

```bash
dart format --output=none --set-exit-if-changed . && \
dart analyze --fatal-infos --fatal-warnings && \
flutter test --exclude-tags integration
```

Integración PostgreSQL local, RLS y Realtime (Nivel 3):

```bash
flutter test --tags integration --concurrency=1
```

Suite E2E automatizada en Android (Nivel 4):

```bash
flutter test integration_test/ \
  --dart-define-from-file=config/supabase-credentials.local.json \
  --dart-define-from-file=config/bootstrap.local.json
```

## 5. Escalado en carriles paralelos

Si en un *worktree* paralelo necesitas tocar `pubspec.yaml`, `lib/app/`, contratos congelados de `domain/`/`application/`, `docs/slice-0/backlog.md` o rutas fuera del *file ownership* de tu ficha `docs/slice-0/tasks/T<fase>.<n>.md`, **detente sin editarlos y escala al coordinador**.
