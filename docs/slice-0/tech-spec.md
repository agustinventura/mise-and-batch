# Especificación Técnica del Slice 0 (Walking Skeleton): Mise and Batch

- **Tarea relacionada:** `T0.11` en [backlog.md](backlog.md)
- **Estado:** Aprobada para ejecución (`T0.12` y Fases 1–3)
- **Fuentes vinculantes:** [slice-0-definition.md](../product/slice-0-definition.md) y [ADRs 001–010](../adrs/README.md)

## 1. Propósito, precedencia y guardrails del Slice 0

Este documento congela los contratos técnicos necesarios para ejecutar el *scaffolding* (`T0.12`) y los tres micro-hitos de implementación del **Slice 0** (`T1.1`–`T3.5`) habilitando trabajo paralelo sin conflictos entre carriles de infraestructura y presentación ([project-management.md](../project-management.md), [ADR-010](../adrs/ADR-010-estructura-del-repositorio-y-flujo-de-trabajo-asistido-con-ia.md)).

### 1.1. Orden de precedencia documental

Ante cualquier duda o divergencia durante la implementación, prevalece el siguiente orden estricto:

1. [slice-0-definition.md](../product/slice-0-definition.md) — fuente única de verdad funcional (`CU-01` a `CU-10` y reglas de negocio).
2. [docs/adrs/ADR-001..ADR-010](../adrs/README.md) — decisiones arquitectónicas y restricciones tecnológicas aprobadas.
3. Este documento (`docs/slice-0/tech-spec.md`) — contratos Dart, esquema SQL físico, sync, vistas y mapeo BDD.
4. `docs/slice-0/tasks/T<fase>.<n>.md` — alcance operativo y *file ownership* de cada tarea concreta.

### 1.2. Trazabilidad de los cinco blindajes del día 1 y exclusiones obligatorias

| Blindaje obligatorio del Slice 0 | Garantía en `domain` / `application` | Garantía en PostgreSQL (`infrastructure`) | Verificación principal |
| --- | --- | --- | --- |
| **1. Modelo `1:N` real** | `Household` agrupa `List<Member>`; `DishAssignment` exige `Set<MemberId>` no vacío (`1..N`). | Tablas `households`, `members` y puente `N:M` `dish_assignment_members`. | `CU-01`, `CU-04`, Nivel 3 SQL |
| **2. Semántica estricta de `"al gusto"`** | `CanonicalUnit.toTaste` fuerza `quantity == null`, ignora `Multiplier` y colapsa en 1 línea sin aritmética. | `CHECK` cruzado en `recipe_ingredients` y `shopping_list_items`. | `CU-02.4`, `CU-06.3`, `CU-10.3` |
| **3. Origen diferenciado (`PH-6`)** | Unión cerrada `MenuShoppingItem` vs. `FreeShoppingItem`; nunca se fusionan. | Columna `origin IN ('menu', 'free')` con `CHECK` por origen. | `CU-06.5`, `CU-07`, `CU-09.2` |
| **4. Consolidación determinista** | `Quantity` con aritmética decimal entera (`10_000`); conversión `g ↔ kg` / `ml ↔ l` desde `1000`; incompatibles separadas sin error. | `NUMERIC(12, 4)` y `NUMERIC(2, 1)` exactos en PostgreSQL. | `CU-06.1`–`CU-06.4`, `CU-10.1` |
| **5. Limpieza selectiva entre ciclos** | `StartNewWeeklyMenuUseCase` vacía menú y elimina solo `isPurchased == true`. | RPC ACID `reset_active_menu_and_clear_purchased`. | `CU-09.1`, `CU-09.2` |

**Exclusiones estrictas del Slice 0 (prohibido implementar o adelantar):**

- Pantallas de registro, inicio de sesión, recuperación de cuenta o invitaciones *Magic Link* (`PH-7`, Slice 3).
- Columnas o tablas especulativas en SQL (`auth_user_id`, `weekly_menus`, `start_date`, `end_date`, `household_invitations`, `notes`, `tags`).
- Generación de código (`build_runner`, `freezed`, `json_serializable`, `riverpod_generator`, `go_router_builder`, `mockito`).
- Persistencia *offline-first* en disco (`drift`, `sqlite3_flutter_libs`, `powersync`, colas *outbox* `PH-9`, Slice 2).
- Diccionario/autocompletado de ingredientes (`PH-2`), *Bottom Drawer* + *drag-and-drop* (`PH-3`), acción *"Repetir en días"* (`PH-4`), pantalla intermedia de Revisión de Despensa (Slice 1), propagación CRUD de recetas (`PH-1`) y recálculo diferencial (`PH-5`, Slice 2).
- SDKs de telemetría, analítica de producto o *crash reporting* remoto (Crashlytics, Sentry, PostHog, etc., Slice 3).
- Targets de compilación fuera de Android (`ios/`, `web/`, `linux/`, `macos/`, `windows/`).

## 2. Stack, dependencias y estructura del repositorio

### 2.1. Toolchain declarativo (`mise.toml`) y configuración Android

- **`mise.toml` (raíz):** fija las versiones exactas del canal `stable` de `flutter` (3.x con Dart 3.x), `java = "temurin-21"` (LTS compatible con Android Gradle Plugin y plugins Flutter) y `supabase` CLI ([ADR-008](../adrs/ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md)).
- **Target Android único ([ADR-002](../adrs/ADR-002-stack-tecnologico-y-plataforma-de-cliente.md)):**
  - `minSdk = 26` (Android 8.0+), `targetSdk` y `compileSdk` vigentes del SDK `stable` de Flutter.
  - Orientación fija en vertical (*portrait*) mediante `SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])` en el arranque y `android:screenOrientation="portrait"` en `AndroidManifest.xml`.
  - Firma *release* cargada desde `config/key.properties` apuntando a `config/upload-keystore.jks` (fuera de Git), con *fallback* a firma *debug* solo en compilaciones locales/CI sin `key.properties` ([ADR-008](../adrs/ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md)).

### 2.2. Dependencias exactas de `pubspec.yaml`

Solo se autorizan dependencias oficiales o de primer nivel estrictamente necesarias para el Slice 0:

| Sección | Paquete | Restricción / Uso exacto | ADR de respaldo |
| --- | --- | --- | --- |
| `dependencies` | `flutter` (sdk) | UI y primitivas del SDK Flutter | `ADR-002` |
| `dependencies` | `material_ui` | `^1.1.0` (paquete 1st-party Material 3 de Flutter 3.47+, `useMaterial3: true`) | `ADR-002` |
| `dependencies` | `flutter_riverpod` | `^2.6.1` (serie 2.x manual, sin *codegen*) | `ADR-005` |
| `dependencies` | `go_router` | `^14.6.0` (manual, sin `go_router_builder`) | `ADR-005` |
| `dependencies` | `supabase_flutter` | `^2.8.0` (solo en `infrastructure/` y `lib/app/`) | `ADR-003`, `ADR-004` |
| `dependencies` | `shared_preferences` | `^2.3.0` (solo `ActiveProfileStorePort` en `household/infrastructure`) | `ADR-005` |
| `dependencies` | `uuid` | `^4.5.1` (generación UUIDv4 pura en cliente) | `ADR-003`, `ADR-004` |
| `dev_dependencies` | `flutter_test` (sdk) | Niveles 1, 2 y 3 (`flutter test`) | `ADR-007` |
| `dev_dependencies` | `integration_test` (sdk) | Nivel 4 E2E automatizado en Android | `ADR-007` |
| `dev_dependencies` | `flutter_lints` | `^5.0.0` (base de `analysis_options.yaml`) | `ADR-007` |

**Paquetes expresamente prohibidos en `pubspec.yaml` durante el Slice 0:** `build_runner`, `freezed`, `freezed_annotation`, `json_serializable`, `riverpod_generator`, `riverpod_annotation`, `go_router_builder`, `mockito`, `mocktail` (preferir *Fakes* de contrato), `fpdart`, `dartz`, `drift`, `sqlite3_flutter_libs`, `powersync`, `firebase_*`, `sentry_flutter`, `posthog_flutter`.

### 2.3. Análisis estático estricto (`analysis_options.yaml`)

```yaml
include: package:flutter_lints/flutter.yaml

analyzer:
  language:
    strict-casts: true
    strict-inference: true
    strict-raw-types: true
  errors:
    invalid_annotation_target: error

linter:
  rules:
    - always_use_package_imports
    - avoid_dynamic_calls
    - cancel_subscriptions
    - close_sinks
    - directives_ordering
    - unawaited_futures
    - use_super_parameters
```

### 2.4. Topología de módulos, DAG e inversión de dependencias

```mermaid
flowchart LR
    SH["1. shared"]
    HH["2. household"]
    REC["3. recipes"]
    WM["4. weekly_menu"]
    SL["5. shopping_list"]
    APP["lib/app (Raíz de Composición)"]

    HH -->|"domain"| SH
    REC -->|"domain"| HH
    WM -->|"domain"| REC
    SL -->|"domain"| WM

    WM -.->|"implementa RecipeUsageQueryPort"| REC
    SL -.->|"implementa WeeklyMenuCyclePort"| WM

    APP -.->|"cablea todos los puertos y rutas"| SH
    APP -.-> HH
    APP -.-> REC
    APP -.-> WM
    APP -.-> SL
```

Reglas vinculantes de arquitectura ([ADR-001](../adrs/ADR-001-arquitectura-general-y-limites-de-capas.md), [ADR-007](../adrs/ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md)):

1. **Regla 1 (visibilidad simétrica en el DAG):** un módulo (salvo `domain`, que solo importa `domain`) puede importar `domain` y `application/ports/` de módulos aguas arriba (`shared ← household ← recipes ← weekly_menu ← shopping_list`), además de `shared/presentation` desde `presentation/` y `shared/infrastructure` desde `infrastructure/`. Nunca se importan casos de uso, `infrastructure/` ni `presentation/` de otro módulo funcional.
2. **Regla 2 (IDs tipados vs. entidades completas):** el estado interno de los agregados (`Recipe`, `ActiveWeeklyMenu`, `DishAssignment`, `ShoppingList`) referencia a otros agregados exclusivamente por ID tipado (`HouseholdId`, `MemberId`, `RecipeId`); los servicios de dominio, casos de uso y vistas operan directamente con las entidades de dominio completas sin DTOs inter-módulo.
3. **Dos puertos estrechos de inversión de dependencias (DIP) para preservar el DAG sin ciclos:**
   - **`RecipeUsageQueryPort`** declarado en `recipes/application/ports` e implementado por `weekly_menu` para bloquear edición/borrado de recetas en uso (`CU-03.3`).
   - **`WeeklyMenuCyclePort`** declarado en `weekly_menu/application/ports` e implementado por `shopping_list/application` para que la Vista 3 (`weekly_menu/presentation`) dispare **"Generar lista"** (`CU-06`) y **"Nuevo menú"** (`CU-09`) sin importar `shopping_list`.
4. **Cero acoplamiento de rutas entre pantallas:** `lib/app/router.dart` inyecta callbacks explícitos de navegación a las pantallas de cada módulo, manteniendo completamente aislados los carriles paralelos de UI.

### 2.5. Árbol canónico del repositorio

