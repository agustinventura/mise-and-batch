# ADR-007: Estrategia de pruebas (BDD, TDD) y guardrails de calidad

- **Estado:** Aprobado
- **Fecha:** 2026-12-26
- **Tarea relacionada:** `T0.7` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto transversal en Slices 1–4)

## 1. Contexto

Con [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) y [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) aprobados, **Mise and Batch** se construye como un **Cliente Móvil con Dominio Local (*Thick Client*)** en **Flutter y Dart 3** (compilado a `.apk` Android en el Slice 0 y desarrollado sobre **Linux**), organizado mediante **Arquitectura Hexagonal pragmática** en cinco módulos acíclicos (`shared ← household ← recipes ← weekly_menu ← shopping_list`), con **Supabase / PostgreSQL** ([ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md), [ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md), [ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)) y con un núcleo `domain`/`application` libre de `build_runner`.

Antes de redactar `docs/slice-0/tech-spec.md` (`T0.11`) e iniciar el *scaffolding* (`T0.12`), debemos fijar la **estrategia completa de pruebas (BDD, TDD, integración y E2E automatizado)** y los **guardrails de arquitectura** bajo cuatro condicionantes:

1. **Especificación ejecutable en archivos `.feature` reales (`CU-01` a `CU-10`) sin `build_runner`:** los **30 escenarios de aceptación (*Dado / Cuando / Entonces*)** de [slice-0-definition.md](../product/slice-0-definition.md) deben vivir como archivos `.feature` legibles en Gherkin (español) ejecutados directamente en la suite automatizada, respetando la prohibición de generación de código (`build_runner`) fijada en [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md).
2. **Habilitación del paralelismo por micro-hito ([project-management.md](../project-management.md)):** cada micro-hito (`T1.1`, `T2.1`, `T3.1`) cierra primero el dominio + escenarios `.feature` + *Fakes* de contrato en memoria; al congelarse los puertos se paralelizan en *worktrees* independientes `infrastructure/` y `presentation/`.
3. **E2E automatizados definidos desde el Slice 0 (escalables a Slices 1–4):** depender de pruebas E2E exclusivamente manuales en los dos móviles de casa no escala al abrir a hogares externos (Slices 1, 3 y 4) y aplazar su diseño introduciría una deuda costosa después. La arquitectura E2E automatizada debe nacer operativa desde el *scaffolding* (`T0.12`) y ampliarse al cierre de cada micro-hito (`T1.5`, `T2.5`, `T3.5`).
4. **Red de seguridad determinista para agentes de IA:** formato canónico, análisis estático estricto y verificación automática en cada `flutter test` de todas las fronteras arquitectónicas de `ADR-001` y `ADR-002`.

## 2. Opciones evaluadas

### 2.1. Dimensión A: Ejecución de archivos `.feature` (Gherkin) sin `build_runner`

#### Opción A1: Archivos `.feature` reales en español + mini-runner Gherkin ligero en Dart puro sobre `flutter test` (Elegida)

Los escenarios de `CU-01` a `CU-10` se escriben como archivos `.feature` estándar en español (`# language: es`, bajo `test/features/`) y se ejecutan mediante un *runner* mínimo en Dart puro (~100 líneas en `test/helpers/gherkin_runner.dart`) que lee los `.feature` en tiempo de ejecución y registra dinámicamente un `group()` por `Característica` y un `test()` nativo de `flutter test` por cada `Escenario`, despachando cada paso (`Dado`, `Cuando`, `Entonces`, `Y`, `Pero` y tablas `| col |`) contra definiciones de pasos en Dart con modo estricto (*fail-fast* ante pasos sin coincidencia o ambiguos).

- **Pros:**
  - **Archivos `.feature` reales sin `build_runner` ni dependencias externas:** cumple al 100 % [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) y elimina el riesgo de paquetes de terceros desactualizados al subir de versión de Flutter.
  - **Integración nativa 1:1 con `flutter test`:** cada escenario aparece como un test individual filtrable por `--name`, `--tags` (`@CU-06`, `@hito-0.3`) y ejecutable en `< 1 s` en Linux sin emulador.
  - **Cobertura exacta de la sintaxis necesaria:** soporta `Característica`, `Antecedentes`, `Escenario`, `Dado/Cuando/Entonces/Y/Pero`, `@tags` y tablas de datos para listas de ingredientes y menús, sin cargar con complejidad innecesaria.
