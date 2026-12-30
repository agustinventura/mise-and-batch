# ADR-001: Arquitectura general y límites de capas

- **Estado:** Aprobado
- **Fecha:** 2026-12-23
- **Tarea relacionada:** `T0.1` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto estructural en Slices 1–4)

## 1. Contexto

**Mise and Batch** arranca con el **Slice 0 (*Walking Skeleton*)**, cuyo objetivo es validar en casa (*dogfooding*) durante dos ciclos semanales reales el bucle completo **Receta → Menú Semanal → Lista de la Compra Única (con ítems libres `PH-6`) → Compra Compartida**, según [slice-0-definition.md](../product/slice-0-definition.md).

Antes de fijar el stack concreto (`ADR-002`), la base de datos (`ADR-003`) o el protocolo de sincronización (`ADR-004`), necesitamos definir la **topología macro del sistema**, los **límites internos de capas** y las **reglas de dependencia entre módulos y agregados** bajo cinco condicionantes del proyecto:

1. **Dispositivos reales y preferencia tecnológica:** los dos teléfonos del hogar son **Android** y existe experiencia previa y preferencia por **Flutter** como cliente móvil (a formalizar en `ADR-002`), orientando la solución hacia una app instalada en dispositivo.
2. **Dominio con invariantes estrictos desde el día 1:** cardinalidad `1:N` real en hogar y miembros, 7 unidades canónicas con semántica especial de `"al gusto"`, apilado de platos con multiplicadores (`0,5x`, `1x`, `2x`), consolidación determinista con conversión métrica (`g ↔ kg`, `ml ↔ l` desde `1000`), convivencia sin error de magnitudes incompatibles, ajuste manual de cantidades pendientes (`CU-10`), bloqueo de recetas en uso (`CU-03.3`) y limpieza selectiva entre ciclos (`CU-09`).
3. **Camino obligatorio a *Offline-First* integral (`PH-9`, Slice 2):** en el Slice 2 toda la app (recetas, planificación del menú, consolidación/recálculo diferencial `PH-5` y tachado en supermercado) deberá operar **en local sin conexión**. Si las reglas de negocio vivieran en un servidor remoto, el Slice 2 obligaría a reescribir o duplicar el dominio en el cliente.
4. **Sostenibilidad operativa (riesgo de Viabilidad):** escalar a 10–100 hogares ([product-briefing.md](../product/product-briefing.md)) exige minimizar infraestructura propia, despliegues paralelos y horas de mantenimiento.
5. **Ejecución híbrida humano + agentes de IA ([project-management.md](../project-management.md)):** cada micro-hito cierra primero el dominio y sus pruebas BDD/TDD de forma secuencial y, tras congelar contratos, paraleliza en *git worktrees* independientes **Persistencia/Sync** y **Vistas de UI** sin colisiones de archivos (*file ownership*).

## 2. Opciones evaluadas

Evaluamos dos dimensiones acopladas: **topología macro** (dónde reside la lógica de negocio) y **arquitectura interna** (cómo se estructuran capas y módulos dentro del cliente).

### 2.1. Dimensión A: Topología macro de la aplicación

#### Opción A1: Cliente móvil con dominio local (*Thick Client*) + Backend gestionado de datos y sincronización

Toda la lógica de dominio y los casos de uso se ejecutan en el cliente móvil dentro de un núcleo puro desacoplado. El cliente habla mediante puertos (*ports*) con un servicio gestionado de persistencia y sincronización en tiempo real (`ADR-003`, `ADR-004`), sin servidor de aplicación propio en el Slice 0. En el Slice 3, las capacidades que requieren ejecución externa (`PH-7` *Magic Links* y `PH-8` avisos tras 15 min de inactividad) se resuelven con reglas de acceso y funciones *serverless* puntuales, sin duplicar el dominio culinario.