```text
mise-and-batch/
├── .github/workflows/
│   ├── fast-verify.yml
│   └── integration-e2e.yml
├── README.md
├── AGENTS.md
├── mise.toml
├── pubspec.yaml
├── analysis_options.yaml
├── android/
├── config/
│   ├── supabase-credentials.example.json
│   └── bootstrap.example.json
├── supabase/
│   ├── config.toml
│   ├── migrations/
│   │   └── 20261227000001_slice0_schema.sql
│   └── seed.sql
├── scripts/
│   ├── setup_local_env.sh
│   ├── seed_cloud_household.sh
│   ├── build_dogfood_apk.sh
│   └── check_cloud_health.sh
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart
│   │   ├── app_config.dart
│   │   ├── bootstrap.dart
│   │   ├── di_overrides.dart
│   │   ├── error_boundary.dart
│   │   └── router.dart
│   └── src/
│       ├── shared/
│       │   ├── domain/
│       │   ├── application/
│       │   │   └── ports/
│       │   ├── infrastructure/
│       │   └── presentation/
│       ├── household/
│       │   ├── domain/
│       │   ├── application/
│       │   │   └── ports/
│       │   ├── infrastructure/
│       │   └── presentation/
│       ├── recipes/
│       │   ├── domain/
│       │   ├── application/
│       │   │   └── ports/
│       │   ├── infrastructure/
│       │   └── presentation/
│       ├── weekly_menu/
│       │   ├── domain/
│       │   ├── application/
│       │   │   └── ports/
│       │   ├── infrastructure/
│       │   └── presentation/
│       └── shopping_list/
│           ├── domain/
│           ├── application/
│           │   └── ports/
│           ├── infrastructure/
│           └── presentation/
├── test/
│   ├── architecture/architecture_test.dart
│   ├── helpers/
│   │   ├── gherkin_runner.dart
│   │   ├── fakes/
│   │   └── contracts/
│   ├── features/
│   ├── steps/
│   ├── unit/
│   ├── widget/
│   └── integration/
└── integration_test/
```

*(Nota: durante cada micro-hito solo se crean las subcarpetas que ya contienen archivos reales; prohibido crear carpetas vacías con `.gitkeep`).*

## 3. Contratos de dominio y aplicación por módulo

Todos los archivos bajo `lib/src/*/domain/` y `lib/src/*/application/` son **Dart 3 puro** (cero imports de `package:flutter`, `dart:io`, `supabase_flutter`, `flutter_riverpod` o `go_router`, y cero `part '*.g.dart'`). Los tipos de fallo de dominio no contienen frases en español para UI ([ADR-009](../adrs/ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)).

### 3.1. Módulo `shared` (`lib/src/shared/`)

#### `result.dart` y `app_failure.dart`

```dart
sealed class Result<T, E> {
  const Result();
}

final class Success<T, E> extends Result<T, E> {
  const Success(this.value);
  final T value;
}

final class Failure<T, E> extends Result<T, E> {
  const Failure(this.error);
  final E error;
}

final class Unit {
  const Unit._();
  static const value = Unit._();
}

sealed class InfrastructureFailure {
  const InfrastructureFailure();
}

final class NetworkUnavailable extends InfrastructureFailure {
  const NetworkUnavailable();
}

final class OperationTimedOut extends InfrastructureFailure {
  const OperationTimedOut();
}

final class SyncOperationFailed extends InfrastructureFailure {
  const SyncOperationFailed({this.code});
  final String? code;
}

final class LocalStorageFailure extends InfrastructureFailure {
  const LocalStorageFailure();
}

sealed class AppFailure<D> {
  const AppFailure();
}

final class BusinessFailure<D> extends AppFailure<D> {
  const BusinessFailure(this.failure);
  final D failure;
}

final class InfraFailure<D> extends AppFailure<D> {
  const InfraFailure(this.failure);
  final InfrastructureFailure failure;
}
```

#### `canonical_unit.dart`

```dart
enum UnitFamily { units, weight, volume, tablespoons, toTaste }

enum CanonicalUnit {
  units('unidades', UnitFamily.units),
  grams('gramos', UnitFamily.weight),
  kilograms('kilos', UnitFamily.weight),
  milliliters('mililitros', UnitFamily.volume),
  liters('litros', UnitFamily.volume),
  tablespoons('cucharadas', UnitFamily.tablespoons),
  toTaste('al_gusto', UnitFamily.toTaste);

  const CanonicalUnit(this.dbCode, this.family);

  final String dbCode;
  final UnitFamily family;

  bool get isNumeric => this != CanonicalUnit.toTaste;

  List<CanonicalUnit> get compatibleUnits => switch (family) {
    UnitFamily.weight => const [CanonicalUnit.grams, CanonicalUnit.kilograms],
    UnitFamily.volume => const [
      CanonicalUnit.milliliters,
      CanonicalUnit.liters,
    ],
    _ => [this],
  };

  static CanonicalUnit? fromDbCode(String code) {
    for (final unit in values) {
      if (unit.dbCode == code) return unit;
    }
    return null;
  }
}
```

#### `meal_slot_type.dart`

Añadido en `C1.1` en `shared/domain/` para que tanto `recipes` como `weekly_menu` compartan las 4 franjas canónicas sin romper el DAG `G4`:

```dart
enum MealSlotType {
  breakfast('desayuno', 0),
  lunch('almuerzo', 1),
  snack('merienda', 2),
  dinner('cena', 3);

  const MealSlotType(this.dbCode, this.sortIndex);

  final String dbCode;
  final int sortIndex;

  static MealSlotType? fromDbCode(String code) {
    for (final slot in values) {
      if (slot.dbCode == code) return slot;
    }
    return null;
  }
}
```

#### `quantity.dart` y `quantity_failure.dart`

Para cumplir la aritmética decimal exacta de [ADR-002](../adrs/ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) y la columna `NUMERIC(12, 4)` de [ADR-003](../adrs/ADR-003-persistencia-y-diseno-del-almacenamiento.md) sin `double` binario:

- **Representación interna:** `final int scaledTenThousandths;` donde `1 unidad = 10_000` (`scale = 10_000`).
  - Ejemplos exactos: `0,1 → 1000`, `0,2 → 2000`, `0,1 + 0,2 = 3000 (0,3)`, `1,2 - 0,4 = 8000 (0,8)`, `0,25 × 0,5 = 1250 (0,125)`.
- **Validación en `Quantity.parse(String raw)` y `Quantity.fromScaled(int scaled)`:**
  - Acepta coma `,` o punto `.` decimal tras `trim()`. Rechaza cadenas vacías o no numéricas con `InvalidQuantityFormat`.
  - Rechaza valores `<= 0` con `NonPositiveQuantity`.
  - Rechaza valores con más de 4 decimales o que excedan `NUMERIC(12, 4)` (`<= 99_999_999.9999`) con `InvalidQuantityFormat`.
- **Escalado por multiplicador (`Quantity scaleByTenths(int tenths)`):**
  - Multiplicadores `0,5x` (`tenths = 5`), `1x` (`10`) y `2x` (`20`) operan en aritmética entera exacta: `(scaledTenThousandths * tenths) ~/ 10`.
- **Normalización métrica (`MeasuredQuantity normalizeMetric(Quantity quantity, CanonicalUnit unit)`):**
  - Para `UnitFamily.weight`: convierte a gramos base (`grams → scaled`, `kilograms → scaled * 1000`). Si `baseGrams >= 1000 * 10_000` (`10_000_000`), devuelve `(Quantity.fromScaled(baseGrams ~/ 1000), CanonicalUnit.kilograms)`; si es inferior a `1000 g`, devuelve `(Quantity.fromScaled(baseGrams), CanonicalUnit.grams)`.
  - Para `UnitFamily.volume`: misma regla con `milliliters` y `liters` (umbral `1000 ml`).
  - Para `units` y `tablespoons`: devuelve `(quantity, unit)` sin conversión.
- **Serialización SQL exacta (`toSqlDecimalString()`):** devuelve representación con punto decimal y hasta 4 decimales exactos (p. ej. `1250 → '0.1250'`, `15000 → '1.5000'`) para enviar a PostgREST/RPC sin pérdida ni paso por `double`.
- **Formateo de presentación (`formatClean({String decimalSeparator = ','})`):**
  - Para valores `>= 0,01` (`scaledTenThousandths >= 100`), trunca a 2 decimales **sin redondear al alza** (`hundredths = scaledTenThousandths ~/ 100`, de modo que `0.125 → 0,12` y `0.5 → 0,5`, nunca `1` ni `0,13`).
  - Para valores estrictamente positivos `< 0,01` (`0 < scaledTenThousandths < 100`, p. ej. `0,01 × 0,5 = 0,005`), conserva los decimales exactos sin ceros sobrantes para no mostrar jamás `'0'` ante una cantidad positiva.
  - Elimina siempre ceros decimales sobrantes a la derecha (`20000 → '2'`, `5000 → '0,5'`, `12500 → '1,25'`).

```dart
sealed class QuantityFailure {
  const QuantityFailure();
}

final class InvalidQuantityFormat extends QuantityFailure {
  const InvalidQuantityFormat();
}

final class NonPositiveQuantity extends QuantityFailure {
  const NonPositiveQuantity();
}

final class QuantityNotAllowedForToTaste extends QuantityFailure {
  const QuantityNotAllowedForToTaste();
}

final class IncompatibleUnitAdjustment extends QuantityFailure {
  const IncompatibleUnitAdjustment({
    required this.currentUnit,
    required this.requestedUnit,
  });
  final CanonicalUnit currentUnit;
  final CanonicalUnit requestedUnit;
}
```

#### Puertos transversales (`lib/src/shared/application/ports/`: `sync_status_port.dart`, `id_generator_port.dart` y `diagnostic_logger.dart`)

```dart
enum SyncConnectionState { connected, reconnecting, offline }

abstract interface class SyncStatusPort {
  Stream<SyncConnectionState> watchConnectionState();
  SyncConnectionState get currentState;
}

abstract interface class IdGeneratorPort {
  String generateUuid();
}

enum DiagnosticLevel { info, warning, error, fatal }

abstract interface class DiagnosticLogger {
  void log({
    required DiagnosticLevel level,
    required String module,
    required String operation,
    required String code,
    required String message,
    Object? error,
    StackTrace? stackTrace,
  });
}
```

### 3.2. Módulo `household` (`lib/src/household/`)

- **IDs tipados (`domain/household_ids.dart`):**
  - `extension type const HouseholdId(String value) {}`
  - `extension type const MemberId(String value) {}`
- **Entidades (`domain/household.dart`, `domain/member.dart`):**
  - `Member({required MemberId id, required HouseholdId householdId, required String displayName})` (invariante: `displayName.trim().isNotEmpty`).
  - `Household({required HouseholdId id, required String name, required List<Member> members})` (invariante: `name.trim().isNotEmpty`, `members.isNotEmpty`; utilidades `bool containsMember(MemberId id)` y `Member? findMember(MemberId id)`).
- **Fallos (`domain/household_failure.dart`):**
  - `sealed class HouseholdFailure` → `MemberNotInHousehold(MemberId memberId)`, `HouseholdNotFound(HouseholdId householdId)`.
- **Puertos (`application/ports/household_repository_port.dart`, `application/ports/active_profile_store_port.dart`):**
  ```dart
  abstract interface class HouseholdRepositoryPort {
    Stream<Household> watchHousehold(HouseholdId householdId);
    Future<Result<Household, InfrastructureFailure>> getHousehold(
      HouseholdId householdId,
    );
  }

  abstract interface class ActiveProfileStorePort {
    Future<Result<MemberId?, InfrastructureFailure>> readActiveMemberId();
    Future<Result<Unit, InfrastructureFailure>> writeActiveMemberId(
      MemberId memberId,
    );
    Future<Result<Unit, InfrastructureFailure>> clearActiveMemberId();
  }
  ```
- **Casos de uso (`application/`):**
  - `GetActiveProfileUseCase` (`CU-01.1`): lee `ActiveProfileStorePort.readActiveMemberId()` y lo resuelve contra `Household.members` (`1:N`), devolviendo `Member?` (`null` si aún no hay selección o si el `MemberId` guardado ya no pertenece al hogar).
  - `SelectActiveProfileUseCase` (`CU-01.1`, `CU-01.2`): verifica contra el `Household` vigente que `memberId` pertenece al hogar (`Household.containsMember`) y persiste `memberId` mediante `ActiveProfileStorePort.writeActiveMemberId`, sin tocar datos remotos compartidos. Devuelve `Future<Result<Member, AppFailure<HouseholdFailure>>>`.