- **Contras:**
  - El enlace entre el texto de un paso en `.feature` y su función Dart se resuelve por `RegExp` en ejecución en vez de en compilación (mitigado por el modo *fail-fast* del runner y ejecución obligatoria en `< 1 s` en cada tarea).

#### Opción A2: Paquete `package:gherkin` en tiempo de ejecución

Usa el motor `gherkin` de `pub.dev` para parsear `.feature` en *runtime* mediante clases `Given1`/`When1`/`Then1` registradas manualmente.

- **Pros:** evita `build_runner` y ofrece soporte completo de Gherkin ya escrito.
- **Contras:** corre bajo su propio runner (`GherkinRunner().execute(...)`) en lugar de registrar cada escenario como `test()` nativo de `flutter test` (rompiendo filtrado individual, integración con el IDE y salida unificada de CI), y tiene una cadencia de mantenimiento más baja frente al SDK `stable` de Flutter.

#### Opción A3: `.feature` con generadores de código (`bdd_widget_test` o `pickled_cucumber` en Flutter)

Genera archivos `*_test.dart` o `*.pickled.dart` a partir de `.feature` usando `build_runner` (necesario en Flutter porque `dart:mirrors` no está disponible).

- **Pros:** verificación estática tras regenerar código e integración con `flutter test`.
- **Contras:** **colisiona directamente con [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md)** al introducir `build_runner` y archivos generados en cada cambio de escenario, penalizando el bucle TDD y generando conflictos de *merge* entre *worktrees* paralelos.

| Criterio | A1: `.feature` + mini-runner en `flutter test` (Elegida) | A2: `package:gherkin` (*runtime*) | A3: `bdd_widget_test` / `pickled_cucumber` |
| --- | :---: | :---: | :---: |
| Archivos `.feature` reales en español (`# language: es`) | **Sí** | **Sí** | **Sí** |
| Cero `build_runner` (`ADR-002`) | **Sí** | **Sí** | **No** |
| Integración nativa escenario a escenario en `flutter test` | **Total** (`group`/`test` nativos) | Baja (runner propio separado) | Total |
| Velocidad y estabilidad ante upgrades de Flutter | **Muy alta (`< 1 s`, 0 deps)** | Media (dependencia comunitaria) | Media (paso previo de *codegen*) |

### 2.2. Dimensión B: Estrategia de pruebas E2E automatizadas desde el Slice 0

#### Opción B1: `integration_test` oficial de Flutter contra Supabase CLI local + 2.º `SupabaseClient` *headless* para concurrencia (Elegida)

La suite E2E vive en `integration_test/` usando el paquete **1st-party `integration_test`** del SDK de Flutter. Monta la **aplicación real completa** (UI Material 3, `GoRouter`, Riverpod, `SupabaseSessionBootstrap`, adaptadores reales de `infrastructure/`, Realtime y PostgreSQL local en Docker con RLS activo — **cero *Fakes***) sobre un **emulador Android** (en local y en CI) o dispositivo Android conectado por ADB. Para validar concurrencia multi-dispositivo (`CU-08.2`, `CU-04.2`, bloqueo concurrente `CU-03.3`) de forma determinista y escalable sin orquestar dos emuladores gráficos, el propio test instancia un **segundo `SupabaseClient` real en Dart (*Dispositivo B*)** autenticado sobre el mismo hogar que ejecuta mutaciones reales contra PostgreSQL mientras el test verifica que la UI real del emulador (*Dispositivo A*) converge por Realtime (y viceversa).