- **Pros:** transición natural y sin reescritura hacia `PH-9` (*Offline-First* en Slice 2); un solo artefacto que construir y desplegar para los 2 Android; latencia local inmediata y coste operativo mínimo para 1–100 hogares.
- **Contras:** exige disciplina en el cliente para no filtrar el SDK del BaaS fuera de infraestructura y requiere mantener actualizados ambos teléfonos cuando cambien reglas de negocio.

#### Opción A2: Cliente móvil ligero + Servidor/API de negocio propio (Cliente-Servidor clásico)

Un backend propio (REST/GraphQL/WebSockets) aloja las reglas de negocio y el motor de consolidación; la app móvil actúa principalmente como interfaz y caché de lectura.

- **Pros:** lógica centralizada en un único servidor y desacoplamiento total respecto al motor de base de datos.
- **Contras:** choca con `PH-9` (*Offline-First* en Slice 2), donde planificar o recalcular la lista sin red obligaría a migrar o duplicar el dominio al cliente; duplica despliegues, contratos de red y mantenimiento desde el Hito 0.1.

#### Opción A3: Aplicación web monolítica renderizada en servidor (*Server-Driven* / SSR)

Un servidor web renderiza vistas y estado en tiempo real consumidos desde el navegador móvil.

- **Pros:** despliegue inmediato sin instalar paquetes en los teléfonos.
- **Contras:** inviable para operación *Offline-First* integral (`PH-9`); peor ergonomía táctil para `PH-3` (*Bottom Drawer* con *drag-and-drop* en Slice 1) y desaprovecha la experiencia previa en Flutter sobre Android.

| Criterio | A1: *Thick Client* + Backend Sync (Elegida) | A2: Cliente ligero + API propia | A3: Monolito Web SSR |
| --- | :---: | :---: | :---: |
| Velocidad de arranque en 2 Android (Slice 0) | Alta | Media-Baja | Alta |
| Evolución a *Offline-First* `PH-9` (Slice 2) | Directa (sin migrar dominio) | Muy costosa (duplica dominio) | Inviable sin rediseño |
| Ergonomía táctil y futuro *drag-and-drop* `PH-3` | Alta | Alta | Baja-Media |
| Coste operativo y mantenimiento (1–100 hogares) | Muy bajo | Medio-Alto | Medio |

### 2.2. Dimensión B: Arquitectura interna y organización modular

#### Opción B1: Vistas acopladas directamente a datos (*UI-driven / BaaS directo*)

Las pantallas invocan directamente el SDK de datos/sync y calculan reglas en los propios widgets o controladores de vista.

- **Pros:** menos archivos iniciales en un prototipo desechable.
- **Contras:** impide tests BDD/TDD en memoria; bloquea el paralelismo entre Persistencia y UI al no existir contratos congelados; acopla reglas críticas (`"al gusto"`, conversión métrica, `1:N`) al proveedor de datos.

#### Opción B2: Capas horizontales globales puras (`domain/`, `data/`, `presentation/` monolíticos)

Tres grandes carpetas globales en la raíz donde conviven mezclados todos los conceptos del producto por tipo técnico.

- **Pros:** regla de dependencia simple y dominio aislado.
- **Contras:** baja cohesión por *vertical slice* y mayor riesgo de conflictos de integración (*merge conflicts*) cuando varios agentes editan en paralelo vistas o adaptadores distintos.

#### Opción B3: Arquitectura Hexagonal pragmática (*Ports & Adapters*) particionada por módulos funcionales

El código se divide verticalmente por módulos alineados con el lenguaje ubicuo (`shared`, `household`, `recipes`, `weekly_menu`, `shopping_list`) y cada módulo separa hasta cuatro anillos internos (`domain`, `application`, `infrastructure`, `presentation`), cableados en una única `Raíz de Composición`.

- **Pros:** dominio 100 % puro y testeable en milisegundos; fronteras de archivos disjuntas para trabajo paralelo humano + IA; sustituir o envolver el motor de sync en Slice 2 (`PH-9`) solo toca `infrastructure/` y el arranque.
- **Contras:** requiere una regla explícita anti-*boilerplate* para que la IA no introduzca DTOs o clases *UseCase* pasamanos sin valor.