### 3.3. Módulo `recipes` (`lib/src/recipes/`)

- **IDs tipados (`domain/recipe_ids.dart`):**
  - `extension type const RecipeId(String value) {}`
  - `extension type const RecipeIngredientId(String value) {}`
- **Entidades (`domain/recipe.dart`, `domain/recipe_ingredient.dart`):**
  - `RecipeIngredient`: `id`, `name` (no vacío tras `trim()`), `unit` (`CanonicalUnit`), `quantity` (`Quantity?`, obligatorio y `> 0` si `unit.isNumeric`, estrictamente `null` si `unit == CanonicalUnit.toTaste`), `sortOrder` (`>= 0`).
  - `Recipe`: `id`, `householdId`, `title` (no vacío tras `trim()`), `mealSlots` (`Set<MealSlotType>`, `1..4` no vacío, almacenado en orden canónico por `sortIndex`), `ingredients` (`List<RecipeIngredient>`, `isNotEmpty`), `instructions` (`String`, opcional, `''` por defecto), `createdAt` (`DateTime` UTC).
  - Factoría pura `Recipe.create(...)` devolviendo `Result<Recipe, RecipeFailure>` que valida todos los invariantes en una sola pasada determinista.
- **Fallos (`domain/recipe_failure.dart`):**
  ```dart
  sealed class RecipeFailure {
    const RecipeFailure();
  }

  final class EmptyRecipeTitle extends RecipeFailure {
    const EmptyRecipeTitle();
  }

  final class EmptyRecipeMealSlots extends RecipeFailure {
    const EmptyRecipeMealSlots();
  }

  final class EmptyRecipeIngredients extends RecipeFailure {
    const EmptyRecipeIngredients();
  }

  final class EmptyIngredientName extends RecipeFailure {
    const EmptyIngredientName(this.ingredientIndex);
    final int ingredientIndex;
  }

  final class InvalidIngredientQuantity extends RecipeFailure {
    const InvalidIngredientQuantity({
      required this.ingredientIndex,
      required this.cause,
    });
    final int ingredientIndex;
    final QuantityFailure cause;
  }

  final class RecipeInUseInActiveMenu extends RecipeFailure {
    const RecipeInUseInActiveMenu(this.recipeId);
    final RecipeId recipeId;
  }

  final class RecipeNotFound extends RecipeFailure {
    const RecipeNotFound(this.recipeId);
    final RecipeId recipeId;
  }
  ```
- **Puertos (`application/ports/recipe_repository_port.dart`, `application/ports/recipe_usage_query_port.dart`):**
  ```dart
  abstract interface class RecipeRepositoryPort {
    Stream<List<Recipe>> watchRecipes(HouseholdId householdId);
    Future<Result<List<Recipe>, InfrastructureFailure>> getRecipes(
      HouseholdId householdId,
    );
    Future<Result<Recipe, AppFailure<RecipeFailure>>> saveRecipe(Recipe recipe);
    Future<Result<Unit, AppFailure<RecipeFailure>>> deleteRecipe({
      required HouseholdId householdId,
      required RecipeId recipeId,
    });
  }

  /// Puerto DIP: declarado en recipes/application/ports e implementado por weekly_menu.
  abstract interface class RecipeUsageQueryPort {
    Stream<bool> watchIsRecipeInActiveMenu({
      required HouseholdId householdId,
      required RecipeId recipeId,
    });
    Future<Result<bool, InfrastructureFailure>> isRecipeInActiveMenu({
      required HouseholdId householdId,
      required RecipeId recipeId,
    });
  }
  ```
  *(Nota: en el Hito 0.1 `T1.1`–`T1.5`, antes de existir `weekly_menu`, `lib/app/di_overrides.dart` inyecta un adaptador nulo `AlwaysUnusedRecipeUsageQuery` que devuelve `false`, sustituido en el Hito 0.2 `T2.5` por la implementación real de `weekly_menu`).*
- **Casos de uso (`application/`):**
  - `CreateRecipeUseCase` (`CU-02`): recibe `title`, `mealSlots`, `ingredients` e `instructions`; valida entrada con `Recipe.create(...)`, genera `RecipeId` y `RecipeIngredientId` con `IdGeneratorPort` y persiste mediante `RecipeRepositoryPort.saveRecipe`.
  - `UpdateRecipeUseCase` (`CU-03.1`, `CU-03.3`): recibe `recipeId`, `title`, `mealSlots`, `ingredients` e `instructions`; consulta `RecipeUsageQueryPort.isRecipeInActiveMenu`; si es `true` devuelve `Failure(BusinessFailure(RecipeInUseInActiveMenu(id)))`; si es `false`, valida `Recipe.create(...)` y llama a `saveRecipe` (donde PostgreSQL protege además la carrera concurrente con `FOR UPDATE` + `SQLSTATE 23503`).
  - `DeleteRecipeUseCase` (`CU-03.2`, `CU-03.3`): verifica `RecipeUsageQueryPort.isRecipeInActiveMenu` y llama a `deleteRecipe` (protegido igualmente por `ON DELETE RESTRICT` + `SQLSTATE 23503`).

### 3.4. Módulo `weekly_menu` (`lib/src/weekly_menu/`)

- **IDs tipados (`domain/weekly_menu_ids.dart`):**
  - `extension type const AssignmentId(String value) {}`
- **Value Objects (`domain/meal_slot.dart`, `domain/multiplier.dart`):**
  - `enum DayOfWeek { monday(1), tuesday(2), wednesday(3), thursday(4), friday(5), saturday(6), sunday(7); }`
  - Reutiliza `MealSlotType` de `shared/domain/meal_slot_type.dart` (`C1.1`).
  - `final class MealSlot { const MealSlot(this.dayOfWeek, this.slotType); ... }` — 28 huecos canónicos ordenados por `(dayOfWeek.isoNumber, slotType.sortIndex)`.
  - `enum Multiplier { half(tenths: 5, dbValue: '0.5'), single(tenths: 10, dbValue: '1.0'), doubleBatch(tenths: 20, dbValue: '2.0'); }`
- **Entidades (`domain/dish_assignment.dart`, `domain/active_weekly_menu.dart`):**
  - `DishAssignment`: `id` (`AssignmentId`), `householdId`, `slot` (`MealSlot`), `recipeId` (`RecipeId`), `multiplier` (`Multiplier`), `assignedMemberIds` (`Set<MemberId>`, invariante: `isNotEmpty`), `createdAt` (`DateTime` UTC).
  - `ActiveWeeklyMenu`: `householdId`, `assignments` (`List<DishAssignment>`). Métodos puros:
    - `List<DishAssignment> assignmentsFor(MealSlot slot)` (ordenadas por `createdAt`, luego `id.value`).
    - `bool isRecipeInUse(RecipeId recipeId)`.
    - `bool isSharedByAll(DishAssignment assignment, Household household)` (`household.members.every((m) => assignment.assignedMemberIds.contains(m.id))`).
- **Fallos (`domain/weekly_menu_failure.dart`):**
  ```dart
  sealed class WeeklyMenuFailure {
    const WeeklyMenuFailure();
  }

  final class EmptyAssignedMembers extends WeeklyMenuFailure {
    const EmptyAssignedMembers();
  }

  final class AssignedMemberNotInHousehold extends WeeklyMenuFailure {
    const AssignedMemberNotInHousehold(this.memberId);
    final MemberId memberId;
  }

  final class RecipeNotFoundForAssignment extends WeeklyMenuFailure {
    const RecipeNotFoundForAssignment(this.recipeId);
    final RecipeId recipeId;
  }

  final class AssignmentNotFound extends WeeklyMenuFailure {
    const AssignmentNotFound(this.assignmentId);
    final AssignmentId assignmentId;
  }
  ```
- **Puertos (`application/ports/weekly_menu_repository_port.dart`, `application/ports/weekly_menu_cycle_port.dart`):**
  ```dart
  abstract interface class WeeklyMenuRepositoryPort {
    Stream<ActiveWeeklyMenu> watchActiveMenu(HouseholdId householdId);
    Future<Result<ActiveWeeklyMenu, InfrastructureFailure>> getActiveMenu(
      HouseholdId householdId,
    );
    Future<Result<DishAssignment, AppFailure<WeeklyMenuFailure>>>
    addDishAssignment(DishAssignment assignment);
    Future<Result<Unit, AppFailure<WeeklyMenuFailure>>> removeDishAssignment({
      required HouseholdId householdId,
      required AssignmentId assignmentId,
    });
  }

  /// Puerto DIP: declarado en weekly_menu/application/ports (en T2.1) e implementado por
  /// shopping_list/application (en T3.1) para que Vista 3 invoque CU-06 y CU-09
  /// y consulte si ya existen ítems de menú sin importar shopping_list (Regla G4).
  abstract interface class WeeklyMenuCyclePort {
    Stream<bool> watchHasGeneratedMenuItems(HouseholdId householdId);
    Future<Result<Unit, InfrastructureFailure>> generateShoppingList(
      HouseholdId householdId,
    );
    Future<Result<Unit, InfrastructureFailure>> startNewWeeklyMenu(
      HouseholdId householdId,
    );
  }
  ```
- **Casos de uso (`application/`):**
  - `AssignDishToSlotUseCase` (`CU-04`): valida que `assignedMemberIds` no sea vacío (`EmptyAssignedMembers`), que todos los `MemberId` pertenezcan al `Household` (`AssignedMemberNotInHousehold`), que `recipeId` exista en el catálogo del hogar, construye `DishAssignment` con nuevo `AssignmentId` (permitiendo apilar múltiples/repetidas recetas en el mismo hueco `PH-10`) y persiste vía `addDishAssignment`.
  - `RemoveDishAssignmentUseCase` (`CU-05`): elimina la asignación concreta por `AssignmentId` sin afectar al resto de platos del hueco ni al catálogo.

### 3.5. Módulo `shopping_list` (`lib/src/shopping_list/`)

- **IDs tipados (`domain/shopping_list_ids.dart`):**
  - `extension type const ShoppingItemId(String value) {}`
- **Entidades (`domain/shopping_list_item.dart`, `domain/shopping_list.dart`):**
  ```dart
  sealed class ShoppingListItem {
    const ShoppingListItem({
      required this.id,
      required this.householdId,
      required this.displayName,
      required this.isPurchased,
      required this.createdAt,
    });

    final ShoppingItemId id;
    final HouseholdId householdId;
    final String displayName;
    final bool isPurchased;
    final DateTime createdAt;
  }

  final class MenuShoppingItem extends ShoppingListItem {
    const MenuShoppingItem({
      required super.id,
      required super.householdId,
      required super.displayName,
      required this.unit,
      required this.quantity,
      required super.isPurchased,
      required super.createdAt,
    });

    final CanonicalUnit unit;
    /// Estrictamente null cuando unit == CanonicalUnit.toTaste; > 0 en el resto.
    final Quantity? quantity;

    bool get canAdjustQuantity => !isPurchased && unit.isNumeric;
  }

  final class FreeShoppingItem extends ShoppingListItem {
    const FreeShoppingItem({
      required super.id,
      required super.householdId,
      required super.displayName,
      required super.isPurchased,
      required super.createdAt,
    });
  }
  ```
  - `ShoppingList({required HouseholdId householdId, required List<ShoppingListItem> items})` expone `pendingItems`, `purchasedItems`, `menuItems`, `freeItems` y método puro `adjustMenuItemQuantity(...)`.