- **Pros:**
  - **Automatizada y escalable desde `T0.12` hasta el Slice 4:** un solo emulador Android + Supabase CLI en Docker permite correr E2E reproducibles en local y CI sin la inestabilidad de sincronizar 2 emuladores gráficos.
  - **100 % SDK oficial en Dart 3:** reutiliza exactamente la misma API (`WidgetTester`, `find`, `tap`, `drag`) que los *Widget Tests*, sin aprender ni mantener un lenguaje externo.
  - **Fidelidad real completa:** valida migraciones SQL, RLS (`ADR-006`), `REPLICA IDENTITY FULL` (`ADR-004`), RPCs (`ADR-003`) y UI Material 3 de extremo a extremo.
  - **Camino aditivo a Slices 1–4:** en el Slice 1 prueba gestos *drag-and-drop* reales (`PH-3`), en el Slice 2 valida persistencia SQLite tras reinicio (`PH-9`), y en el Slice 3 ejecuta la misma suite en emulador iOS y puede extenderse de forma aditiva con **Patrol** si se necesita interactuar con diálogos nativos del SO (`PH-7` *Share Sheet*, permisos `PH-8`).
- **Contras:**
  - Requiere un emulador Android (o teléfono Android por ADB) + Docker local para ejecutar el nivel E2E (acotado al cierre de micro-hito y job dedicado en CI, sin frenar el bucle `< 5 s` de Niveles 1 y 2).

#### Opción B2: Patrol (`patrol` / `patrol_cli`) desde el Slice 0

Framework basado en `integration_test` que añade automatización de diálogos nativos del sistema operativo (permisos, notificaciones, *Share Sheet*).

- **Pros:** cubre interacciones fuera del árbol Flutter (clave en Slice 3 para `PH-7` y `PH-8`).
- **Contras:** en el Slice 0 **no existen permisos nativos, notificaciones ni *Share Sheet***; introducir `patrol_cli` y su configuración nativa Gradle hoy adelanta complejidad sin uso (YAGNI). Como Patrol se apoya sobre `integration_test`, incorporarlo en el Slice 3 es puramente aditivo.

#### Opción B3: Maestro (flujos E2E en YAML externo)

Motor de pruebas de caja negra basado en flujos declarativos `.yaml` sobre el árbol de accesibilidad.

- **Pros:** sintaxis sencilla para flujos lineales de una sola app.
- **Contras:** introduce un runtime y lenguaje extra (YAML), impide abrir un segundo `SupabaseClient` programático dentro del mismo test para aserciones precisas de sincronización concurrente y añade una pieza adicional que instalar en Linux/CI.

#### Opción B4: Validación E2E exclusivamente manual en los 2 móviles físicos

- **Contras:** **descartada** porque no escala al abrir a más hogares en Slices 1–4, no protege frente a regresiones en CI y obliga a construir infraestructura E2E bajo presión en fases posteriores. La comprobación manual en los 2 móviles reales se conserva únicamente como **verificación práctica complementaria de ergonomía táctil a una mano y cobertura móvil real** antes del *dogfooding*.

| Criterio | B1: `integration_test` + 2.º cliente Supabase (Elegida) | B2: Patrol desde Slice 0 | B3: Maestro (YAML) | B4: Solo E2E manual |
| --- | :---: | :---: | :---: | :---: |
| Escalable a Slices 1–4 y ejecutable en CI | **Sí** (Android hoy, iOS mañana) | Sí | Sí | **No** |
| Prueba concurrencia real (`CU-08.2`) sin 2 emuladores | **Sí** (2.º `SupabaseClient` real) | Sí | Difícil (sin SDK Dart) | Solo manual |
| Complejidad de setup en Slice 0 (YAGNI) | **Baja** (1st-party SDK Flutter) | Media-Alta (`patrol_cli` + Gradle) | Media (CLI + YAML) | Nula |
| Extensible a permisos/Share Sheet en Slice 3 (`PH-7`/`08`) | **Sí** (extensión aditiva a Patrol) | Nativo hoy (sin uso en S0) | Parcial | N/A |

### 2.3. Dimensión C: Guardrails automatizados de estilo y arquitectura