| Criterio | B1: BaaS directo en UI | B2: Capas horizontales globales | B3: Hexagonal por módulos (Elegida) |
| --- | :---: | :---: | :---: |
| Tests BDD/TDD puros en memoria | No | Sí | Sí |
| Paralelismo IA sin colisión de archivos | No | Parcial | Alto (*file ownership* claro) |
| Aislamiento ante cambio de sync (`PH-9`) | Nulo | Alto | Alto |
| Cohesión por *vertical slice* | Baja | Media | Alta |

## 3. Decisión

Adoptamos **Opción A1 + Opción B3**: **Cliente Móvil con Dominio Local (*Thick Client*) conectado a servicios gestionados de persistencia y sincronización**, estructurado internamente con **Arquitectura Hexagonal pragmática (*Ports & Adapters*) particionada por módulos funcionales**.

### 3.1. Topología macro del sistema

```mermaid
flowchart LR
    subgraph PhoneA["Móvil Android A (Perfil Miembro A)"]
        UIA["Presentación"] --> CoreA["Dominio + Aplicación"]
        CoreA --> InfraA["Infraestructura + Perfil Local"]
    end

    subgraph PhoneB["Móvil Android B (Perfil Miembro B)"]
        UIB["Presentación"] --> CoreB["Dominio + Aplicación"]
        CoreB --> InfraB["Infraestructura + Perfil Local"]
    end

    subgraph Backend["Backend Gestionado (Sin servidor de negocio propio)"]
        SyncDB["Persistencia y Sync Tiempo Real (Slice 0)"]
        EdgeFn["Funciones Serverless puntuales: PH-7 y PH-8 (Slice 3)"]
    end

    InfraA <-->|"Puertos de Sync"| SyncDB
    InfraB <-->|"Puertos de Sync"| SyncDB
    SyncDB -.->|"Eventos futuros"| EdgeFn
```

1. **Autonomía de negocio en el cliente:** toda validación, invariante, escalado por multiplicador, conversión métrica, consolidación de lista y regla de ciclo de menú corre localmente en la app móvil.
2. **Cero servidor intermedio en Slice 0:** la persistencia compartida y el tachado concurrente casi inmediato entre ambos móviles Android se delegan a un backend gestionado de datos/sync detrás de puertos en `application/ports/` (`ADR-003`, `ADR-004`).
3. **Funciones externas acotadas en slices posteriores:** solo responsabilidades intrínsecamente externas al dispositivo (caducidad/validación de *Magic Links* `PH-7` y avisos diferidos `PH-8` en Slice 3) se ejecutarán en funciones *serverless* o reglas del backend, sin duplicar nunca la lógica culinaria.

### 3.2. Capas internas y dirección de dependencias

Todas las dependencias de código apuntan **hacia adentro (hacia `domain`)**. Solo la `Raíz de Composición` conoce las implementaciones concretas para ensamblarlas al arrancar.

```mermaid
flowchart TD
    ROOT["Raíz de Composición (app / bootstrap)"]

    subgraph Modulo["Estructura interna de cada Módulo Funcional"]
        UI["Presentación (Vistas, Widgets, Estado de UI)"]
        APP["Aplicación (Casos de Uso CU-01..CU-10 y Puertos application/ports/)"]
        DOM["Dominio Puro (Entidades, Value Objects, Motores, Errores)"]
        INFRA["Infraestructura (Repositorios, DTOs, Adaptadores Sync y Local)"]
    end

    UI -->|"ejecuta comandos y consume streams"| APP
    UI -->|"consume tipos"| DOM
    APP -->|"orquesta"| DOM
    INFRA -->|"implementa puertos de"| APP
    INFRA -->|"mapea a"| DOM

    ROOT -.->|"inyecta"| INFRA
    ROOT -.->|"ensambla"| APP
    ROOT -.->|"entrega a"| UI
```