- **Fallos (`domain/shopping_list_failure.dart`):**
  ```dart
  sealed class ShoppingListFailure {
    const ShoppingListFailure();
  }

  final class EmptyFreeItemText extends ShoppingListFailure {
    const EmptyFreeItemText();
  }

  final class CannotAdjustPurchasedItem extends ShoppingListFailure {
    const CannotAdjustPurchasedItem();
  }

  final class CannotAdjustFreeItem extends ShoppingListFailure {
    const CannotAdjustFreeItem();
  }

  final class InvalidQuantityAdjustment extends ShoppingListFailure {
    const InvalidQuantityAdjustment(this.cause);
    final QuantityFailure cause;
  }

  final class CannotDeleteMenuItemAsFree extends ShoppingListFailure {
    const CannotDeleteMenuItemAsFree();
  }

  final class ShoppingItemNotFound extends ShoppingListFailure {
    const ShoppingItemNotFound(this.itemId);
    final ShoppingItemId itemId;
  }
  ```
- **Servicio de dominio: `ConsolidationEngine` (`domain/consolidation_engine.dart`):**
  - Firma pura y determinista:
    ```dart
    List<ConsolidatedIngredient> consolidate({
      required ActiveWeeklyMenu menu,
      required List<Recipe> recipes,
    });
    ```
  - **Algoritmo normativo paso a paso:**
    1. Indexar `recipes` por `RecipeId`.
    2. Ordenar `menu.assignments` de forma determinista por `(slot.dayOfWeek.isoNumber, slot.slotType.sortIndex, createdAt, id.value)`.
    3. Recorrer cada `DishAssignment` y, dentro de su `Recipe`, cada `RecipeIngredient` ordenado por `sortOrder`:
       - Calcular clave de agrupación: `key = (ingredient.name.trim().toLowerCase(), ingredient.unit.family)`.
       - Si es la primera aparición de `key`, guardar `displayName = ingredient.name.trim()`.
       - Si `ingredient.unit == CanonicalUnit.toTaste`: registrar presencia sin aritmética (`quantity = null`, inmune a `assignment.multiplier`, `CU-06.3`).
       - Si `ingredient.unit.isNumeric`:
         - Escalar: `scaled = ingredient.quantity!.scaleByTenths(assignment.multiplier.tenths)`.
         - Convertir a unidad base de familia (`weight → grams`, `volume → milliliters`, resto directo) y acumular mediante suma entera exacta (`scaledTenThousandths`).
    4. Para cada grupo resultante:
       - Si `family == UnitFamily.toTaste`: emitir `(displayName, CanonicalUnit.toTaste, quantity: null)`.
       - Si `family == UnitFamily.weight` o `UnitFamily.volume`: aplicar `normalizeMetric` (umbral `1000` hacia `kilograms` / `liters`).
       - Si `family == UnitFamily.units` o `UnitFamily.tablespoons`: emitir `(displayName, unit, quantity)`.
    5. Ordenar el resultado de forma determinista por `(displayName.toLowerCase(), unit.index)`.
    6. **Invariante de no-error (`CU-06.4`):** dos ingredientes con el mismo `normalizedName` y distinto `UnitFamily` (p. ej. `Queso — 200 gramos` y `Queso — 2 unidades`, o `Sal — 500 gramos` y `Sal — al gusto`) producen claves distintas y generan líneas separadas válidas; el motor **nunca** devuelve error por magnitudes incompatibles.
- **Puertos (`application/ports/shopping_list_repository_port.dart`):**
  ```dart
  abstract interface class ShoppingListRepositoryPort {
    Stream<ShoppingList> watchShoppingList(HouseholdId householdId);
    Future<Result<ShoppingList, InfrastructureFailure>> getShoppingList(
      HouseholdId householdId,
    );
    Future<Result<Unit, InfrastructureFailure>> replacePendingMenuItems({
      required HouseholdId householdId,
      required List<MenuShoppingItem> newPendingItems,
    });
    Future<Result<FreeShoppingItem, InfrastructureFailure>> addFreeItem(
      FreeShoppingItem item,
    );
    Future<Result<Unit, AppFailure<ShoppingListFailure>>> deleteFreeItem({
      required HouseholdId householdId,
      required ShoppingItemId itemId,
    });
    Future<Result<Unit, AppFailure<ShoppingListFailure>>> setItemPurchased({
      required HouseholdId householdId,
      required ShoppingItemId itemId,
      required bool isPurchased,
    });
    Future<Result<Unit, AppFailure<ShoppingListFailure>>>
    adjustPendingMenuItemQuantity({
      required HouseholdId householdId,
      required ShoppingItemId itemId,
      required Quantity newQuantity,
      required CanonicalUnit newUnit,
    });
    Future<Result<Unit, InfrastructureFailure>>
    resetActiveMenuAndClearPurchased(HouseholdId householdId);
  }
  ```
- **Casos de uso (`application/`):**
  - `GenerateShoppingListUseCase` (`CU-06`): lee `ActiveWeeklyMenu` y `List<Recipe>`, ejecuta `ConsolidationEngine.consolidate(...)`, construye `MenuShoppingItem` con `IdGeneratorPort` y llama a `replacePendingMenuItems` (sustituye pendientes de menú, depura comprados de menú ausentes en el nuevo menú por `(nombre normalizado, familia)`, conserva comprados de menú aún presentes sin duplicarlos y nunca toca libres).
  - `AddFreeShoppingItemUseCase` (`CU-07.1`, `CU-07.2`): valida `rawText.trim().isNotEmpty` (si no, `EmptyFreeItemText`), crea `FreeShoppingItem` y llama a `addFreeItem`.
  - `DeleteFreeShoppingItemUseCase` (`CU-07.3`): verifica que el ítem exista y sea `FreeShoppingItem` (si es de menú, devuelve `CannotDeleteMenuItemAsFree`) y llama a `deleteFreeItem`.
  - `ToggleShoppingItemPurchasedUseCase` (`CU-08`): llama a `setItemPurchased` con el nuevo estado booleano sobre la fila concreta por `ShoppingItemId`.
  - `AdjustPendingMenuItemQuantityUseCase` (`CU-10`): verifica que el ítem sea `MenuShoppingItem`, esté pendiente (`!isPurchased`, si no `CannotAdjustPurchasedItem`), su unidad sea numérica (`unit.isNumeric`, si no `QuantityNotAllowedForToTaste`), la unidad solicitada pertenezca a la misma `UnitFamily` (si no `IncompatibleUnitAdjustment`), la nueva cantidad sea `> 0` (si no `NonPositiveQuantity` / `InvalidQuantityFormat`), aplica `normalizeMetric(newQuantity, requestedUnit)` y persiste vía `adjustPendingMenuItemQuantity`. Nunca toca `recipes` ni `weekly_menu`.
  - `StartNewWeeklyMenuUseCase` (`CU-09.2`): invoca `resetActiveMenuAndClearPurchased(householdId)` tras la confirmación en UI.
  - `ShoppingListWeeklyMenuCycleAdapter`: implementa `WeeklyMenuCyclePort` delegando en `GenerateShoppingListUseCase` y `StartNewWeeklyMenuUseCase` (conectado en `lib/app/di_overrides.dart`).

## 4. Esquema físico de base de datos, RPCs, RLS y seed

### 4.1. Migración DDL inicial (`supabase/migrations/20261227000001_slice0_schema.sql`)

La migración inicial contiene **exclusivamente las 7 tablas del Slice 0**, sus invariantes `CHECK`, claves foráneas compuestas, índices, *triggers* `updated_at`, `REPLICA IDENTITY FULL`, publicación Realtime, 4 funciones RPC (`SECURITY INVOKER`) y políticas RLS ([ADR-003](../adrs/ADR-003-persistencia-y-diseno-del-almacenamiento.md), [ADR-004](../adrs/ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md), [ADR-006](../adrs/ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)). **Cero `INSERT` de datos de entorno y cero columnas especulativas.**

```sql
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
```

#### Migración aditiva `C1.1` (`supabase/migrations/20261230000001_recipe_meal_slots.sql`)

- Añade `meal_slots text[] NOT NULL` a `public.recipes` (con `DEFAULT ARRAY['almuerzo']::text[]` transitorio seguido de `DROP DEFAULT`).
- Añade `CONSTRAINT chk_recipes_meal_slots CHECK (cardinality(meal_slots) BETWEEN 1 AND 4 AND meal_slots <@ ARRAY['desayuno', 'almuerzo', 'merienda', 'cena']::text[] AND array_position(meal_slots, NULL) IS NULL)`.
- Elimina la firma anterior de 5 parámetros de `public.save_recipe_with_ingredients` (`DROP FUNCTION`) y la reemplaza por la firma de 6 parámetros añadiendo `p_meal_slots text[]` (valida `INVALID_RECIPE_MEAL_SLOTS` con `SQLSTATE 22023`, deduplica y ordena canónicamente), reaplicando `REVOKE ALL ... FROM PUBLIC, anon` y `GRANT EXECUTE ... TO authenticated`.

#### Migración aditiva `C3.1` (`supabase/migrations/20270102000001_c3_1_prune_obsolete_purchased_menu_items.sql`)

- Conserva nombre, firma `(uuid, jsonb)`, permisos y esquema de 7 tablas de `public.replace_pending_menu_items`.
- Dentro de la misma transacción ACID (`SECURITY INVOKER`):
  1. Borra los ítems `origin = 'menu' AND is_purchased = false`.
  2. Borra los ítems `origin = 'menu' AND is_purchased = true` cuya clave `(lower(btrim(display_name)), familia_de_unidad)` no exista en `p_items`.
  3. Inserta los ítems de `p_items` omitiendo aquellos cuya clave `(lower(btrim(display_name)), familia_de_unidad)` ya exista como `origin = 'menu' AND is_purchased = true`.
- Reaplica `REVOKE ALL ... FROM PUBLIC, anon` y `GRANT EXECUTE ... TO authenticated`.

### 4.2. Seed determinista local (`supabase/seed.sql`)

Ejecutado automáticamente por `supabase db reset` en local y CI ([ADR-008](../adrs/ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md)), inicializa con UUIDs fijos deterministas:

- **Hogar local:** `11111111-1111-4111-8111-111111111111` (`"Casa Local"`).
- **Miembros iniciales (`1:N`):**
  - `22222222-2222-4222-8222-222222222221` (`"Agustín"`).
  - `22222222-2222-4222-8222-222222222222` (`"María"`).
- **Cuenta técnica local en `auth.users` / `auth.identities`:** email `dogfood-local@miseandbatch.local`, contraseña determinista local y `raw_app_meta_data` conteniendo `{"provider": "email", "providers": ["email"], "household_id": "11111111-1111-4111-8111-111111111111"}`.
- **Hogar secundario de verificación RLS (solo para tests de integración de aislamiento cruzado):** `99999999-9999-4999-8999-999999999999` con su propia cuenta técnica local, verificando que el hogar principal nunca lee ni muta sus filas.

## 5. Contratos de sincronización, acceso y manejo de errores

### 5.1. Configuración compilada y arranque silencioso (`ADR-006`)

`lib/app/app_config.dart` lee en tiempo de compilación mediante `String.fromEnvironment`:

| Variable | Archivo origen (`--dart-define-from-file`) | Validación *fail-fast* |
| --- | --- | --- |
| `SUPABASE_URL` | `config/supabase-credentials.json` | URI `http`/`https` no vacía |
| `SUPABASE_ANON_KEY` | `config/supabase-credentials.json` | Cadena no vacía (nunca `service_role`) |
| `BOOTSTRAP_HOUSEHOLD_ID` | `config/bootstrap.json` | UUID válido |
| `BOOTSTRAP_TECH_EMAIL` | `config/bootstrap.json` | Cadena no vacía |
| `BOOTSTRAP_TECH_PASSWORD` | `config/bootstrap.json` | Cadena no vacía |