- **Opción C1 — `dart format` + `dart analyze` estricto + `test/architecture/architecture_test.dart` en Dart puro dentro de `flutter test` (Elegida):** cero dependencias de terceros, inmune a upgrades de Flutter, `< 100 ms` en cada `flutter test` y mensajes de error exactos citando las reglas de `ADR-001` y `ADR-002` (incluyendo prohibición de `part '*.g.dart'`) para autocorrección inmediata de agentes de IA.
- **Opción C2 — Librerías de tests de arquitectura estilo ArchUnit (`dart_arch_test`, `arch_test`):** `dart_arch_test` (`^0.3.x`) ofrece una API fluida muy cercana a ArchUnit dentro de `flutter test` (capas hexagonales, aislamiento de *slices* y detección de ciclos por DFS), pero es un paquete comunitario aún joven acoplado a `package:analyzer` (sensible a actualizaciones de Flutter `stable`), mientras que `arch_test` está prácticamente inactivo. Se descarta por ahora frente a ~120 líneas sin dependencias, dejando abierta una sustitución trivial en el futuro al vivir ambas en el mismo archivo `test/architecture/architecture_test.dart`.
- **Opción C3 — Plugins de lint (`architecture_lints` / `import_lint` sobre `custom_lint`, o `DCM`):** aportan avisos en vivo en el IDE, pero se acoplan a versiones internas de `analyzer`/`custom_lint`, añaden consumo de RAM/latencia y licencias o roturas al actualizar Flutter `stable`.
- **Opción C4 — Revisión manual exclusiva:** descartada por insuficiencia frente al paralelismo en *worktrees* con IA.

## 3. Decisión

Adoptamos **Opción A1 + Opción B1 + Opción C1**:

1. **BDD con archivos `.feature` reales en español (`# language: es`)** ejecutados por un **mini-runner Gherkin en Dart puro integrado en `flutter test`** (cero `build_runner`), complementado con **TDD de grano fino** en entidades, `Quantity` y `ConsolidationEngine` usando **Fakes de contrato en memoria**.
2. **Pirámide automatizada de 4 niveles desde el Slice 0**, incluyendo **pruebas E2E automatizadas con `integration_test`** sobre emulador/dispositivo Android + Supabase CLI local (con un 2.º `SupabaseClient` real para concurrencia `CU-08.2` y `CU-04.2`), configuradas desde `T0.12` y ampliadas en cada cierre de micro-hito (`T1.5`, `T2.5`, `T3.5`).
3. **Guardrails automatizados bloqueantes** (`dart format`, `dart analyze --fatal-infos --fatal-warnings` y `test/architecture/architecture_test.dart` para las reglas **G1–G5**).

### 3.1. Convención BDD con `.feature` reales, TDD y Fakes de contrato

Los 30 escenarios de aceptación de [slice-0-definition.md](../product/slice-0-definition.md) viven como archivos `.feature` en `test/features/` (`cu01_perfil.feature` .. `cu10_ajuste_cantidad.feature`), ejecutados en Nivel 1 contra casos de uso reales + *Fakes* en memoria:

```gherkin
# language: es
@hito-0.3 @CU-06
Característica: CU-06 Generar y regenerar la lista de la compra consolidada

  Escenario: CU-06.1 — Consolidación con multiplicadores y conversión métrica
    Dado un menú semanal activo con los siguientes ingredientes escalados:
      | ingrediente | cantidad | unidad | multiplicador |
      | Arroz       | 600      | gramos | 1x            |
      | arroz       | 0.5      | kilos  | 1x            |
      | Arroz       | 200      | gramos | 2x            |
    Cuando el usuario genera la lista de la compra
    Entonces la lista pendiente contiene una única línea de menú "Arroz" con "1,5 kilos"
```

- **Reglas del mini-runner (`test/helpers/gherkin_runner.dart`):**
  - Registra cada `Característica` como `group(...)` y cada `Escenario` como `test(...)` nativo de `flutter test`, propagando las etiquetas `@...` como `tags` de `flutter_test`.
  - **Modo estricto (*fail-fast*):** falla inmediatamente si un paso del `.feature` no coincide con ninguna definición, si coincide con más de una (ambigüedad) o si falla el parseo de un parámetro/tabla.
  - **Sin duplicación innecesaria:** los *step definitions* (`test/steps/`) se organizan por módulo respetando el DAG de `ADR-001` y reutilizan los mismos **Fakes de contrato** (`test/helpers/fakes/`) usados en Nivel 2.
