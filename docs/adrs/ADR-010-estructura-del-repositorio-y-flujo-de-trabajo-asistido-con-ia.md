# ADR-010: Estructura del repositorio y flujo de trabajo asistido con IA

- **Estado:** Aprobado
- **Fecha:** 2026-12-26
- **Tarea relacionada:** `T0.10` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto transversal en Slices 1–4)

## 1. Contexto

Con las decisiones arquitectónicas previas cerradas ([ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) a [ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md) y [ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)) y [ADR-008](ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md) definiendo el entorno local, *seed* y distribución, falta consolidar dos aspectos operativos antes de redactar `docs/slice-0/tech-spec.md` (`T0.11`) y ejecutar el *scaffolding* (`T0.12`):

1. **Topología física del repositorio:** traducir los cinco módulos acíclicos (`shared`, `household`, `recipes`, `weekly_menu`, `shopping_list`), el cliente Android en Flutter/Dart 3, las migraciones Supabase y los cuatro niveles de tests en un árbol canónico sin sobreingeniería de paquetes ni carpetas vacías.
2. **Ejecución paralela con agentes de IA sin colisiones ni *scope creep*:** materializar el flujo híbrido de [project-management.md](../project-management.md) mediante un punto de entrada de contexto sin deriva documental y fronteras estrictas de archivos (*file ownership*) en *git worktrees* para los carriles paralelos de las Fases 1–3.

## 2. Opciones evaluadas

### 2.1. Dimensión A: Topología de paquetes del repositorio

- **Opción A1 — Monolito modular en un único paquete Flutter (`pubspec.yaml` único en raíz) (Elegida):** los cinco módulos viven bajo `lib/src/<modulo>/{domain,application,infrastructure,presentation}/` y la `Raíz de Composición` en `lib/app/` (+ `lib/main.dart`). El aislamiento entre capas y el DAG modular se fuerzan con `always_use_package_imports: true` y `test/architecture/architecture_test.dart` (reglas `G1`–`G5` de [ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md)). Aporta máxima simplicidad, un único `flutter test` y cero sobrecoste de gestión multi-paquete.
- **Opción A2 — Monorepo multi-paquete Dart/Flutter (`melos` o *Dart pub workspaces*):** un `pubspec.yaml` por módulo o capa ofrece aislamiento físico por compilador, pero introduce ceremonia excesiva en el Slice 0 (6–10 `pubspec.yaml`, sincronización de versiones y ejecución fragmentada de tests) para garantizar fronteras que `architecture_test.dart` ya verifica en `< 100 ms`.
- **Opción A3 — Organización plana por capas técnicas en `lib/`:** carpetas globales `lib/domain/`, `lib/infrastructure/`, `lib/presentation/`. Ya descartada en [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) por baja cohesión vertical y alta probabilidad de colisiones entre *worktrees* paralelos.

| Criterio | A1: Monolito modular único paquete (Elegida) | A2: Multi-paquete (`melos` / workspaces) | A3: Capas horizontales planas |
| --- | :---: | :---: | :---: |
| Fricción de *scaffolding* y mantenimiento (`T0.12`) | **Muy baja** (1 `pubspec.yaml`) | Alta (6–10 paquetes) | Baja |
| Velocidad de ciclo unificado (`analyze` + `test`) | **Máxima** (`< 5 s` en un comando) | Media (orquestación por paquete) | Alta |
| Verificación estricta de fronteras (`G1`–`G5`) | **Sí** (`architecture_test.dart` `< 100 ms`) | Sí (`pubspec` + analizador) | Parcial (sin frontera modular) |
| Aislamiento de rutas para *worktrees* paralelos | **Alto** (por módulo y subcapa) | Alto | Bajo (colisiones frecuentes) |

### 2.2. Dimensión B: Contexto para agentes de IA en el repositorio