**Secuencia de `SupabaseSessionBootstrap.ensureAuthenticatedSession()` en `lib/app/bootstrap.dart`:**

1. Inicializa `Supabase.initialize(url: ..., anonKey: ...)`.
2. Comprueba si `supabase.auth.currentSession` ya existe y no ha expirado (o puede refrescarse).
3. Si no existe sesión local cacheada, ejecuta `signInWithPassword(email: ..., password: ...)` con *timeout* de `6 s`.
4. **Caso borde — primer arranque sin cobertura:** devuelve `Failure(NetworkUnavailable())`. La app muestra `BootstrapErrorScreen` (*"Se necesita conexión a internet la primera vez para conectar con el hogar"*) con botón **"Reintentar"** (sin mostrar nunca campos de login ni contraseña).
5. Al obtener sesión válida, construye `ProviderScope(overrides: ...)` e inicia el router principal.

### 5.2. Protocolo de suscripción Realtime y `SyncStatusPort` (`ADR-004`)

Todos los adaptadores comparten un `SupabaseSyncStatusController` que implementa `SyncStatusPort` observando los estados del canal Realtime (`SUBSCRIBED → connected`, `TIMED_OUT / CHANNEL_ERROR → reconnecting`, `CLOSED` o fallo de socket → `offline`).

| Puerto / Método de lectura | Tablas suscritas (`household_id=eq.<id>`) | Estrategia de actualización | Reconciliación (*snapshot catch-up*) |
| --- | --- | --- | --- |
| `watchHousehold` | `members` | Carga inicial de `households` + `members`; parchea `INSERT`/`UPDATE`/`DELETE` por `id` en memoria. | Al reconectar canal a `SUBSCRIBED`. |
| `watchRecipes` | `recipes`, `recipe_ingredients` | *Debounce* de `75 ms` + lectura anidada `select('*, recipe_ingredients(*)')` ordenada por `title`, `sort_order`. | Tras `save_recipe_with_ingredients`, `delete` y al volver a `SUBSCRIBED`. |
| `watchActiveMenu` y `watchIsRecipeInActiveMenu` | `dish_assignments`, `dish_assignment_members` | *Debounce* de `75 ms` + lectura anidada `select('*, dish_assignment_members(member_id)')`. | Tras `add_dish_assignment_with_members`, `reset_active_menu_and_clear_purchased` y al volver a `SUBSCRIBED`. |
| `watchShoppingList` | `shopping_list_items` | Carga inicial indexada en `Map<String, ShoppingListItem>`; parchea eventos `INSERT`/`UPDATE`/`DELETE` por `id` en tiempo real (`REPLICA IDENTITY FULL`). | Tras `replace_pending_menu_items`, `reset_active_menu_and_clear_purchased` y al volver a `SUBSCRIBED`. |

**Invariante de streams (`ADR-004`, `ADR-009`):** ningún `watch*` emite excepciones por `onError`. Ante cortes de red, retiene en pantalla la última instantánea válida mientras `SyncStatusPort` emite `reconnecting` / `offline`.

### 5.3. Mapa de escrituras granulares, timeouts y traducción de errores (`ADR-004`, `ADR-009`)

Todas las escrituras se ejecutan con **`timeout(Duration(seconds: 6))`** y política **no optimista** en el Slice 0:

| Operación / Caso de uso | Llamada SQL / PostgREST exacta | Traducción de errores en `infrastructure/` |
| --- | --- | --- |
| `saveRecipe` (`CU-02`, `CU-03.1`, `CU-03.3`) | `rpc('save_recipe_with_ingredients', ...)` | `SQLSTATE 23503` → `BusinessFailure(RecipeInUseInActiveMenu(id))`; red/timeout → `InfraFailure(...)`. |
| `deleteRecipe` (`CU-03.2`, `CU-03.3`) | `DELETE FROM recipes WHERE id = $1 AND household_id = $2` | `SQLSTATE 23503` → `BusinessFailure(RecipeInUseInActiveMenu(id))`. |
| `addDishAssignment` (`CU-04`) | `rpc('add_dish_assignment_with_members', ...)` | `22023` → `EmptyAssignedMembers`; `23503` → `RecipeNotFoundForAssignment` / `AssignedMemberNotInHousehold`. |
| `removeDishAssignment` (`CU-05`) | `DELETE FROM dish_assignments WHERE id = $1 AND household_id = $2` | Red/timeout → `InfraFailure(...)`. |
| `replacePendingMenuItems` (`CU-06`) | `rpc('replace_pending_menu_items', ...)` | Red/timeout → `InfraFailure(...)`. |
| `addFreeItem` (`CU-07.1`) | `INSERT INTO shopping_list_items (id, household_id, origin='free', display_name, is_purchased=false)` | Red/timeout → `InfraFailure(...)`. |
| `deleteFreeItem` (`CU-07.3`) | `DELETE FROM shopping_list_items WHERE id = $1 AND household_id = $2 AND origin = 'free'` | Red/timeout → `InfraFailure(...)`. |
| `setItemPurchased` (`CU-08`) | `UPDATE shopping_list_items SET is_purchased = $1 WHERE id = $2 AND household_id = $3` | Fila inexistente → `ShoppingItemNotFound`; red/timeout → `InfraFailure(...)`. |
| `adjustPendingMenuItemQuantity` (`CU-10`) | `UPDATE shopping_list_items SET quantity = $1, canonical_unit = $2 WHERE id = $3 AND household_id = $4 AND origin = 'menu' AND is_purchased = false AND canonical_unit <> 'al_gusto' RETURNING id` | Si 0 filas afectadas y el ítem pasó a comprado en otro móvil → `BusinessFailure(CannotAdjustPurchasedItem())`. |
| `resetActiveMenuAndClearPurchased` (`CU-09.2`) | `rpc('reset_active_menu_and_clear_purchased', ...)` | Red/timeout → `InfraFailure(...)`. |

**Traductor centralizado en `lib/src/shared/infrastructure/supabase_error_mapper.dart`:**

- `SocketException`, `ClientException` (fallo de conexión) → `NetworkUnavailable()`.
- `TimeoutException` → `OperationTimedOut()`.
- `PostgrestException` (no mapeado a fallo de negocio específico) / `AuthException` / resto → `SyncOperationFailed(code: e.code)`.
- Errores de `shared_preferences` → `LocalStorageFailure()`.
- Toda excepción capturada se registra como `DiagnosticLevel.warning` en `DiagnosticLogger` antes de devolver `Failure`.

### 5.4. Diagnóstico local y barrera global (`ADR-009`)

- **Implementación `DeveloperDiagnosticLogger`** en `lib/src/shared/infrastructure/developer_diagnostic_logger.dart`: escribe mediante `dart:developer` (`log(...)`) con formato `[MiseBatch][<nivel>][<módulo>][<operación>] code=<código> msg=<resumen>`.
- **Sanitización obligatoria:** aplica una función pura `redactSensitiveText(String input)` que enmascara patrones de JWT (`eyJ...`), cabeceras `Bearer ...`, claves `apikey=...`, contraseñas y URLs de proyecto antes de emitir el log.
- **Barrera global (`lib/app/error_boundary.dart`):** configura `FlutterError.onError`, `PlatformDispatcher.instance.onError` y `ErrorWidget.builder` mostrando una vista segura en Material 3 (*"Ha ocurrido un problema inesperado al mostrar esta pantalla"*) con acción **"Volver al inicio"**.

## 6. Especificación de presentación, navegación y las 4 vistas

### 6.1. Enrutamiento (`lib/app/router.dart`) y estructura común del Shell (`ADR-005`)

- **Rutas declarativas (`GoRouter` manual sin *codegen*):**
  - `/profile-select` — **Vista 1:** Selector inicial de perfil (`CU-01.1`).
  - `StatefulShellRoute.indexedStack` (3 pestañas en `NavigationBar` inferior Material 3):
    - Rama 0: `/menu` — **Vista 3:** Tablero Semanal (`CU-04`, `CU-05`, `CU-06`, `CU-09`).
    - Rama 1: `/shopping-list` — **Vista 4:** Lista de la Compra Única (`CU-07`, `CU-08`, `CU-10`).
    - Rama 2: `/recipes` — **Vista 2:** Catálogo de Recetas (`CU-02`, `CU-03`), con subrutas:
      - `/recipes/new` — Alta de receta (`CU-02`).
      - `/recipes/:recipeId` — Detalle de receta (`CU-03`).
      - `/recipes/:recipeId/edit` — Edición de receta libre (`CU-03.1`).
- **Guardián `redirect` reactivo:** observa `activeProfileProvider`. Si no existe `MemberId` válido en `ActiveProfileStorePort` (o ya no pertenece a `Household.members`), redirige a `/profile-select`; al elegir perfil redirige automáticamente a `/menu`.
- **Elementos comunes del Shell principal:**
  - `AppBar` con título del destino actual y **Chip de Perfil Activo** a la derecha (área táctil `>= 48x48 dp`) que abre `SwitchProfileBottomSheet` (`CU-01.2`).
  - **`SyncStatusBanner`** (en `shared/presentation`): franja compacta bajo el `AppBar` visible **solo** cuando `SyncConnectionState != connected`:
    - `reconnecting`: aviso suave *"Reconectando con el hogar..."* con indicador lineal sutil.
    - `offline`: aviso claro *"Sin conexión — puedes consultar los datos, pero los cambios requieren señal"*.
  - `NavigationBar` inferior con 3 destinos claros: **Menú**, **Lista** y **Recetas**.

### 6.2. Patrón de proveedores Riverpod 2.x (`^2.6.1`)

- **Proveedores de puerto (en `<modulo>/presentation/providers.dart`):** declarados como `Provider<Puerto>((ref) => throw UnimplementedError('Override in ProviderScope'))`.
- **Inyección exclusiva en `lib/app/di_overrides.dart`:** proporciona `List<Override> buildProductionOverrides(...)`. En *Widget Tests* se inyectan los *Fakes* de `test/helpers/fakes/`.
- **Lecturas reactivas directas:** `householdStreamProvider`, `recipesStreamProvider`, `activeWeeklyMenuStreamProvider`, `shoppingListStreamProvider`, `syncConnectionStateProvider` y `isRecipeInActiveMenuProvider.family(recipeId)` consumen directamente los `Stream` de los puertos sin casos de uso pasamanos.

### 6.3. Especificación detallada de las 4 vistas

#### Vista 1: Selector de Perfil del Hogar (`lib/src/household/presentation/`)

- **`ProfileSelectScreen` (`/profile-select`, `CU-01.1`):**
  - Título claro (*"¿Quién está usando este teléfono?"*) y lista vertical de tarjetas amplias (`minHeight: 64 dp`) con avatar de inicial y `member.displayName` para todos los `Household.members` (`1:N`).
  - Un toque ejecuta `SelectActiveProfileUseCase`, guarda `MemberId` localmente en `shared_preferences` y entra al Shell.
- **`SwitchProfileBottomSheet` (`CU-01.2`):**
  - `ModalBottomSheet` abierto desde el chip superior del Shell listando los miembros del hogar, marcando el activo actual; al tocar otro perfil actualiza `ActiveProfileStorePort` al instante y cierra la hoja sin alterar ningún dato compartido.

#### Vista 2: Catálogo, Detalle y Formulario de Recetas (`lib/src/recipes/presentation/`)