- **TDD de grano fino complementario:** cubre casos frontera matemáticos y de invariantes (`0,1 + 0,2`, `1,2 - 0,4`, `0,25 × 0,5 = 0,125` sin redondear al alza, umbral `999 g` vs. `1000 g → 1 kg`, inmunidad de `"al gusto"`).
- **Fakes frente a Mocks:** prohibido usar generadores de mocks (`mockito` / `build_runner`). Cada puerto de `application/ports/` tiene un *Fake* reactivo en memoria (`StreamController.broadcast()`) verificado por los mismos **Contract Tests** que su adaptador real en Nivel 3.

| Micro-hito (Tarea secuencial) | Archivos `.feature` en `test/features/` | Escenarios | Blindajes clave validados |
| --- | --- | :---: | --- |
| **Hito 0.1 (`T1.1`)** | `cu01_perfil`, `cu02_crear_receta`, `cu03_gestionar_recetas` (`3.1`–`3.2`) | 8 | Modelo `1:N`, título/ingrediente obligatorios, cantidad `> 0` y restricción estricta de `"al gusto"`. |
| **Hito 0.2 (`T2.1`)** | `cu04_asignar_menu`, `cu05_desasignar_menu`, `cu03_gestionar_recetas` (`3.3`) | 6 | Tablero 7×4, apilado `PH-10`, `0,5x`/`1x`/`2x`, relación `N:M` con miembros (`1..N`) y bloqueo `RecipeUsageQueryPort`. |
| **Hito 0.3 (`T3.1`)** | `cu06_consolidacion`, `cu07_items_libres`, `cu08_compra`, `cu09_nuevo_menu`, `cu10_ajuste_cantidad` | 16 | Conversión `g↔kg`/`ml↔l`, decimales exactos, magnitudes incompatibles, `PH-6`, despensa y ciclo de menú. |

### 3.2. Pirámide de pruebas automatizadas (Niveles 1 a 4)

```mermaid
flowchart TB
    L4["Nivel 4 (E2E automatizado desde T0.12): integration_test en Android + Supabase CLI local + 2.o SupabaseClient para concurrencia"]
    L3["Nivel 3 (~10 %): Integración de Infraestructura (Contract Tests, CHECK, RLS, REPLICA IDENTITY FULL y RPCs en Postgres local)"]
    L2["Nivel 2 (~15-20 %): Widget Tests headless (4 vistas en Linux con Fakes en ProviderScope, 0 emulador)"]
    L1["Nivel 1 (~70-75 %): Dominio y Aplicación — .feature Gherkin + TDD en memoria (Dart 3 puro + Fakes en menos de 1 s)"]

    L1 -->|"Mismos Fakes en ProviderScope"| L2
    L1 -->|"Contract Tests compartidos"| L3
    L2 -->|"App completa real (sin Fakes)"| L4
    L3 -->|"Postgres local + RLS + Realtime"| L4
```