| Capa | Responsabilidad principal | Qué puede importar | Qué tiene prohibido importar |
| --- | --- | --- | --- |
| **`domain`** | Entidades, *Value Objects* (`CanonicalUnit`, `Quantity`, `Multiplier`, IDs tipados), motores puros (`ConsolidationEngine`) y errores de negocio. | Lenguaje base y capas `domain` aguas arriba en el DAG. | Framework UI (`flutter`), SDKs de BD/BaaS/red, plugins nativos Android, puertos (`application/ports/`), `application`, `infrastructure`, `presentation`. |
| **`application`** | Casos de uso con lógica de orquestación trazables a `CU-01`..`CU-10` (p. ej. bloqueo `CU-03.3`, regeneración parcial `CU-06.5`, nuevo menú `CU-09.2`) y **Puertos** (interfaces en `application/ports/`). | `domain` propio y `domain` / `application/ports/` de módulos aguas arriba en el DAG. | Framework UI, SDKs externos, clases concretas de `infrastructure` o `presentation`. |
| **`infrastructure`** | Implementación concreta de los puertos (BD/sync remoto, persistencia local del perfil activo `CU-01`, *seed* `ADR-008`), DTOs físicos y *mappers*. | `application/ports/` y `domain` que implementa, `shared/infrastructure` y SDKs externos autorizados en `ADR-002`/`003`/`004`. | Casos de uso de `application/` (fuera de `ports/`), `presentation` y detalles internos de otros adaptadores no relacionados. |
| **`presentation`** | Las 4 vistas del Slice 0, widgets táctiles, navegación y estado reactivo de UI (`ADR-005`). | `application` (casos de uso y puertos/streams en `application/ports/`), `domain` (tipos, errores), `shared/presentation` y framework UI. | Cualquier archivo de `infrastructure` o SDK de persistencia/red. |
| **`app` (*Root*)** | Punto único de arranque, configuración de entorno e inyección de dependencias (*wiring*). | Todas las capas exclusivamente para instanciar y conectar contratos. | Contener reglas de negocio o lógica de vistas. |