- **`RecipeCatalogScreen` (`/recipes`, `CU-02`, `CU-03`, `CU-03.4`):**
  - Barra horizontal fija de `ChoiceChip`s con contadores (`Todas (N)`, `Desayuno (N)`, `Almuerzo (N)`, `Merienda (N)`, `Cena (N)`), respaldada por `selectedRecipeMealSlotFilterProvider` (`StateProvider<MealSlotType?>`) para conservar el filtro al volver del detalle.
  - Listado alfabético filtrado mostrando título y subtítulo compacto (`"Almuerzo · Cena · N ingredientes"`). Estado vacío guiado si no hay recetas, o estado vacío filtrado (*"No hay recetas para <Franja>"* con botón **"Ver todas"**) si la franja seleccionada no tiene coincidencias.
  - `FloatingActionButton` inferior derecho (*"Nueva receta"*) que dispara `onCreateRecipe`.
  - Toque en una receta dispara `onOpenRecipe(recipe.id)`.
- **`RecipeDetailScreen` (`/recipes/:recipeId`, `CU-03`):**
  - Muestra título, `Wrap` de `Chip`s pasivos con las franjas asignadas en orden canónico (`mealSlotLabel` en `shared/presentation/meal_slot_formatter.dart`), lista estructurada de ingredientes formateados (`"Patata — 500 g"`, `"Sal — al gusto"`) y bloque de instrucciones (oculto o con texto discreto *"Sin instrucciones"* si está vacío).
  - Observa `isRecipeInActiveMenuProvider(recipeId)`:
    - Si es `true` (`CU-03.3`): muestra un banner informativo fijo (*"Esta receta está asignada al menú semanal activo. Retírala primero del menú para poder editarla o eliminarla."*) y deshabilita visual y funcionalmente los botones **Editar** y **Eliminar**.
    - Si es `false`: habilita **Editar** (`onEditRecipe(recipeId)`) y **Eliminar** (abre `AlertDialog` de confirmación antes de ejecutar `DeleteRecipeUseCase`, `CU-03.2`).
- **`RecipeFormScreen` (`/recipes/new` y `/recipes/:recipeId/edit`, `CU-02`, `CU-03.1`):**
  - Controlado por `RecipeFormNotifier` (`AutoDisposeNotifier<RecipeFormDraftState>`):
    - `RecipeFormDraftState`: `title`, `Set<MealSlotType> mealSlots`, `instructions`, `List<IngredientRowDraft> rows`, `titleError`, `mealSlotsError`, `ingredientsListError`, `isSubmitting`, `submitError`.
    - `IngredientRowDraft`: `localRowId` (clave estable `ValueKey`), `name`, `CanonicalUnit unit` (defecto `CanonicalUnit.units`), `quantityText`, `nameError`, `quantityError`.
  - **Bloque «Franjas de comida» (`C1.1`):** 4 `FilterChip` multi-selección (`Desayuno`, `Almuerzo`, `Merienda`, `Cena`) bajo el título. En alta nueva, si `selectedRecipeMealSlotFilterProvider` tiene una franja seleccionada, arranca con esa franja premarcada; si está en `Todas`, arranca vacío.
  - **Comportamiento obligatorio en `"al gusto"` (`CU-02.4`):** al cambiar `unit` a `CanonicalUnit.toTaste`, el controlador limpia inmediatamente `quantityText = ''` y `quantityError = null`; la fila oculta el `TextField` numérico mostrando una etiqueta pasiva `"Sin cantidad"`.
  - Botón **"+ Añadir ingrediente"** añade una fila vacía nueva; cada fila permite eliminarse (si queda 1 fila, el formulario valida que al guardar haya al menos 1 ingrediente válido).
  - **Preservación ante errores (`CU-02.2`, `CU-02.3` y fallos de red):** nunca descarta los textos ni las franjas seleccionadas; muestra los errores inline junto al título, el bloque de franjas o la fila exacta afectada, y ante fallo de red ofrece **"Reintentar"** conservando el borrador completo.

#### Vista 3: Tablero Semanal 7×4 (`lib/src/weekly_menu/presentation/`)

- **`WeeklyMenuBoardScreen` (`/menu`, `CU-04`, `CU-05`, `CU-06`, `CU-09`):**
  - **Cabecera fija con chips de días (`L M X J V S D`):** tocar un chip desplaza suavemente el *scroll* vertical hacia la sección de ese día (`Scrollable.ensureVisible`).
  - **Cuerpo vertical continuo:** 7 secciones de día, cada una con 4 tarjetas **`MealSlotCard`** (`Desayuno`, `Almuerzo`, `Merienda`, `Cena`), diseñadas de forma modular para admitir `DragTarget<Recipe>` en el Slice 1 (`PH-3`) sin reescribir la pantalla.
  - **Cada `MealSlotCard`** muestra:
    - Nombre de la franja y botón **"+"** (`>= 48x48 dp`) para añadir plato abriendo `DishAssignmentBottomSheet`.
    - Lista de `DishAssignment` apiladas (`PH-10`): título de receta resuelto, badge de multiplicador (`0,5x`, `1x`, `2x`), etiqueta de miembros (*"Todos"* / compartido si incluye a todos los miembros del hogar; nombres de miembros asignados si es un subconjunto) y botón directo de retirada (`IconButton` `>= 48x48 dp`) con progreso individual durante la petición (`CU-05.1`).
  - **Barra de acciones del menú (conectada en `T3.4`, en zona inferior accesible al pulgar):**
    - CTA primario **"Generar lista"** (o **"Regenerar lista"** cuando `WeeklyMenuCyclePort.watchHasGeneratedMenuItems` emita `true`): ejecuta `WeeklyMenuCyclePort.generateShoppingList` y, al confirmarse, invoca `onShoppingListGenerated` navegando a `/shopping-list` (`CU-06`).
    - Acción secundaria **"Nuevo menú"**: abre `AlertDialog` obligatorio (*"¿Empezar un nuevo menú semanal? Se vaciarán todos los platos del tablero y se eliminarán de la lista solo los productos ya comprados. Los productos pendientes se conservarán."*) con botones **Cancelar** (`CU-09.1`) y **Confirmar** (`CU-09.2`), ejecutando `WeeklyMenuCyclePort.startNewWeeklyMenu`.
- **`DishAssignmentBottomSheet` (`CU-04`):**
  - Lista de recetas del catálogo del hogar pre-filtrada por la franja del hueco pulsado, con chips superiores para cambiar de franja o elegir **«Todas»** a un toque (si el catálogo está vacío, mensaje guiando a crear la primera receta en la pestaña *Recetas*).
  - `SegmentedButton<Multiplier>` con `0,5x`, `1x` (por defecto) y `2x`.
  - Grupo de `FilterChip` para los miembros del hogar (`1:N`), con **todos marcados por defecto** (plato compartido). Impide desmarcar el último miembro o muestra aviso inline si quedan 0 seleccionados (`EmptyAssignedMembers`).
  - Botón **Añadir al hueco** deshabilitado mientras envía (`timeout 6 s`), conservando la selección si falla la red.

#### Vista 4: Lista de la Compra Única (`lib/src/shopping_list/presentation/`)

- **`ShoppingListScreen` (`/shopping-list`, `CU-07`, `CU-08`, `CU-10`):**
  - **Zona superior fija de alta rápida de ítem libre (`PH-6`, `CU-07.1`):** `TextField` (*"Añadir básico o producto suelto..."*) + botón **"+"** (`>= 48x48 dp`, también activable con acción *Done* del teclado). Conserva el texto escrito si falla la red y solo limpia el campo tras confirmación de PostgreSQL.
  - **Listado único con separación visual clara en dos secciones:**
    1. **Pendientes (`N`):** filas de altura cómoda (`>= 56 dp`) para tachar a una mano en movimiento.
       - Toque en la fila / checkbox ejecuta `ToggleShoppingItemPurchasedUseCase` mostrando un indicador ligero de progreso en esa fila concreta hasta recibir confirmación (sin falso tachado optimista y previniendo doble toque, `CU-08`).
       - Si es `MenuShoppingItem`: muestra `displayName` y cantidad formateada (`"1,5 kilos"`, `"750 mililitros"`, `"0,5 unidades"`, `"al gusto"`). Cuando `item.canAdjustQuantity == true`, muestra botón de lápiz (`>= 48x48 dp`) que abre `AdjustQuantityBottomSheet` (`CU-10`). Los ítems `"al gusto"` **no** muestran botón de editar cantidad (`CU-10.3`).
       - Si es `FreeShoppingItem`: muestra `displayName` y botón discreto de eliminar (`IconButton` `>= 48x48 dp`) que ejecuta `DeleteFreeShoppingItemUseCase` (`CU-07.3`).
    2. **Comprados (`M`):** sección diferenciada visualmente (texto atenuado y tachado).
       - Un toque desmarca devolviendo el ítem a *Pendientes* (`CU-08.1`).
       - Nunca muestra botón de edición de cantidad (`CU-10.3`); los ítems libres comprados conservan opción de borrado.
- **`AdjustQuantityBottomSheet` (`CU-10`):**
  - Precarga la cantidad actual (`quantity.formatClean()`) y unidad actual del `MenuShoppingItem` pendiente.
  - Teclado numérico decimal (`TextInputType.numberWithOptions(decimal: true)`).
  - Selector de unidad restringido exclusivamente a `item.unit.compatibleUnits`:
    - Si es `gramos`/`kilos` → `SegmentedButton` `g | kg`.
    - Si es `mililitros`/`litros` → `SegmentedButton` `ml | l`.
    - Si es `unidades` o `cucharadas` → etiqueta fija sin cambio de unidad.
  - Al pulsar **Guardar**, ejecuta `AdjustPendingMenuItemQuantityUseCase` (aplicando la regla `< 1000` / `>= 1000` automáticamente); si la cantidad está vacía, es `0` o negativa muestra error inline sin cerrar la hoja (`CU-10.2`).

### 6.4. Tabla centralizada de traducción de errores en UI (`ADR-009`)

La función `formatFailureMessage` vive exclusivamente en `presentation/` (nunca en `domain/`):

| Subtipo de fallo (`domain`) | Mensaje claro en español en UI | Superficie visual |
| --- | --- | --- |
| `EmptyRecipeTitle` | *"Introduce un título para la receta."* | Error inline en campo título |
| `EmptyRecipeMealSlots` | *"Selecciona al menos una franja de comida."* | Error inline bajo chips de franjas |
| `EmptyRecipeIngredients` | *"Añade al menos un ingrediente."* | Aviso inline sobre bloque de ingredientes |
| `EmptyIngredientName` | *"Introduce el nombre del ingrediente."* | Error inline en la fila `index` |
| `InvalidQuantityFormat` / `NonPositiveQuantity` | *"Introduce una cantidad mayor que cero."* | Error inline en el campo cantidad |
| `QuantityNotAllowedForToTaste` | *"Los ingredientes «al gusto» no llevan cantidad numérica."* | Aviso contextual (campo oculto en UI) |
| `IncompatibleUnitAdjustment` | *"Solo puedes cambiar entre unidades compatibles."* | Aviso inline en hoja de ajuste |
| `RecipeInUseInActiveMenu` | *"Esta receta está en el menú activo. Retírala primero del menú para editarla o borrarla."* | Banner fijo en detalle / `SnackBar` ante concurrencia |
| `EmptyAssignedMembers` | *"Selecciona al menos un miembro del hogar."* | Aviso inline en hoja de asignación |
| `CannotAdjustPurchasedItem` | *"Desmarca el producto antes de ajustar su cantidad."* | `SnackBar` informativo |
| `EmptyFreeItemText` | *"Escribe el nombre del producto antes de añadirlo."* | Aviso breve junto al campo superior |
| `NetworkUnavailable` | *"Sin conexión. Comprueba tu cobertura e inténtalo de nuevo."* | `SnackBar` con botón **Reintentar** + `SyncStatusBanner` |
| `OperationTimedOut` | *"La operación tardó demasiado en responder. Inténtalo de nuevo."* | `SnackBar` con botón **Reintentar** |
| `SyncOperationFailed` | *"No se pudo guardar el cambio en este momento. Inténtalo de nuevo."* | `SnackBar` con botón **Reintentar** |
| `LocalStorageFailure` | *"No se pudo guardar el perfil en este dispositivo."* | `SnackBar` con botón **Reintentar** |