| Nivel | Peso orientativo | Qué verifica exactamente | Herramientas y entorno | Velocidad objetivo | Cuándo se ejecuta |
| --- | :---: | --- | --- | :---: | --- |
| **Nivel 1: Dominio y Aplicación (`.feature` BDD + TDD)** | **~70–75 %** | Los 30 escenarios `.feature` de `CU-01`..`CU-10` y casos frontera de `Quantity`/`ConsolidationEngine` contra *Fakes* en memoria. | `flutter test --exclude-tags integration` en Linux (sin red, BD ni emulador). | **`< 1 s`** | En cada ciclo TDD, al cerrar toda tarea y en cada push de CI. |
| **Nivel 2: Presentación (*Widget Tests* *headless*)** | **~15–20 %** | Las 4 vistas en memoria con *Fakes* en `ProviderScope`: ocultación de cantidad en `"al gusto"` (`CU-02.4`), bloqueo en uso (`CU-03.3`), confirmación `"Nuevo menú"` (`CU-09.1`), restricción `CU-10.3`, banner sin red y objetivos `>= 48x48 dp`. | `flutter test --exclude-tags integration` (`WidgetTester` *headless* en Linux). | **`< 3 s`** | En toda tarea de UI/integración y en cada push de CI. |
| **Nivel 3: Integración de Infraestructura** | **~10 %** | Adaptadores reales de `infrastructure/`: *Contract Tests*, *mappers*, restricciones `CHECK`/`RESTRICT`/`NUMERIC(12, 4)`, RLS ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)), `REPLICA IDENTITY FULL` ([ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)), RPCs y *seed* idempotente. | `flutter test --tags integration` contra Supabase CLI local (Docker). | **`5–20 s`** | Al cerrar tareas de `infrastructure/` (`T1.2`, `T2.2`, `T3.2`), cierres de hito y CI. |
| **Nivel 4: E2E automatizado (`integration_test/`)** | **Flujos críticos E2E** | App real compilada en Android contra Supabase local: arranque silencioso + `CU-01` (`T0.12`/`T1.5`), CRUD recetas + tablero `7x4` + bloqueo `CU-03.3` (`T2.5`), ciclo completo con consolidación + `PH-6` + `CU-10` + **concurrencia Realtime real con 2.º `SupabaseClient` (`CU-08.2`, `CU-04.2`)** + `"Nuevo menú"` (`T3.5`). | `flutter test integration_test/` sobre emulador Android (CI/local) o dispositivo Android ADB + Supabase CLI local. | **`1–3 min`** | Desde `T0.12` (smoke), ampliado en `T1.5`, `T2.5`, `T3.5` y en job E2E de CI (por PR/merge a `main`). |

*(Complemento de dogfooding: al cerrar `T1.5`, `T2.5`, `T3.5` y `T4.4`, se instala el `.apk` en los 2 móviles físicos de casa para comprobar ergonomía táctil a una mano y comportamiento en red móvil real; la regresión E2E recae sobre la suite automatizada de Nivel 4).*

### 3.3. Guardrails automatizados de calidad y arquitectura

```mermaid
flowchart LR
    FMT["1. dart format"]
    ANA["2. dart analyze (estricto, 0 warnings)"]
    ARCH["3. architecture_test.dart (Reglas G1-G5)"]
    FAST["4. flutter test Niveles 1 y 2 (.feature + TDD + Widgets en menos de 5 s)"]
    INT["5. flutter test --tags integration (Nivel 3 Postgres local)"]
    E2E["6. flutter test integration_test/ (Nivel 4 Android + 2.o cliente Supabase)"]

    FMT --> ANA --> ARCH --> FAST --> INT --> E2E
```

1. **Formato determinista:** `dart format --output=none --set-exit-if-changed .`
2. **Análisis estático estricto (`analysis_options.yaml`):** `package:flutter_lints/flutter.yaml` con `strict-casts: true`, `strict-inference: true`, `strict-raw-types: true`, `always_use_package_imports: true`, `avoid_dynamic_calls: true`, `cancel_subscriptions: true`, `close_sinks: true` y `unawaited_futures: true`, validado con `dart analyze --fatal-infos --fatal-warnings`.
3. **Verificador de arquitectura (`test/architecture/architecture_test.dart`):** corre en `< 100 ms` dentro de `flutter test` inspeccionando `lib/**/*.dart` contra cinco reglas vinculantes:

| ID | Regla verificada automáticamente | Condición de fallo sobre `lib/` | ADR que protege |
| --- | --- | --- | --- |
| **G1** | **Pureza del núcleo (`domain` y `application`)** | Import de `package:flutter/**`, `dart:ui`, plugins nativos o SDKs externos (Supabase, Riverpod, GoRouter, etc.) dentro de `**/domain/**` o `**/application/**`. | `ADR-001`, `ADR-002` |
| **G2** | **Cero `build_runner` en el núcleo** | Presencia de `part '*.g.dart'` / `part '*.freezed.dart'` o archivos generados en `**/domain/**` o `**/application/**`. | `ADR-002` |
| **G3** | **Aislamiento entre anillos hexagonales y ubicación de puertos** | `domain` importa capas externas o declara puertos (`*_port.dart` / `abstract interface class`); puertos sueltos en `application/` fuera de `application/ports/`; `application` importa `infrastructure`/`presentation`; `infrastructure` importa casos de uso de `application/` (fuera de `ports/`) o `presentation`; o `presentation` importa `infrastructure` (solo `app/` cablea `infrastructure`). | `ADR-001`, `ADR-010` |
| **G4** | **Cumplimiento del DAG modular y Regla 1** | Inversión del orden `shared ← household ← recipes ← weekly_menu ← shopping_list` o importación desde otro módulo de algo distinto a `domain` o `application/ports/` (salvo `shared/presentation` desde `presentation` y `shared/infrastructure` desde `infrastructure`). | `ADR-001` |
| **G5** | **Portabilidad multiplataforma móvil** | Import de `dart:io` fuera de `**/infrastructure/**`, protegiendo la futura compilación iOS. | `ADR-002` |

### 3.4. Flujo operativo por micro-hito y comandos de verificación de cierre

```mermaid
sequenceDiagram
    participant Core as 1. Secuencial T1.1 / T2.1 / T3.1
    participant Freeze as Puertos, .feature y Fakes
    participant Infra as 2a. Carril A Infraestructura
    participant UI as 2b. Carriles B y C Presentación
    participant Close as 3. Cierre T1.5 / T2.5 / T3.5

    Core->>Core: TDD dominio + .feature Gherkin en verde con Fakes
    Core->>Freeze: Congela puertos, Fakes y architecture_test
    par Worktrees paralelos sin colisión de archivos
        Freeze->>Infra: Implementa adaptadores en infrastructure/ + Nivel 3
    and
        Freeze->>UI: Implementa vistas en presentation/ + Nivel 2 con Fakes
    end
    Infra->>Close: Integra persistencia y sync
    UI->>Close: Integra vistas
    Close->>Close: Ejecuta Niveles 1-3 + E2E automatizado integration_test/ + smoke táctil en 2 Android
```

Comandos obligatorios para marcar tareas como `[x]` en `docs/slice-0/tasks/`:

- **En toda tarea de código (Niveles 1, 2 y guardrails, `< 5 s`):**
  ```bash
  dart format --output=none --set-exit-if-changed . && dart analyze --fatal-infos --fatal-warnings && flutter test --exclude-tags integration
  ```
- **En tareas de `infrastructure/` (`T1.2`, `T2.2`, `T3.2`) y cierres de hito (`T1.5`, `T2.5`, `T3.5`):**
  ```bash
  flutter test --tags integration
  ```
- **En scaffolding (`T0.12`), cierres de hito (`T1.5`, `T2.5`, `T3.5`) y CI de integración a `main` (Nivel 4 E2E automatizado contra Supabase local + emulador/dispositivo Android):**
  ```bash
  flutter test integration_test/ \
    --dart-define-from-file=config/supabase-credentials.json \
    --dart-define-from-file=config/bootstrap.json
  ```

### 3.5. Límites de esta decisión (qué NO se decide aquí)

- **Configuración de Supabase CLI local, *seed* reproducible, emulador/CI y entrega del `.apk`:** corresponde a `ADR-008`.
- **Árbol físico detallado de carpetas (`lib/`, `test/features/`, `test/steps/`, `integration_test/`):** se consolida en `ADR-010`.
- **Sin metas artificiales de porcentaje de cobertura de líneas:** el criterio vinculante es **100 % de cobertura de los 30 escenarios `.feature`, reglas `G1`–`G5`, *Contract Tests* y flujos críticos E2E en `integration_test/`**.

## 4. Consecuencias

- **Positivas:**
  - **Especificación viva y legible en `.feature`:** los 30 escenarios de negocio son archivos Gherkin en español ejecutables sin `build_runner`, integrados escenario por escenario en `flutter test`.
  - **E2E escalable desde el primer día:** la inversión en `integration_test/` + 2.º `SupabaseClient` se paga una sola vez en `T0.12` y protege automáticamente todas las regresiones al escalar a múltiples hogares y a iOS.
  - **Bucle de desarrollo rápido:** Niveles 1 y 2 + `architecture_test.dart` siguen corriendo en `< 5 s` en Linux sin emulador, dejando Nivel 3 y Nivel 4 para cierres de carril/hito y CI.