**Regla de pragmatismo (anti-*boilerplate*):** no se crearán clases *UseCase* pasamanos de una sola línea para consultas reactivas simples sin lógica de negocio; `presentation` puede suscribirse directamente a los contratos de lectura/*streams* definidos en los puertos de `application/ports/`.

### 3.3. Partición modular, DAG y reglas simétricas entre módulos y agregados

Todo **Mise and Batch** forma **un único *Bounded Context*** cohesionado, particionado en cinco módulos internos que siguen un **Grafo Acíclico Dirigido (DAG)** alineado con el lenguaje ubicuo de [slice-0-definition.md](../product/slice-0-definition.md):

```mermaid
flowchart LR
    SH["1. shared"]
    HH["2. household"]
    REC["3. recipes"]
    WM["4. weekly_menu"]
    SL["5. shopping_list"]

    HH -->|"usa domain"| SH
    REC -->|"usa domain"| HH
    WM -->|"usa domain"| REC
    SL -->|"usa domain"| WM
```

*(Nota: la visibilidad hacia la capa `domain` aguas arriba es transitiva: p. ej. `shopping_list` puede usar `domain` de `weekly_menu`, `recipes`, `household` y `shared`).*

1. **`shared`:** primitivos transversales de dominio (`CanonicalUnit`, `Quantity`, formateo de hasta 2 decimales limpios sin redondeo al alza, errores base), puertos transversales en `shared/application/ports/` (`IdGeneratorPort`, `SyncStatusPort`, `DiagnosticLogger`) y utilidades/componentes visuales genéricos (en sus subcapas `infrastructure` y `presentation`). No depende de ningún módulo funcional.
2. **`household`:** `Household`, `Member` (cardinalidad `1:N`) y gestión del perfil activo en el dispositivo (`CU-01`).
3. **`recipes`:** catálogo de `Recipe` e ingredientes estructurados (`CU-02`, `CU-03`). Para comprobar si una receta está asignada al menú activo (`CU-03.3`) **sin crear dependencia circular con `weekly_menu`**, `recipes/application/ports` define el puerto estrecho `RecipeUsageQueryPort` y `weekly_menu` (o el ensamblaje en `app`) aporta su implementación.
4. **`weekly_menu`:** `ActiveWeeklyMenu` (7 días × 4 franjas = 28 huecos), `DishAssignment` apilable (`PH-10`), `Multiplier` (`0,5x`, `1x`, `2x`) y relación explícita `N:M` con `1..N` miembros (`CU-04`, `CU-05`).
5. **`shopping_list`:** `ShoppingList` única y continua, diferenciación interna `MenuShoppingItem` vs. `FreeShoppingItem` (`PH-6`), `ConsolidationEngine`, tachado concurrente, ajuste manual de cantidades (`CU-06`, `CU-07`, `CU-08`, `CU-10`) y coordinación de cierre de ciclo (`CU-09`).

Para evitar asimetrías o acoplamientos ocultos, todos los módulos se rigen por **dos reglas simétricas**:

1. **Regla 1 — Visibilidad uniforme entre módulos en el DAG:**
   Cualquier módulo (salvo `domain`, que solo importa `domain`) puede importar libremente **tipos de la capa `domain`** (entidades, *value objects*, IDs tipados, errores) y **puertos de `application/ports/`** de cualquier módulo situado aguas arriba en el DAG (`shared ← household ← recipes ← weekly_menu ← shopping_list`), y **nunca** sus casos de uso, `infrastructure` ni `presentation` (salvo `shared/presentation` desde `presentation` y `shared/infrastructure` desde `infrastructure`). Esta regla aplica por igual a todos los módulos y evita crear DTOs o *mappers* redundantes entre módulos hermanos del mismo dominio.
2. **Regla 2 — Referencia por ID tipado entre Agregados frente a uso de entidades completas en operaciones:**
   - **En el estado de los Agregados:** todo agregado referencia a otros agregados únicamente mediante su **identificador tipado de dominio** (`HouseholdId`, `MemberId`, `RecipeId`) —tanto `Recipe` respecto a `Household`, como `DishAssignment` respecto a `Recipe` y `Member`, o `ShoppingList` respecto a `Household`— evitando acoplar ciclos de vida o anidar estado mutable ajeno.
   - **En Servicios de Dominio, Casos de Uso y Vistas:** las operaciones que cruzan agregados (como `ConsolidationEngine`, validaciones de `application` o vistas que muestran el título de una receta y el nombre del miembro asignado) reciben y operan directamente con las **entidades y tipos de dominio completos** (`Household`, `Member`, `Recipe`, `ActiveWeeklyMenu`).

```mermaid
classDiagram
    class Household {
        +HouseholdId id
        +List~Member~ members
    }
    class Recipe {
        +RecipeId id
        +HouseholdId householdId
        +List~RecipeIngredient~ ingredients
    }
    class ActiveWeeklyMenu {
        +HouseholdId householdId
        +List~DishAssignment~ assignments
    }
    class DishAssignment {
        +MealSlot slot
        +RecipeId recipeId
        +Multiplier multiplier
        +Set~MemberId~ assignedMemberIds
    }
    class ShoppingList {
        +HouseholdId householdId
        +List~MenuShoppingItem~ menuItems
        +List~FreeShoppingItem~ freeItems
    }
    class ConsolidationEngine {
        <<DomainService>>
        +consolidate(ActiveWeeklyMenu menu, List~Recipe~ recipes) List~MenuShoppingItem~
    }

    ActiveWeeklyMenu *-- DishAssignment : contiene 0..N
    Recipe ..> Household : ID tipado (HouseholdId)
    DishAssignment ..> Recipe : ID tipado (RecipeId)
    DishAssignment ..> Household : IDs tipados 1..N (MemberId)
    ShoppingList ..> Household : ID tipado (HouseholdId)
    ConsolidationEngine --> ActiveWeeklyMenu : recibe entidad completa
    ConsolidationEngine --> Recipe : recibe entidades completas
```

### 3.4. Encaje con la ejecución paralela por micro-hito

Esta partición traduce directamente la estrategia de paralelismo de [project-management.md](../project-management.md) en fronteras físicas de archivos sin colisiones:

```mermaid
flowchart LR
    S1["1. Secuencial: domain/ + application/ + Tests BDD/TDD"]
    FREEZE["Contratos y Puertos Congelados"]
    LA["2a. Carril A: infrastructure/ (Persistencia y Sync)"]
    LB["2b. Carril B: presentation/ (Vista X)"]
    LC["2c. Carril C: presentation/ (Vista Y)"]
    S3["3. Secuencial: app/ (Wiring) + Validación E2E en 2 Android"]

    S1 --> FREEZE
    FREEZE --> LA
    FREEZE --> LB
    FREEZE --> LC
    LA --> S3
    LB --> S3
    LC --> S3
```

### 3.5. Límites de esta decisión (qué NO se decide en este ADR)

| ADR destino | Decisión delegada |
| --- | --- |
| **`ADR-002`** | Confirmación de Flutter/Dart, versiones de SDK, nivel mínimo de Android y dependencias base del cliente. |
| **`ADR-003`** | Proveedor/motor de base de datos y esquema físico de tablas o documentos (`1:N`, recetas, menú, lista). |
| **`ADR-004`** | Protocolo de sincronización en tiempo real, escrituras concurrentes por ítem y transición técnica a `PH-9`. |
| **`ADR-005`** | Librería de gestión de estado reactivo, navegación entre las 4 vistas e inyección de dependencias. |
| **`ADR-006`** | Protección mínima sin login durante el *dogfooding* y preparación de identidad para *Magic Links* (`PH-7`). |
| **`ADR-007`** | Frameworks de tests BDD/TDD, linters y verificación automatizada de las reglas de dependencia de este ADR. |
| **`ADR-008`** | Entorno local, *seed* idempotente de hogar + 2 perfiles y canal de distribución rápida a los 2 móviles Android. |
| **`ADR-009`** | Modelo tipado de errores/validaciones y diagnóstico técnico mínimo sin telemetría de producto. |
| **`ADR-010`** | Árbol exacto de directorios del repositorio y guardrails operativos para sesiones/agentes de IA. |

## 4. Consecuencias

- **Positivas:**
  - Las reglas críticas del Slice 0 (conversión métrica, `"al gusto"`, apilado `PH-10`, cardinalidad `1:N`, orígenes diferenciados en lista y limpieza entre ciclos) quedan blindadas en código puro y verificables en milisegundos antes de acoplar UI o red.
  - Habilita paralelismo real en *git worktrees* entre los carriles de `infrastructure/` y `presentation/` en los Hitos 0.1, 0.2 y 0.3 ([backlog.md](../slice-0/backlog.md)).
  - Las dos reglas simétricas de la sección 3.3 eliminan dudas recurrentes al generar código con IA (cuándo usar un ID frente a cuándo pasar una entidad completa, y qué puede importar cada módulo).
  - Ahorra construir, desplegar y mantener una API de negocio propia para empezar el *dogfooding*.
- **Negativas / riesgos asumidos:**
  - Requiere escribir *mappers* explícitos en `infrastructure/` entre el formato físico del almacenamiento y las entidades de `domain`.
  - Cambiar una regla de negocio exige actualizar la app instalada en ambos móviles Android para que operen con la misma lógica.
- **Mitigación:**
  - La regla anti-*boilerplate* (sección 3.2) y el uso directo de tipos `domain` entre módulos del DAG (Regla 1) limitan los *mappers* exclusivamente a la frontera externa de `infrastructure/`.
  - `ADR-008` establecerá un mecanismo ágil de distribución a los dos teléfonos de casa al cerrar cada micro-hito, y `ADR-003` preverá evolución compatible del esquema.

## 5. Impacto en Slices 1–4

| Slice | Nuevas capacidades clave | Capas impactadas principalmente | Impacto sobre el núcleo (`domain`) |
| --- | --- | --- | --- |
| **Slice 1** | Horizonte flexible (7/14 días), diccionario `PH-2`, *Bottom Drawer* + *drag-and-drop* `PH-3`, repetir `PH-4`, Revisión de Despensa. | `domain`/`application` (nuevas reglas) y `presentation` (`PH-3`). | Extensión aditiva sin romper agregados del Slice 0; `PH-3` queda confinado en `presentation`. |
| **Slice 2** | *Offline-First* integral `PH-9`, recálculo diferencial `PH-5`, propagación CRUD `PH-1`, diagnósticos accionables. | `infrastructure` (`PH-9`: BD local + sync diferido) y `domain`/`application` (`PH-1`, `PH-5`). | **Cero migración servidor→cliente**: el dominio ya corre en local; `PH-9` se resuelve cambiando/envolviendo adaptadores en `infrastructure`. |
| **Slice 3** | *Magic Links* `PH-7`, avisos 15 min `PH-8`, menú ejemplo, embudo de activación y reporte al *Friction Log*. | `infrastructure` + funciones *serverless* puntuales (`PH-7`, `PH-8`) + nuevo puerto de analítica. | El modelo `1:N` de `Household`/`Member` absorbe `PH-7` sin rehacer entidades; el dominio sigue libre de SDKs de telemetría. |
| **Slice 4** | *Drop-off analytics*, retención longitudinal y escala a 10–100 hogares. | `presentation`/`application` (eventos hacia puerto de analítica). | Intacto; la topología sin servidor de negocio propio mantiene el coste operativo bajo control. |

## 6. Criterios de verificación

El cumplimiento de este ADR se verificará en `docs/slice-0/tech-spec.md` (`T0.11`), en el *scaffolding* (`T0.12`) y en cada micro-hito (`Fases 1–3`):

1. **Pureza del núcleo:** ningún archivo en `**/domain/**` ni `**/application/**` importa paquetes del framework de UI, SDKs de persistencia/sincronización, clientes HTTP ni plugins nativos de Android (comprobado automáticamente según `ADR-007`).
2. **Desacoplamiento `presentation` ↔ `infrastructure`:** ningún archivo en `**/presentation/**` importa clases de `**/infrastructure/**`; el cableado vive exclusivamente en la `Raíz de Composición` (`app`).
3. **Cumplimiento del DAG y de la Regla 1 (visibilidad simétrica):** las importaciones entre módulos respetan el orden `shared ← household ← recipes ← weekly_menu ← shopping_list`, apuntan únicamente a `domain` o `application/ports/` de módulos aguas arriba (salvo `shared/presentation` desde `presentation` y `shared/infrastructure` desde `infrastructure`), los puertos residen exclusivamente en `application/ports/` (nunca en `domain/`), `infrastructure` no importa casos de uso de `application/` y no existen ciclos (incluyendo la inversión vía `RecipeUsageQueryPort` para `CU-03.3` y `WeeklyMenuCyclePort` para `CU-06`/`CU-09`).
4. **Cumplimiento de la Regla 2 (referencias entre agregados):** las entidades/agregados (`Household`, `Recipe`, `ActiveWeeklyMenu`/`DishAssignment`, `ShoppingList`) referencian otros agregados en su estado interno únicamente mediante IDs tipados (`HouseholdId`, `MemberId`, `RecipeId`), mientras que servicios de dominio y casos de uso operan con tipos `domain` sin DTOs inter-módulo.
5. **Suite BDD/TDD en memoria:** todos los escenarios de negocio de `CU-01` a `CU-10` corren en memoria contra `domain` y `application` usando dobles de los puertos, sin red, sin base de datos externa y sin emulador Android.
6. **Fronteras disjuntas para carriles paralelos:** en `docs/slice-0/tech-spec.md` y en `docs/slice-0/tasks/`, las tareas paralelas de Persistencia (`T1.2`, `T2.2`, `T3.2`) y de UI (`T1.3`–`T1.4`, `T2.3`–`T2.4`, `T3.3`–`T3.4`) modifican rutas disjuntas (`infrastructure/` frente a `presentation/`).