## 7. Mapeo BDD completo (30 escenarios), pirámide de pruebas y guardrails

### 7.1. Mini-runner Gherkin en Dart puro (`test/helpers/gherkin_runner.dart`)

Cumpliendo [ADR-007](../adrs/ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md) sin `build_runner`:

- Lee archivos `.feature` en español (`# language: es`) bajo `test/features/`.
- Gramática soportada: `# language: es`, comentarios `#`, `@tags` (a nivel de `Característica` y `Escenario`), `Característica:`, `Antecedentes:`, `Escenario:`, pasos `Dado`/`Cuando`/`Entonces`/`Y`/`Pero` y tablas de datos `| col1 | col2 |` convertidas en `GherkinDataTable` (`List<Map<String, String>>`).
- Registra cada `Característica` como `group(...)` y cada `Escenario` como `test(..., tags: [...])` nativo de `flutter_test`, instanciando un `ScenarioContext` fresco con *Fakes* en memoria por escenario.
- **Modo estricto (*fail-fast*):** falla el test con mensaje explícito si un paso tiene `0` coincidencias o `> 1` coincidencias (ambigüedad). Cuenta con tests unitarios propios en `test/unit/helpers/gherkin_runner_test.dart` desde `T0.12`.

### 7.2. Matriz de trazabilidad de los 30 escenarios de aceptación (`CU-01` a `CU-10`)

| ID Escenario | Archivo `.feature` en `test/features/` | Tags | Caso de uso / Dominio ejercitado | Niveles automatizados |
| --- | --- | --- | --- | --- |
| `CU-01.1` | `cu01_perfil.feature` | `@hito-0.1 @CU-01` | `SelectActiveProfileUseCase`, `ActiveProfileStorePort` | N1 BDD, N2 Widget, N3 Prefs, N4 E2E |
| `CU-01.2` | `cu01_perfil.feature` | `@hito-0.1 @CU-01` | `SelectActiveProfileUseCase` (cambio rápido sin pérdida) | N1 BDD, N2 Widget, N4 E2E |
| `CU-02.1` | `cu02_crear_receta.feature` | `@hito-0.1 @CU-02` | `CreateRecipeUseCase`, `Recipe.create` (incl. `mealSlots` `1..4`) | N1 BDD, N2 Widget, N3 RPC, N4 E2E |
| `CU-02.2` | `cu02_crear_receta.feature` | `@hito-0.1 @CU-02` | `EmptyRecipeTitle`, `EmptyRecipeMealSlots`, `EmptyRecipeIngredients`, `EmptyIngredientName` | N1 BDD, N2 Widget, N3 CHECK |
| `CU-02.3` | `cu02_crear_receta.feature` | `@hito-0.1 @CU-02` | `NonPositiveQuantity`, `InvalidQuantityFormat` | N1 BDD, N2 Widget, N3 CHECK |
| `CU-02.4` | `cu02_crear_receta.feature` | `@hito-0.1 @CU-02` | `QuantityNotAllowedForToTaste`, ocultación en formulario | N1 BDD, N2 Widget, N3 CHECK |
| `CU-03.1` | `cu03_gestionar_recetas.feature` | `@hito-0.1 @CU-03` | `UpdateRecipeUseCase` (receta libre, incl. `mealSlots`) | N1 BDD, N2 Widget, N3 RPC, N4 E2E |
| `CU-03.2` | `cu03_gestionar_recetas.feature` | `@hito-0.1 @CU-03` | `DeleteRecipeUseCase` (receta libre) | N1 BDD, N2 Widget, N3 SQL, N4 E2E |
| `CU-03.3` | `cu03_gestionar_recetas.feature` | `@hito-0.2 @CU-03` | `RecipeUsageQueryPort`, `RecipeInUseInActiveMenu`, `FOR UPDATE` + `RESTRICT` | N1 BDD, N2 Widget, N3 SQL/RPC, N4 E2E |
| `CU-03.4` | `cu03_gestionar_recetas.feature` | `@hito-0.1 @CU-03` | Filtrado de catálogo por `MealSlotType` con contadores y estado vacío filtrado | N1 BDD, N2 Widget, N4 E2E |
| `CU-04.1` | `cu04_asignar_menu.feature` | `@hito-0.2 @CU-04` | `AssignDishToSlotUseCase` (`1x`, todos los miembros `1..N`) | N1 BDD, N2 Widget, N3 RPC, N4 E2E |
| `CU-04.2` | `cu04_asignar_menu.feature` | `@hito-0.2 @CU-04` | Apilado `PH-10` en mismo hueco + etiquetas por miembro | N1 BDD, N2 Widget, N3 RPC, N4 E2E (2.º cliente) |
| `CU-04.3` | `cu04_asignar_menu.feature` | `@hito-0.2 @CU-04` | Multiplicador `2x` en tablero y escalado | N1 BDD, N2 Widget, N3 RPC, N4 E2E |
| `CU-05.1` | `cu05_desasignar_menu.feature` | `@hito-0.2 @CU-05` | `RemoveDishAssignmentUseCase` selectivo en hueco apilado | N1 BDD, N2 Widget, N3 Realtime DELETE, N4 E2E |
| `CU-05.2` | `cu05_desasignar_menu.feature` | `@hito-0.2 @CU-05` | Liberación de bloqueo `CU-03.3` tras retirar del menú | N1 BDD, N2 Widget, N3 SQL, N4 E2E |
| `CU-06.1` | `cu06_consolidacion.feature` | `@hito-0.3 @CU-06` | `ConsolidationEngine` (`g ↔ kg`, multiplicadores, trim/case) | N1 BDD + TDD, N3 RPC, N4 E2E |
| `CU-06.2` | `cu06_consolidacion.feature` | `@hito-0.3 @CU-06` | Umbral `< 1000 ml` y decimales limpios `0,5x` (`0,5 unidades`) | N1 BDD + TDD |
| `CU-06.3` | `cu06_consolidacion.feature` | `@hito-0.3 @CU-06` | Consolidación de `"al gusto"` en una línea sin aritmética | N1 BDD + TDD |
| `CU-06.4` | `cu06_consolidacion.feature` | `@hito-0.3 @CU-06` | Convivencia separada de magnitudes incompatibles sin error | N1 BDD + TDD |
| `CU-06.5` | `cu06_consolidacion.feature` | `@hito-0.3 @CU-06` | `GenerateShoppingListUseCase` limpiando menú obsoletos (pendientes y comprados) y respetando comprados vigentes (sin duplicar) y libres (`C3.1`) | N1 BDD, N3 RPC ACID, N4 E2E |
| `CU-07.1` | `cu07_items_libres.feature` | `@hito-0.3 @CU-07` | `AddFreeShoppingItemUseCase` (texto plano, sin unidad) | N1 BDD, N2 Widget, N3 CHECK, N4 E2E |
| `CU-07.2` | `cu07_items_libres.feature` | `@hito-0.3 @CU-07` | No fusión de ítem libre con ingrediente de menú homónimo | N1 BDD, N3 SQL |
| `CU-07.3` | `cu07_items_libres.feature` | `@hito-0.3 @CU-07` | `DeleteFreeShoppingItemUseCase` | N1 BDD, N2 Widget, N3 Realtime DELETE, N4 E2E |
| `CU-08.1` | `cu08_compra.feature` | `@hito-0.3 @CU-08` | `ToggleShoppingItemPurchasedUseCase` (marcar/desmarcar) | N1 BDD, N2 Widget, N3 SQL, N4 E2E |
| `CU-08.2` | `cu08_compra.feature` | `@hito-0.3 @CU-08` | Tachado concurrente independiente sin sobrescritura | N1 BDD, N3 Realtime, N4 E2E (2.º `SupabaseClient`) |
| `CU-09.1` | `cu09_nuevo_menu.feature` | `@hito-0.3 @CU-09` | Cancelación de diálogo obligatorio `"Nuevo menú"` | N1 BDD, N2 Widget, N4 E2E |
| `CU-09.2` | `cu09_nuevo_menu.feature` | `@hito-0.3 @CU-09` | `StartNewWeeklyMenuUseCase` (limpia comprados, conserva pendientes) | N1 BDD, N2 Widget, N3 RPC ACID, N4 E2E |
| `CU-10.1` | `cu10_ajuste_cantidad.feature` | `@hito-0.3 @CU-10` | `AdjustPendingMenuItemQuantityUseCase` (`1,2 kg → 800 g`) | N1 BDD + TDD, N2 Widget, N3 SQL, N4 E2E |
| `CU-10.2` | `cu10_ajuste_cantidad.feature` | `@hito-0.3 @CU-10` | Rechazo de cantidad vacía, `0` o negativa en ajuste | N1 BDD, N2 Widget, N3 CHECK |
| `CU-10.3` | `cu10_ajuste_cantidad.feature` | `@hito-0.3 @CU-10` | Bloqueo de ajuste en `"al gusto"` y en ítems comprados | N1 BDD, N2 Widget, N3 SQL guard |
| `CU-10.4` | `cu10_ajuste_cantidad.feature` | `@hito-0.3 @CU-10` | Regeneración sobrescribe ajuste previo en pendiente de menú | N1 BDD, N3 RPC, N4 E2E |

*(Total: 31 escenarios — 9 en Hito 0.1, 6 en Hito 0.2, 16 en Hito 0.3 — complementados por TDD unitario de `Quantity` (`0,1 + 0,2`, `1,2 - 0,4`, `0,25 × 0,5 = 0,125 → 0,12`, umbral `999`/`1000`), `MealSlotType`, `DiagnosticLogger` (redacción de secretos) y degradación honesta sin red).*

### 7.3. Fakes de contrato, Contract Tests y reglas `G1`–`G5`

- **Fakes reactivos en memoria (`test/helpers/fakes/`):**
  - `FakeHouseholdRepository`, `FakeActiveProfileStore`, `FakeRecipeRepository`, `FakeWeeklyMenuRepository` (implementa también `RecipeUsageQueryPort`), `FakeShoppingListRepository`, `FakeSyncStatusPort`, `FakeDiagnosticLogger`, `SequentialIdGenerator`.
  - Todos emiten instantáneas mediante `StreamController<T>.broadcast()` para comportarse igual que los adaptadores reales en Niveles 1 y 2.
- **Contract Tests (`test/helpers/contracts/`):** suite compartida parametrizada que corre tanto contra los *Fakes* (Nivel 1) como contra los adaptadores Supabase sobre PostgreSQL local (Nivel 3, `@Tags(['integration'])`), garantizando equivalencia semántica.
- **Verificador arquitectónico (`test/architecture/architecture_test.dart`):** valida en `< 100 ms` las cinco reglas bloqueantes de [ADR-007](../adrs/ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md):
  - **G1:** cero imports de Flutter/UI/SDKs externos en `**/domain/**` y `**/application/**`.
  - **G2:** cero directivas `part '*.g.dart'` / `part '*.freezed.dart'` en `**/domain/**` y `**/application/**`.
  - **G3:** aislamiento hexagonal y ubicación de puertos (`domain` no importa fuera ni declara puertos `*_port.dart`/`abstract interface class`; todos los puertos viven en `application/ports/`; `application` no importa `infrastructure`/`presentation`; `infrastructure` no importa casos de uso de `application/` ni `presentation`; `presentation` no importa `infrastructure`).
  - **G4:** cumplimiento estricto del DAG `shared ← household ← recipes ← weekly_menu ← shopping_list` apuntando solo a `domain` y `application/ports/` aguas arriba (además de `shared/presentation` desde `presentation` y `shared/infrastructure` desde `infrastructure`).
  - **G5:** cero imports de `dart:io` fuera de `**/infrastructure/**`.