- **Negativas / riesgos asumidos:**
  - El mini-runner Gherkin enlaza pasos por `RegExp` en ejecución y requiere mantener ~100 líneas de código interno de parseo.
  - La suite E2E de Nivel 4 añade el requisito de disponer de un emulador Android (o teléfono Android por ADB) + Docker local para correr en local y en CI.
- **Mitigación:**
  - El mini-runner falla en modo estricto (*fail-fast*) ante cualquier paso sin coincidencia o ambiguo y cuenta con sus propios tests unitarios desde `T0.12`.
  - `ADR-008` definirá el arranque reproducible de Supabase local + emulador Android en un solo comando y ejecutará Nivel 4 en CI solo en PRs/integraciones a `main` para no frenar el ciclo rápido de commits.

## 5. Impacto en Slices 1–4

| Slice | Evolución funcional | Evolución directa sobre esta estrategia (sin rehacer infraestructura de tests) |
| --- | --- | --- |
| **Slice 1** | Horizonte 14 días, diccionario `PH-2`, *drag-and-drop* `PH-3`, repetir `PH-4`, Revisión de Despensa y 3 hogares piloto. | Se añaden nuevos `.feature` en `test/features/`; `integration_test/` amplía la suite con gestos reales `tester.drag` (`PH-3`) y aislamiento RLS entre 2 hogares de prueba. |
| **Slice 2** | *Offline-First* integral `PH-9`, recálculo diferencial `PH-5`, propagación CRUD `PH-1`. | `.feature` de `PH-1`/`PH-5` en Nivel 1 (`< 1 s`); Nivel 3 y Nivel 4 verifican persistencia SQLite tras reinicio de app y convergencia con el 2.º `SupabaseClient` al reconectar. |
| **Slice 3** | *Magic Links* `PH-7`, avisos `PH-8`, embudo de activación y soporte iOS. | La misma suite `integration_test/` se ejecuta también en simulador iOS; si la interacción con *Share Sheet* o permisos del SO lo requiere, se incorpora **Patrol** de forma aditiva sobre los mismos tests. |
| **Slice 4** | *Drop-off analytics* y escala a 10–100 hogares. | La suite E2E automatizada ya madura actúa como red de regresión continua en cada *release* multiplataforma sin depender de pruebas manuales largas. |

## 6. Criterios de verificación

El cumplimiento de este ADR se comprobará en `docs/slice-0/tech-spec.md` (`T0.11`), en el *scaffolding* (`T0.12`) y al cierre de los Hitos `0.1`–`0.3`:

1. **Mini-runner `.feature` operativo desde `T0.12`:** `test/helpers/gherkin_runner.dart` corre dentro de `flutter test` sin `build_runner`, pasa sus propios tests unitarios (incluyendo fallo estricto ante paso no encontrado o ambiguo) y al cerrar `T3.1` ejecuta los **30 escenarios** de `test/features/cu01_*.feature`..`cu10_*.feature` en `< 1 s`.
2. **Guardrails estáticos y arquitectónicos activos desde `T0.12`:** `dart format`, `dart analyze --fatal-infos --fatal-warnings` y `test/architecture/architecture_test.dart` (reglas **G1–G5** con tests de casos válidos e inválidos) pasan en verde en local y en CI.
3. **Niveles 2 y 3 verificados:** las 4 vistas pasan *Widget Tests* *headless* usando los *Fakes* en `ProviderScope`, y `flutter test --tags integration` ejecuta *Contract Tests*, restricciones SQL/RLS y `REPLICA IDENTITY FULL` contra Supabase CLI local.
4. **Suite E2E automatizada (`integration_test/`) operativa desde `T0.12` y ampliada por hito:** existe un *smoke E2E* verde en `T0.12`, ampliado en `T1.5`, `T2.5` y `T3.5` incluyendo una prueba E2E automatizada de sincronización concurrente real (`CU-08.2`, `CU-04.2`) mediante un 2.º `SupabaseClient` contra Supabase local.