- **Opción B1 — `AGENTS.md` conciso como índice de enrutamiento y guardrails negativos + fichas *just-in-time* `docs/slice-0/tasks/T<fase>.<n>.md` (Elegida):** `AGENTS.md` en la raíz actúa solo como mapa de lectura obligatoria, comandos de verificación y prohibiciones explícitas del Slice 0, delegando las reglas funcionales en [slice-0-definition.md](../product/slice-0-definition.md), las decisiones técnicas en `docs/adrs/` y el alcance/archivos editables de cada sesión en su ficha `tasks/T<fase>.<n>.md`.
- **Opción B2 — Archivo `AGENTS.md` monolítico con copia de requisitos y arquitectura:** duplica invariantes de [slice-0-definition.md](../product/slice-0-definition.md) y reglas de `ADR-001`..`009`; genera deriva documental rápida y consume ventana de contexto con texto redundante.
- **Opción B3 — Sin `AGENTS.md` en raíz (confiar solo en prompts manuales por sesión):** obliga al humano a repetir convenciones, comandos y prohibiciones en cada invocación, aumentando el riesgo de *scope creep* o edición fuera de frontera en *worktrees*.

| Criterio | B1: `AGENTS.md` índice + fichas JIT (Elegida) | B2: `AGENTS.md` monolítico duplicado | B3: Sin guía en raíz |
| --- | :---: | :---: | :---: |
| Riesgo de deriva respecto a ADRs y producto | **Mínimo** (referencia fuente única) | Alto (copias desincronizadas) | Medio (depende del prompt) |
| Precisión de *file ownership* por tarea paralela | **Alta** (5 campos en `tasks/T*.md`) | Baja (estático) | Variable y propensa a olvidos |
| Protección automática frente a *scope creep* | **Alta** (guardrails negativos fijos) | Media (ruido por exceso de texto) | Baja |

## 3. Decisión

Adoptamos **Opción A1 + Opción B1**: estructurar el repositorio como un **monolito modular en un único paquete Flutter** gobernado por `architecture_test.dart`, guiando a los agentes mediante un **`AGENTS.md` ligero de enrutamiento en raíz**, **fichas de tarea *just-in-time*** y un **protocolo estricto de 3 pasos con *git worktrees* por micro-hito**.

### 3.1. Árbol físico canónico del repositorio

El *scaffolding* de `T0.12` creará exactamente la siguiente disposición en la raíz —alineada con [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) (`android/` como único target móvil activo, sin `ios/`, `web/`, `linux/`, `macos/` ni `windows/`), [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md) (`supabase/`), [ADR-005](ADR-005-arquitectura-de-presentacion-navegacion-y-gestion-de-estado.md) (`lib/app/`), [ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md) (`config/` con secretos y *keystore* ignorados en `.gitignore`) y [ADR-008](ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md) (`mise.toml`, `.github/workflows/`, `scripts/`)—, omitiendo subcapas vacías cuando un módulo no las requiera en un hito y prohibiendo carpetas especulativas con `.gitkeep`:

```text
mise-and-batch/
├── .github/workflows/               # CI en dos niveles: fast-verify e integration-e2e (ADR-008)
├── README.md                        # Portada del proyecto, setup local, tests y enlaces a docs/
├── AGENTS.md                        # Índice de contexto, comandos y guardrails negativos para IA
├── mise.toml                        # Versiones fijadas de herramientas y tareas locales (ADR-008)
├── pubspec.yaml                     # Único paquete Dart/Flutter del cliente (Opción A1)
├── analysis_options.yaml            # Linter estricto y always_use_package_imports (ADR-007)
├── android/                         # Único target móvil activo en Slice 0 (ADR-002; sin ios/web/desktop)
├── config/                          # Plantillas *.example.json en Git; JSON reales y keystore ignorados (ADR-006/008)
│   ├── supabase-credentials.example.json
│   └── bootstrap.example.json
├── supabase/                        # Proyecto local Supabase CLI (ADR-003, ADR-006, ADR-008)
│   ├── config.toml
│   ├── migrations/
│   └── seed.sql
├── scripts/                         # Utilidades operativas de seed, verificación y despliegue local (ADR-008)
├── lib/
│   ├── main.dart                    # Punto de entrada mínimo hacia bootstrap
│   ├── app/                         # Raíz de Composición única (ADR-001, ADR-005, ADR-009)
│   │   ├── bootstrap.dart
│   │   ├── router.dart
│   │   └── di_overrides.dart
│   └── src/                         # Módulos del DAG: shared <- household <- recipes <- weekly_menu <- shopping_list
│       ├── shared/                  # {domain, application/ports, infrastructure, presentation}
│       ├── household/               # {domain, application (+ ports/), infrastructure, presentation}
│       ├── recipes/                 # {domain, application (+ ports/), infrastructure, presentation}
│       ├── weekly_menu/             # {domain, application (+ ports/), infrastructure, presentation}
│       └── shopping_list/           # {domain, application (+ ports/), infrastructure, presentation}
├── test/
│   ├── architecture/
│   │   └── architecture_test.dart   # Reglas bloqueantes G1-G5 en < 100 ms (ADR-007)
│   ├── helpers/                     # gherkin_runner.dart, fakes/ en memoria y contracts/ compartidos
│   ├── features/                    # cu01_*.feature .. cu10_*.feature en español (# language: es)
│   ├── steps/                       # Definiciones de pasos Gherkin organizadas por módulo
│   ├── unit/                        # TDD fino de entidades, Quantity y ConsolidationEngine (Nivel 1)
│   ├── widget/                      # Widget Tests headless por módulo/vista con Fakes (Nivel 2)
│   └── integration/                 # Adaptadores reales + Postgres local con @Tags(['integration']) (Nivel 3)
├── integration_test/                # Suite E2E automatizada Android + 2.o SupabaseClient (Nivel 4, ADR-007)
└── docs/
    ├── project-management.md        # Gobernanza, estados y plantilla de fichas
    ├── product/                     # Briefing, plan de slices, roadmap y slice-0-definition.md
    ├── adrs/                        # ADR-001 .. ADR-010, README.md y _template.md
    └── slice-0/                     # backlog.md, tech-spec.md, friction-log.md y tasks/{T,I,C}<fase>.<n>.md
```

### 3.2. Contexto para agentes de IA y fichas just-in-time

1. **Contrato de `AGENTS.md` (máximo ~80 líneas):** contiene únicamente **(a)** referencia a la forma de gestión del proyecto ([project-management.md](../project-management.md)) y orden de precedencia documental ([slice-0-definition.md](../product/slice-0-definition.md) > `docs/adrs/` > `docs/slice-0/tech-spec.md` > ficha activa en `docs/slice-0/tasks/`), **(b)** mapa resumido del DAG y capas de `lib/src/`, **(c)** lista de exclusiones del Slice 0 (sin login UI, sin `build_runner` en núcleo, sin *offline-first* `PH-9`, sin *drag-and-drop* `PH-3`, sin diccionario `PH-2`, sin telemetría), y **(d)** comandos exactos de verificación de [ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md) y [ADR-008](ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md).
2. **Fichas ejecutables `docs/slice-0/tasks/{T,I,C}<fase>.<n>.md`:** se crean justo antes de abrir cada micro-hito o intervención con los cinco campos obligatorios de [project-management.md](../project-management.md) (dependencias/contratos congelados, *file ownership* de escritura y solo lectura, criterios `CU-xx`, límite negativo "NO hacer" y comando de cierre). Los cambios de alcance urgentes (`C<fase>.<n>`) requieren además aprobación humana explícita y actualización previa en cascada de las fuentes de verdad según [project-management.md](../project-management.md).

### 3.3. Protocolo de ramas, git worktrees y fronteras de archivos

Cada micro-hito de implementación (Hitos `0.1`, `0.2` y `0.3` en [backlog.md](../slice-0/backlog.md)) ejecuta un ciclo determinista de tres pasos para impedir conflictos de *merge* y desviaciones de contratos:

```mermaid
flowchart LR
    P1["Paso 1 Secuencial (T1.1 / T2.1 / T3.1): domain + application + .feature + Fakes"]
    COMMIT1["Commit verde: Contratos congelados"]
    WTA["Paso 2 Carril A (worktree feat/tX.2-infra): infrastructure + supabase/migrations + test/integration"]
    WTB["Paso 2 Carril B (worktree feat/tX.3-ui): presentation vista A + test/widget"]
    WTC["Paso 2 Carril C (worktree feat/tX.4-ui): presentation vista B + test/widget"]
    P3["Paso 3 Secuencial (T1.5 / T2.5 / T3.5): merge + wiring lib/app + Niveles 1-4 + cierre backlog.md"]

    P1 --> COMMIT1
    COMMIT1 --> WTA
    COMMIT1 --> WTB
    COMMIT1 --> WTC
    WTA --> P3
    WTB --> P3
    WTC --> P3
```

| Paso del micro-hito | Rama y directorio de trabajo | Rutas permitidas para escritura (*File Ownership*) | Rutas bloqueadas (solo lectura) |
| --- | --- | --- | --- |
| **1. Núcleo y contratos (`T1.1`, `T2.1`, `T3.1`)** | Secuencial en `main` (o rama corta `feat/tX.1-core` integrada antes del Paso 2) | `lib/src/<mod>/{domain,application}/`, `test/{features,steps,unit}/`, `test/helpers/{fakes,contracts}/`, ficha propia y [backlog.md](../slice-0/backlog.md) | `lib/app/`, `supabase/` |
| **2a. Carril A — Infraestructura (`T1.2`, `T2.2`, `T3.2`)** | Worktree hermano `../mise-and-batch-wt-tX-2` en rama `feat/tX.2-infra` | `lib/src/<mod>/infrastructure/`, `supabase/migrations/`, `supabase/seed.sql`, `test/integration/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `presentation/`, [backlog.md](../slice-0/backlog.md) |
| **2b/2c. Carriles B y C — UI (`T1.3`–`1.4`, `T2.3`–`2.4`, `T3.3`–`3.4`)** | Worktrees hermanos `../mise-and-batch-wt-tX-3` / `wt-tX-4` en ramas `feat/tX.3-ui` / `feat/tX.4-ui` | Subcarpeta o archivos asignados de `lib/src/<mod>/presentation/` y `test/widget/<mod>/` | `pubspec.yaml`, `lib/app/`, `domain/`, `application/`, `infrastructure/`, [backlog.md](../slice-0/backlog.md) |
| **3. Integración y cierre (`T1.5`, `T2.5`, `T3.5`)** | Secuencial en workspace principal integrando ramas `feat/tX.*` | `lib/app/` (`ProviderScope` overrides en `di_overrides.dart`, rutas de `GoRouter` en `router.dart`, `bootstrap.dart`), `integration_test/`, `docs/slice-0/tasks/` y [backlog.md](../slice-0/backlog.md) | *(Ejecuta Niveles 1–4 completos, elimina worktrees temporales y cierra en commit atómico)* |

- **Regla de parada y escalado en carriles paralelos:** si un agente en el Paso 2 detecta una carencia en un puerto congelado de `application/ports/` o en un contrato de `domain/`/`application/`, o necesita añadir una dependencia en `pubspec.yaml`, **no edita el archivo bloqueado**; se detiene y escala el ajuste al coordinador para aplicarlo de forma controlada antes de continuar.
- **Disciplina de commits:** *Conventional Commits* en español (`feat(recipes): ...`, `test(shopping-list): ...`, `docs(slice-0): ...`), manteniendo un cierre atómico por tarea verificada en verde.

### 3.4. Límites de esta decisión (qué NO se decide aquí)

- **Gestión de versiones de binarios (`mise.toml`), ciclo de Docker/Supabase CLI, *seed* y distribución del `.apk`:** corresponde a [ADR-008](ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md).
- **Contratos Dart detallados, tablas SQL exactas y árbol de widgets por pantalla:** se especifican en `docs/slice-0/tech-spec.md` (`T0.11`).

## 4. Consecuencias

- **Positivas:**
  - Un único `pubspec.yaml` mantiene la ejecución de `dart analyze` y `flutter test` en pocos segundos mientras `architecture_test.dart` blinda las fronteras de módulos y capas.
  - El bloqueo explícito de `pubspec.yaml`, `lib/app/`, `backlog.md` y contratos `domain/` durante el Paso 2 elimina los conflictos de *merge* clásicos al trabajar con varios agentes en paralelo.
  - `AGENTS.md` como índice ligero evita contradicciones con [slice-0-definition.md](../product/slice-0-definition.md) y con los ADRs a medida que avanza el proyecto.
- **Negativas / riesgos asumidos:**
  - El compilador de Dart por sí solo no impide un `import` cruzado indebido dentro del mismo paquete hasta que se ejecuta `architecture_test.dart`.
  - Mantener varios *git worktrees* simultáneos con Supabase o análisis Dart consume espacio en disco y RAM adicional en la máquina local.
- **Mitigación:**
  - `architecture_test.dart` forma parte del comando obligatorio de cierre de **toda** tarea (`< 100 ms`) y del pipeline de CI ([ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md)).
  - Cada micro-hito abre como máximo tres *worktrees* efímeros que se eliminan (`git worktree remove`) inmediatamente en el Paso 3 (`T1.5`, `T2.5`, `T3.5`).

## 5. Impacto en Slices 1–4

- **Slice 1 (`PH-2`, `PH-3`, `PH-4`, Revisión de Despensa):** se replica la carpeta `docs/slice-1/` (`backlog.md`, `tech-spec.md`, `tasks/`) manteniendo intacto el árbol `lib/src/` y el mismo protocolo de 3 pasos con *worktrees*. Si entra un hogar piloto con iPhone, se añade `ios/` en la raíz sin reestructurar paquetes.
- **Slice 2 (`PH-9` *Offline-First*, `PH-5`, `PH-1`):** los nuevos adaptadores locales SQLite/sync se encapsulan dentro de `lib/src/<mod>/infrastructure/` y se conectan en `lib/app/di_overrides.dart` sin convertir el repositorio en multi-paquete.
- **Slices 3 y 4 (`PH-7`, `PH-8`, analítica y escala a 10–100 hogares):** las funciones *serverless* puntuales se alojan de forma natural en `supabase/functions/` dentro del mismo árbol, y un eventual desglose en paquetes separados solo se revisaría si aparecieran múltiples apps cliente independientes.

## 6. Criterios de verificación

1. **Árbol canónico en `T0.12`:** el repositorio inicial contiene `README.md`, `AGENTS.md`, `pubspec.yaml` único, `android/` (sin `ios/`, `web/` ni `desktop/`), `config/*.example.json`, `supabase/`, `lib/app/`, `lib/src/`, `test/` e `integration_test/`, sin directorios vacíos con `.gitkeep` y con secretos reales excluidos en `.gitignore`.
2. **Enrutamiento sin duplicación en `AGENTS.md`:** `AGENTS.md` ocupa `<= 80` líneas, enlaza a las fuentes de verdad sin copiar reglas de dominio y lista los comandos exactos de verificación y guardrails negativos del Slice 0.
3. **Fichas y aislamiento verificados en Fases 1–3:** cada tarea de código cuenta con su ficha `docs/slice-0/tasks/T<fase>.<n>.md` con los 5 campos obligatorios, y `git diff --name-only` en cada rama paralela (`feat/tX.2-*`, `feat/tX.3-*`, `feat/tX.4-*`) toca exclusivamente las rutas autorizadas en la tabla de la sección 3.3.