### 7.4. Progresión de la suite E2E automatizada (`integration_test/`)

| Hito / Tarea | Archivo en `integration_test/` | Alcance E2E contra Android + Supabase CLI local (sin Fakes) |
| --- | --- | --- |
| **`T0.12`** | `app_smoke_test.dart` | Arranque silencioso con `SupabaseSessionBootstrap`, validación de conexión al hogar semilla y pantalla base en verde. |
| **`T1.5`** | `milestone_01_e2e_test.dart` | Selección inicial de perfil (`CU-01.1`), reinicio comprobando persistencia local, cambio rápido (`CU-01.2`) y CRUD completo de recetas (`CU-02`, `CU-03.1`–`3.2`). |
| **`T2.5`** | `milestone_02_e2e_test.dart` | Apilado concurrente en tablero 7×4 con 2.º `SupabaseClient` (`CU-04.2`), multiplicador `2x`, etiquetas `1..N`, verificación de bloqueo `CU-03.3` y desbloqueo `CU-05.2`. |
| **`T3.5`** | `milestone_03_e2e_test.dart` | Ciclo íntegro: receta → menú → generar lista (`CU-06`) → ítem libre (`CU-07`) → ajuste despensa (`CU-10`) → **tachado simultáneo real con 2.º `SupabaseClient` (`CU-08.2`)** → `"Nuevo menú"` confirmando limpieza selectiva (`CU-09.2`). |

### 7.5. Comandos obligatorios de verificación de cierre

- **Verificación rápida (toda tarea de código, `< 5 s`):**
  ```bash
  dart format --output=none --set-exit-if-changed . && \
  dart analyze --fatal-infos --fatal-warnings && \
  flutter test --exclude-tags integration
  ```
- **Integración PostgreSQL + RLS + Realtime (tareas de `infrastructure/` y cierres de hito):**
  ```bash
  flutter test --tags integration
  ```
- **Suite E2E automatizada (`T0.12`, `T1.5`, `T2.5`, `T3.5` y CI a `main`):**
  ```bash
  flutter test integration_test/ \
    --dart-define-from-file=config/supabase-credentials.local.json \
    --dart-define-from-file=config/bootstrap.local.json
  ```

## 8. Operativa local, CI, distribución y plan de paralelismo

### 8.1. Scripts operativos (`scripts/`) y seguridad en repositorio público (`ADR-006`, `ADR-008`)

| Script | Responsabilidad exacta | Reglas de seguridad |
| --- | --- | --- |
| `scripts/setup_local_env.sh` | Ejecuta `supabase start` / `supabase db reset`, extrae URL y `anon key` de `supabase status` y genera `config/supabase-credentials.local.json` y `config/bootstrap.local.json`. | Ambos archivos generados quedan en `.gitignore`. |
| `scripts/seed_cloud_household.sh` | Pide o lee `SUPABASE_SERVICE_ROLE_KEY` en memoria (`env`), crea/actualiza la cuenta técnica en Supabase Cloud fijando `app_metadata.household_id` y hace *upsert* idempotente (`ON CONFLICT DO NOTHING`) de `households` y los 2 `members` iniciales (`"Agustín"` y `"María"`). | **Nunca** guarda `SERVICE_ROLE_KEY` en disco ni trunca tablas de recetas, menú o lista. |
| `scripts/build_dogfood_apk.sh` | Comprueba existencia de `config/key.properties`, `config/upload-keystore.jks`, `config/supabase-credentials.json` y `config/bootstrap.json`; compila `flutter build apk --release` inyectando ambos JSON con `--dart-define-from-file`. | El `.apk` solo se entrega por `adb install -r` o LAN privada; prohibido subirlo a GitHub. |
| `scripts/check_cloud_health.sh` | Verifica en `< 2 s` que el proyecto Supabase Cloud responde HTTP 200 antes de ir a comprar (detección temprana de pausa tras >7 días en Free Tier). | Usa únicamente `config/supabase-credentials.json`. |

**Entradas obligatorias en `.gitignore` desde `T0.12`:**

```gitignore
config/*.json
!config/*.example.json
config/*.jks
config/key.properties
```

### 8.2. Workflows de GitHub Actions (`.github/workflows/`)

1. **`fast-verify.yml`** (en cada `push` y `pull_request`): configura `mise`, ejecuta `flutter pub get`, `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos --fatal-warnings` y `flutter test --exclude-tags integration`.
2. **`integration-e2e.yml`** (en `pull_request` y `push` a `main`): configura `mise`, levanta `supabase start` en runner Linux con Docker, ejecuta `scripts/setup_local_env.sh`, corre `flutter test --tags integration` y ejecuta `flutter test integration_test/` sobre emulador Android con aceleración KVM. **Cero secretos de Supabase Cloud y cero `upload-artifact` de `.apk`.**

### 8.3. Contrato de `README.md` y `AGENTS.md` (raíz del repositorio)

Ambos se crean en `T0.12` siguiendo [ADR-010](../adrs/ADR-010-estructura-del-repositorio-y-flujo-de-trabajo-asistido-con-ia.md):

- **`README.md` (puerta de entrada humana del proyecto):** presenta qué es **Mise and Batch**, estado del Slice 0, stack y arquitectura resumida, prerrequisitos locales (`mise`, Docker, Android SDK), guía de arranque local y ejecución de los 4 niveles de tests, flujo privado de compilación/despliegue del `.apk` (recordando la higiene de secretos en repo público), referencia explícita a [project-management.md](../project-management.md) sobre cómo se organiza y gestiona el proyecto (estados, paralelismo, fichas *just-in-time* y commits) y enlaces directos a la documentación en `docs/`.
- **`AGENTS.md` (máximo 80 líneas, índice para agentes de IA):**
  1. Índice de fuentes de verdad y gobernanza (enlaces obligatorios a [project-management.md](../project-management.md), `slice-0-definition.md`, `docs/adrs/README.md`, `tech-spec.md`, `backlog.md` y `docs/slice-0/tasks/`).
  2. Mapa en 6 líneas del DAG modular y capas (`lib/src/` y `lib/app/`).
  3. Lista compacta de guardrails negativos del Slice 0 (sección 1.2).
  4. Comandos exactos de verificación (sección 7.5) y regla de escalado si un carril paralelo necesita tocar archivos fuera de su *file ownership*.

### 8.4. Mapa maestro de *file ownership* por tarea (`T0.12` y Fases 1–3)

Este mapa fija las rutas de escritura exactas que se copiarán en cada ficha *just-in-time* `docs/slice-0/tasks/T<fase>.<n>.md` para garantizar cero conflictos en los *git worktrees* paralelos ([ADR-010](../adrs/ADR-010-estructura-del-repositorio-y-flujo-de-trabajo-asistido-con-ia.md)):

| Tarea | Modo / Rama | Rutas de escritura exclusivas (*File Ownership*) | Solo lectura / Bloqueado |
| --- | --- | --- | --- |
| **`T0.12`** | Secuencial (`main`) | `README.md`, `AGENTS.md`, `mise.toml`, `pubspec.yaml`, `analysis_options.yaml`, `.gitignore`, `.github/workflows/`, `android/`, `config/*.example.json`, `supabase/`, `scripts/`, `lib/main.dart`, `lib/app/`, `lib/src/shared/`, `test/architecture/`, `test/helpers/gherkin_runner.dart`, `integration_test/app_smoke_test.dart`, `docs/slice-0/backlog.md` | `docs/product/`, `docs/adrs/` |
| **`T1.1`** | Secuencial | `lib/src/{shared,household,recipes}/{domain,application}/`, `test/features/cu0{1,2,3}_*.feature`, `test/steps/{household,recipes}_steps.dart`, `test/unit/{shared,household,recipes}/`, `test/helpers/{fakes,contracts}/`, ficha + `backlog.md` | `lib/app/`, `supabase/`, `presentation/`, `infrastructure/` |
| **`T1.2`** | Paralelo (`feat/t1.2-infra`) | `lib/src/{shared,household,recipes}/infrastructure/`, `supabase/migrations/`, `supabase/seed.sql`, `test/integration/{household,recipes}/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `presentation/`, `backlog.md` |
| **`T1.3`** | Paralelo (`feat/t1.3-ui`) | `lib/src/household/presentation/`, `test/widget/household/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `infrastructure/`, `recipes/`, `backlog.md` |
| **`T1.4`** | Paralelo (`feat/t1.4-ui`) | `lib/src/recipes/presentation/`, `test/widget/recipes/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `infrastructure/`, `household/`, `backlog.md` |
| **`T1.5`** | Secuencial (cierre Hito 0.1) | `lib/app/`, `integration_test/milestone_01_e2e_test.dart`, `docs/slice-0/tasks/`, `backlog.md` | — |
| **`T2.1`** | Secuencial | `lib/src/weekly_menu/{domain,application}/`, `test/features/cu0{3,4,5}_*.feature`, `test/steps/weekly_menu_steps.dart`, `test/unit/weekly_menu/`, `test/helpers/{fakes,contracts}/`, ficha + `backlog.md` | `lib/app/`, `supabase/`, `presentation/`, `infrastructure/` |
| **`T2.2`** | Paralelo (`feat/t2.2-infra`) | `lib/src/weekly_menu/infrastructure/`, `test/integration/weekly_menu/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `presentation/`, `backlog.md` |
| **`T2.3`** | Paralelo (`feat/t2.3-ui`) | `lib/src/weekly_menu/presentation/`, `test/widget/weekly_menu/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `infrastructure/`, `recipes/`, `backlog.md` |
| **`T2.4`** | Paralelo (`feat/t2.4-ui`) | `lib/src/recipes/presentation/` (activación visual de bloqueo `CU-03.3`), `test/widget/recipes/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `infrastructure/`, `weekly_menu/`, `backlog.md` |
| **`T2.5`** | Secuencial (cierre Hito 0.2) | `lib/app/`, `integration_test/milestone_02_e2e_test.dart`, `docs/slice-0/tasks/`, `backlog.md` | — |
| **`T3.1`** | Secuencial | `lib/src/shopping_list/{domain,application}/`, `test/features/cu0{6,7,8,9}_*.feature`, `test/features/cu10_*.feature`, `test/steps/shopping_list_steps.dart`, `test/unit/shopping_list/`, `test/helpers/{fakes,contracts}/`, ficha + `backlog.md` | `lib/app/`, `supabase/`, `presentation/`, `infrastructure/` |
| **`T3.2`** | Paralelo (`feat/t3.2-infra`) | `lib/src/shopping_list/infrastructure/`, `lib/src/shared/infrastructure/` (ajustes `SyncStatusPort` si aplica), `test/integration/shopping_list/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `presentation/`, `backlog.md` |
| **`T3.3`** | Paralelo (`feat/t3.3-ui`) | `lib/src/shopping_list/presentation/`, `test/widget/shopping_list/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `infrastructure/`, `weekly_menu/`, `backlog.md` |
| **`T3.4`** | Paralelo (`feat/t3.4-ui`) | `lib/src/weekly_menu/presentation/` (conexión de `WeeklyMenuCyclePort` para `CU-06` y `CU-09`), `test/widget/weekly_menu/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `infrastructure/`, `shopping_list/`, `backlog.md` |
| **`T3.5`** | Secuencial (cierre Hito 0.3) | `lib/app/`, `integration_test/milestone_03_e2e_test.dart`, `docs/slice-0/tasks/`, `backlog.md` | — |
