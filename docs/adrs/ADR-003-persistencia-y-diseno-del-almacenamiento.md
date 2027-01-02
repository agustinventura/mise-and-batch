# ADR-003: Persistencia y diseño del almacenamiento

- **Estado:** Aprobado
- **Fecha:** 2026-12-24
- **Tarea relacionada:** `T0.3` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto estructural en Slices 1–4)

## 1. Contexto

Con [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) y [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) aprobados, **Mise and Batch** se construye como un **Cliente Móvil con Dominio Local (*Thick Client*) en Flutter y Dart 3** (target Android `.apk` en el Slice 0, iOS listo para Slices 1–4) organizado con **Arquitectura Hexagonal pragmática** en cinco módulos (`shared`, `household`, `recipes`, `weekly_menu`, `shopping_list`) conectados mediante puertos a un backend gestionado de persistencia y sincronización.

Este ADR debe elegir el **proveedor y motor de base de datos** y fijar el **diseño físico estricto del almacenamiento del Slice 0** bajo seis requisitos de [slice-0-definition.md](../product/slice-0-definition.md) y [vertical-slices-plan.md](../product/vertical-slices-plan.md):

1. **Cardinalidad `1:N` real desde el día 1 sin columnas especulativas:** un `Household` agrupa a dos o más `Member` con identidad de dominio propia (`MemberId`), inicializado con 2 perfiles fijos sin login en el Slice 0 y desacoplado de proveedores de autenticación para poder ampliar en el futuro mediante `ALTER TABLE` sin romper claves foráneas ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)).
2. **Invariantes estrictos en recetas e ingredientes:** catálogo de recetas con 7 unidades canónicas cerradas, regla estricta de `"al gusto"` sin cantidad numérica (`NULL`) frente al resto con cantidad decimal exacta `> 0` (sin errores binarios IEEE 754, [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md)) y protección frente a edición o borrado mientras una receta esté asignada al menú activo (`CU-03.3`), incluso ante acciones concurrentes desde dos móviles.
3. **Tablero semanal único con apilado (`PH-10`):** un único menú semanal activo por hogar en el Slice 0 (semana fija de lunes a domingo, 28 huecos = 7 días × 4 franjas), permitiendo apilar múltiples platos por hueco (incluso repitiendo la misma receta), con multiplicador (`0,5x`, `1x`, `2x`) y relación explícita `N:M` con uno o más miembros del hogar (todos los miembros cuando el plato es compartido).
4. **Lista de la compra única y continua con orígenes diferenciados (`PH-6`):** una única lista continua por hogar donde conviven ítems consolidados del menú (`menu`) e ítems libres manuales (`free`) con estado `is_purchased`, ajuste manual de cantidad en pendientes del menú (`CU-10`) y dos operaciones compuestas críticas de ciclo: **regeneración parcial** (`CU-06.5`) y **"Nuevo menú" con limpieza selectiva de comprados** (`CU-09.2`).
5. **Disciplina YAGNI hoy + evolución no destructiva mañana:** el esquema del Slice 0 **solo** debe incluir las tablas, columnas e índices necesarios para ejecutar `CU-01`..`CU-10`, pero sobre un motor que permita evolucionar mediante migraciones aditivas estándar (`ALTER TABLE` / `CREATE TABLE`) cuando lleguen los Slices 1–4.
6. **Sostenibilidad operativa y verificabilidad local:** coste de mantenimiento mínimo para 1–100 hogares ([product-briefing.md](../product/product-briefing.md)) y entorno local reproducible en Linux para pruebas de integración automatizadas ([ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md), `ADR-008`).

## 2. Opciones evaluadas

Evaluamos dos decisiones acopladas: el **motor/proveedor de persistencia gestionada** y la **representación física de los ingredientes dentro del catálogo de recetas**.

### 2.1. Dimensión A: Proveedor y motor de base de datos

Todas las alternativas cumplen el filtro vinculante de [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) de contar con SDK para Dart/Flutter y soporte de tiempo real.

#### Opción A1: Supabase (PostgreSQL gestionado) con SDK oficial `supabase_flutter`

Base de datos relacional **PostgreSQL** gestionada en la nube (PostgREST + Realtime + Auth + Edge Functions), consumida desde `infrastructure/` mediante el SDK oficial `supabase_flutter` y ejecutada en local mediante **Supabase CLI sobre Docker** para desarrollo y tests de integración.

- **Pros:**
  - **Blindaje declarativo de invariantes en el propio motor:** claves foráneas reales con `ON DELETE RESTRICT` (impide físicamente borrar una receta asignada al menú activo `CU-03.3` aunque dos teléfonos actúen a la vez) y restricciones `CHECK` para las 7 unidades canónicas, la regla de `"al gusto"` frente a cantidades `> 0` y la separación `menu` vs. `free` (`PH-6`).
  - **Aritmética decimal exacta nativa (`NUMERIC`):** almacena cantidades y multiplicadores en base 10 exacta, alineado con el tipo decimal puro del dominio en Dart 3 ([ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md)).
  - **Transacciones ACID y funciones RPC en PostgreSQL:** permite persistir de forma atómica lotes compuestos ya calculados por el dominio —guardar receta con ingredientes (`CU-02`/`CU-03.1`), regenerar solo pendientes del menú (`CU-06.5`) y vaciar menú + limpiar comprados (`CU-09.2`)— evitando estados intermedios inconsistentes entre móviles.
  - **Evolución incremental limpia (`ALTER TABLE`) y `RLS` desde el día 1:** permite arrancar en el Slice 0 con un esquema mínimo sin campos especulativos —protegido ya con *Row Level Security* (`RLS`) por `household_id` ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md))— y añadir columnas o tablas en Slices 1–4 mediante migraciones SQL estándar, además de facilitar el futuro espejo SQLite/Drift en el Slice 2 ([ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)).
- **Contras:**
  - `supabase_flutter` no trae caché *offline* persistente transparente fuera de caja: en el Slice 0 requiere degradación honesta ante falta de red y en el Slice 2 (`PH-9`) incorporar explícitamente SQLite local (`Drift`) en `infrastructure/` ([ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)).
  - Los proyectos en plan gratuito de Supabase Cloud se pausan tras 7 días sin actividad (mitigable en *dogfooding* por el uso semanal continuo o paso a plan acotado en Slices 3–4).

#### Opción A2: Firebase Cloud Firestore con SDK oficial `cloud_firestore`

Base de datos documental NoSQL gestionada por Google Cloud con sincronización en tiempo real y caché local integrada en el SDK móvil `cloud_firestore`.

- **Pros:**
  - **Caché local integrada de serie en el SDK móvil:** sirve lecturas cacheadas y encola escrituras simples ante microcortes de cobertura sin configurar almacenamiento local adicional.
  - Operación 100 % gestionada sin pausa por inactividad en su nivel gratuito.
- **Contras:**
  - **Sin integridad referencial ni restricciones `CHECK` relacionales:** no existe `ON DELETE RESTRICT` nativo para proteger `CU-03.3` ante concurrencia, obligando a coordinar bloqueos desde cliente; las *Security Rules* son más verbosas y frágiles de probar que `CHECK` + `RLS` en SQL.
  - **Sin tipo decimal exacto (`NUMERIC`):** los números con decimales en Firestore son `double` IEEE 754, obligando a codificar cantidades como cadenas o enteros escalados para cumplir [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md).
  - **Fricción en lotes condicionados y evolución relacional:** operaciones del tipo `DELETE ... WHERE origin = 'menu' AND is_purchased = false` (`CU-06.5`) requieren leer documentos antes de construir un `WriteBatch` en cliente, y la caché opaca del SDK no permite consultas SQL locales ni políticas de reconciliación a medida en el Slice 2 (`PH-9`/`PH-5`), además de dificultar consultas agregadas en Slices 1 y 4.

#### Opción A3: BaaS autohospedado en VPS propio (PocketBase o Appwrite)

Despliegue y administración propia de un backend *open source* con base de datos y suscripciones en tiempo real sobre un servidor virtual privado (VPS).

- **Pros:**
  - Control completo de la instancia sin pausas de planes gratuitos y coste mensual predecible en un VPS pequeño.
- **Contras:**
  - **Coste operativo desproporcionado para 1–100 hogares:** exige administrar desde el Hito 0.1 un servidor expuesto a Internet (TLS, parches, backups verificados y monitorización), restando foco a la validación del producto ([ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md)).
  - **Limitaciones del motor:** PocketBase opera sobre SQLite único en servidor sin `NUMERIC` estricto, sin funciones RPC equivalentes a PL/pgSQL ni `RLS` nativa de PostgreSQL; Appwrite exige operar una pila multi-contenedor pesada excesiva para el proyecto.

#### Matriz comparativa y síntesis

| Criterio | A1: Supabase / PostgreSQL (Elegida) | A2: Firebase Cloud Firestore | A3: PocketBase / Appwrite en VPS |
| --- | :---: | :---: | :---: |
| Integridad referencial (`CU-03.3`) e invariantes (`CHECK`) | **Nativa en motor (`RESTRICT`, `CHECK`)** | Manual en cliente / *Security Rules* | Limitada (SQLite flexible / capa API) |
| Precisión decimal exacta (`ADR-002`) | **Nativa (`NUMERIC`)** | No nativa (`double` IEEE 754) | Parcial (requiere convención propia) |
| Operaciones atómicas de ciclo (`CU-06.5`, `CU-09.2`) | **Transacción ACID / RPC SQL** | Lectura previa + `WriteBatch` cliente | Endpoints o hooks personalizados |
| Caché local fuera de caja en Slice 0 | No (requiere degradación honesta) | **Sí (integrada en SDK)** | No |
| Facilidad de evolución incremental (`ALTER TABLE`) | **Excelente (DDL SQL versionado)** | Migraciones implícitas en código cliente | Media |
| Puente a *Offline-First* relacional `PH-9` (Slice 2) | **Muy alto (Postgres ↔ SQLite/Drift)** | Bajo-Medio (caché opaca, sin SQL local) | Medio-Bajo (conector propio) |
| Carga operativa y entorno local reproducible | **Muy baja + CLI Docker oficial** | Muy baja + Emulador local | **Media-Alta (gestión VPS, backups, TLS)** |

**Justificación de la elección:** la ventaja principal de **Firestore (`A2`)** (caché local en SDK) no compensa renunciar en **PostgreSQL / Supabase (`A1`)** a integridad referencial física (`ON DELETE RESTRICT` para `CU-03.3`), invariantes `CHECK` en unidades y orígenes, cantidades `NUMERIC` exactas, transacciones ACID en regeneración/cierre de ciclo, `RLS` por `household_id` y evolución limpia mediante `ALTER TABLE` sin ensuciar el esquema inicial con campos futuros. **`A3`** se descarta por coste de administración de infraestructura.

### 2.2. Dimensión B: Representación de los ingredientes de receta (`recipe_ingredients` vs. `JSONB`)

- **Opción B1 — Tabla relacional normalizada `recipe_ingredients` (`1:N` con `recipes`) (Elegida):** cada ingrediente es una fila tipada con `NUMERIC(12, 4)` y restricciones `CHECK` propias verificadas directamente por PostgreSQL en el Slice 0 (`CU-02.3`, `CU-02.4`). El guardado conjunto de receta e ingredientes se resuelve con una función RPC transaccional simple.
- **Opción B2 — Columna `ingredients JSONB` incrustada en `recipes`:** reduce el guardado a un solo `INSERT`/`UPDATE`, pero pierde validación declarativa simple de tipos `NUMERIC` y `CHECK` por fila en el motor.

## 3. Decisión

Adoptamos **Opción A1 + Opción B1**: utilizar **Supabase (PostgreSQL 15+ gestionado)** como plataforma de persistencia, accedida exclusivamente desde `infrastructure/` mediante `supabase_flutter`, respaldada en local/CI por **Supabase CLI** y un **esquema relacional mínimo de 7 tablas estrictamente acotado al Slice 0** (incluyendo la relación explícita `N:M` `dish_assignment_members` para soportar hogares de cualquier tamaño sin refactor posterior).

### 3.1. Principios transversales del esquema físico

1. **Principio YAGNI estricto (cero tablas, columnas o índices especulativos):** en el Slice 0 solo se crean las estructuras de datos consumidas directamente por `CU-01` a `CU-10`. No se añaden columnas anulables "por si acaso" para slices posteriores (ni `auth_user_id`, ni `is_active`, ni `start_date`/`end_date`, ni tablas cabeceras vacías `1:1`); PostgreSQL permite introducirlas de forma limpia mediante `ALTER TABLE` o `CREATE TABLE` cuando se aborde su slice.
2. **Frontera estricta entre lógica de dominio y base de datos ([ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md)):** PostgreSQL **no** calcula la consolidación de ingredientes, el escalado por multiplicadores ni la conversión métrica `g ↔ kg` / `ml ↔ l` (eso vive al 100 % en `ConsolidationEngine` en Dart 3 puro). PostgreSQL actúa únicamente como **guardián de integridad estructural (`PK`, `FK`, `CHECK`, `UNIQUE`) y de atomicidad transaccional (ACID)**.
3. **Claves primarias `UUID`:** todas las entidades usan `UUID` (`DEFAULT gen_random_uuid()`, aceptando el `UUID` de la entidad creada en el dominio Dart).
4. **`household_id` explícito en las 7 tablas y `REPLICA IDENTITY FULL` para Realtime + RLS del Slice 0:** las tablas hijas (`recipe_ingredients`, `dish_assignment_members`) incluyen también `household_id` con claves foráneas compuestas hacia sus tablas padre. Esto cumple dos necesidades **inmediatas del Slice 0**: permite filtrar suscripciones de **Supabase Realtime** por `household_id=eq.<id>` (ya que Realtime no soporta `JOIN` en filtros, [ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)) y simplifica las políticas **`RLS`** activas desde el Hito 0.1 ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)) impidiendo referencias cruzadas entre hogares. Además, en todas las tablas con borrado expuestas a Realtime (`recipes`, `recipe_ingredients`, `dish_assignments`, `dish_assignment_members`, `shopping_list_items`) se activa **`ALTER TABLE ... REPLICA IDENTITY FULL`** para que los eventos `DELETE` del WAL incluyan `old.household_id` y no sean descartados silenciosamente por RLS ni por el filtro de Realtime ([ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)).
5. **Marcas temporales básicas (`created_at`, `updated_at`):** todas las tablas incluyen `TIMESTAMPTZ` en UTC (`created_at` ofrece orden determinista de inserción al listar recetas, platos apilados en un hueco o ítems de compra, y un *trigger* ligero `set_updated_at()` mantiene `updated_at`).

### 3.2. Modelo entidad-relación estricto del Slice 0 (7 tablas)

Tanto el `Menú Semanal Activo` como la `Lista de la Compra Única` son agregados únicos (`1:1`) del hogar en el Slice 0 ([slice-0-definition.md](../product/slice-0-definition.md) sección 2.2), sin metadatos propios de cabecera en este corte. Por coherencia con YAGNI, ambos se persisten directamente mediante sus líneas asociadas a `household_id` (`dish_assignments` y `shopping_list_items`), modelando explícitamente la relación **`N:M` entre platos asignados y miembros** (`dish_assignment_members`) para que todo plato compartido o por subconjunto de miembros quede soportado desde el día 1:

```mermaid
erDiagram
    households ||--|{ members : "agrupa 1 a N"
    households ||--o{ recipes : "posee catalogo"
    households ||--o{ dish_assignments : "planifica en 28 huecos"
    households ||--o{ shopping_list_items : "mantiene lista unica"
    recipes ||--|{ recipe_ingredients : "compone 1 a N"
    recipes ||--o{ dish_assignments : "referenciada con RESTRICT"
    dish_assignments ||--|{ dish_assignment_members : "asigna a 1..N miembros"
    members ||--o{ dish_assignment_members : "participa en N:M"

    households {
        uuid id PK "HouseholdId"
        text name "NOT NULL, no vacio"
        timestamptz created_at "UTC"
        timestamptz updated_at "UTC trigger"
    }

    members {
        uuid id PK "MemberId propio de dominio"
        uuid household_id FK "NOT NULL -> households ON DELETE CASCADE"
        text display_name "NOT NULL, no vacio"
        timestamptz created_at "UTC"
        timestamptz updated_at "UTC trigger"
    }

    recipes {
        uuid id PK "RecipeId"
        uuid household_id FK "NOT NULL -> households ON DELETE CASCADE"
        text title "NOT NULL, no vacio"
        text instructions "NOT NULL DEFAULT cadena vacia"
        timestamptz created_at "UTC"
        timestamptz updated_at "UTC trigger"
    }

    recipe_ingredients {
        uuid id PK "UUID"
        uuid recipe_id FK "NOT NULL -> recipes ON DELETE CASCADE"
        uuid household_id FK "FK compuesta con recipe_id"
        smallint sort_order "NOT NULL >= 0"
        text name "NOT NULL, no vacio"
        text canonical_unit "CHECK 7 unidades canonicas"
        numeric quantity "NUMERIC 12,4 NULL solo si al_gusto, resto > 0"
        timestamptz created_at "UTC"
        timestamptz updated_at "UTC trigger"
    }

    dish_assignments {
        uuid id PK "AssignmentId, permite apilado PH-10"
        uuid household_id FK "NOT NULL -> households ON DELETE CASCADE"
        smallint day_of_week "CHECK 1 Lunes a 7 Domingo"
        text meal_slot "CHECK desayuno, almuerzo, merienda, cena"
        uuid recipe_id FK "NOT NULL -> recipes ON DELETE RESTRICT"
        numeric multiplier "NUMERIC 2,1 CHECK 0.5, 1.0, 2.0"
        timestamptz created_at "UTC"
        timestamptz updated_at "UTC trigger"
    }

    dish_assignment_members {
        uuid dish_assignment_id PK "FK compuesta -> dish_assignments ON DELETE CASCADE"
        uuid member_id PK "FK compuesta -> members ON DELETE CASCADE"
        uuid household_id FK "Garantiza mismo hogar, RLS y Realtime"
        timestamptz created_at "UTC"
    }

    shopping_list_items {
        uuid id PK "ShoppingItemId"
        uuid household_id FK "NOT NULL -> households ON DELETE CASCADE"
        text origin "CHECK menu o free (PH-6)"
        text display_name "NOT NULL, no vacio"
        numeric quantity "NUMERIC 12,4 NULL en free y al_gusto, > 0 resto"
        text canonical_unit "NULL en free, 7 unidades en menu"
        boolean is_purchased "NOT NULL DEFAULT false"
        timestamptz created_at "UTC"
        timestamptz updated_at "UTC trigger"
    }
```

### 3.3. Especificación detallada de tablas e invariantes declarativos

#### 1. Hogar y miembros (`households`, `members`)

- **`households`:** representa el espacio compartido del hogar. En el Slice 0 se inicializa mediante *seed* idempotente (`ADR-008`), filtrando siempre toda consulta por `household_id`.
- **`members`:** modela la relación `1:N` real (sin límite artificial a 2 filas y sin columnas de autenticación o baja que no existen en el Slice 0).
  - `id UUID PRIMARY KEY`: identificador propio de dominio (`MemberId`), usado por el selector local de perfil (`CU-01`) y por `dish_assignment_members.member_id`.
  - `display_name TEXT NOT NULL CHECK (char_length(btrim(display_name)) > 0)`.
  - Declara `UNIQUE (id, household_id)` para garantizar por clave foránea compuesta que un plato solo pueda asociarse a miembros del mismo hogar.

#### 2. Catálogo de recetas e ingredientes estructurados (`recipes`, `recipe_ingredients`)

- **`recipes`:** almacena `title` (`CHECK (char_length(btrim(title)) > 0)`), `instructions` (`TEXT NOT NULL DEFAULT ''`, opcional para el usuario según [slice-0-definition.md](../product/slice-0-definition.md) sección 2.2) y declara `UNIQUE (id, household_id)`. Índice por `(household_id, title)` para listado del catálogo.
- **`recipe_ingredients`:** composición `1:N` ordenada por `sort_order` (`UNIQUE (recipe_id, sort_order)`) con `FOREIGN KEY (recipe_id, household_id) REFERENCES recipes(id, household_id) ON DELETE CASCADE`.
  - **Conjunto cerrado de 7 unidades canónicas:**
    `CHECK (canonical_unit IN ('unidades', 'gramos', 'kilos', 'mililitros', 'litros', 'cucharadas', 'al_gusto'))`.
  - **Blindaje físico de `"al gusto"` frente a unidades numéricas (`CU-02.3`, `CU-02.4`):**
    `CHECK ((canonical_unit = 'al_gusto' AND quantity IS NULL) OR (canonical_unit <> 'al_gusto' AND quantity IS NOT NULL AND quantity > 0))` sobre `quantity NUMERIC(12, 4)`. Usar 4 decimales evita que PostgreSQL redondee silenciosamente al alza valores intermedios o escalados por `0,5x` (p. ej. `0,25 × 0,5 = 0,125`), dejando en `Quantity` / `ConsolidationEngine` en Dart 3 el control exacto del formateo a `≤ 2` decimales limpios sin redondear al alza ([slice-0-definition.md](../product/slice-0-definition.md) sección 3.1).

#### 3. Asignaciones apilables y relación N:M con miembros (`dish_assignments`, `dish_assignment_members`)

- El repositorio de `weekly_menu/infrastructure` reconstruye `ActiveWeeklyMenu` a partir de `dish_assignments` junto con sus filas asociadas de `dish_assignment_members` (`day_of_week BETWEEN 1 AND 7`, `meal_slot IN ('desayuno', 'almuerzo', 'merienda', 'cena')`).
- **Soporte nativo de apilado (`PH-10`, `CU-04.2`):** **no** existe restricción `UNIQUE` por hueco; cada asignación posee su propio `id UUID` (con `UNIQUE (id, household_id)`), permitiendo apilar varios platos distintos o repetir la misma receta en el mismo hueco con distinto multiplicador o combinación de miembros.
- **Multiplicador exacto:** `multiplier NUMERIC(2, 1) NOT NULL DEFAULT 1.0 CHECK (multiplier IN (0.5, 1.0, 2.0))`.
- **Protección física de recetas en uso (`CU-03.3`):** `FOREIGN KEY (recipe_id, household_id) REFERENCES recipes(id, household_id) ON DELETE RESTRICT`, apoyada en el índice `idx_dish_assignments_recipe_id ON dish_assignments(recipe_id)`. Si una receta figura en cualquier hueco del menú activo, PostgreSQL impide borrarla devolviendo `SQLSTATE 23503`, que el adaptador de `infrastructure` traduce a `RecipeInUseInActiveMenu` ([ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)).
- **Relación explícita `N:M` con miembros (`dish_assignment_members`):** clave primaria compuesta `(dish_assignment_id, member_id)` con `FOREIGN KEY (dish_assignment_id, household_id) REFERENCES dish_assignments(id, household_id) ON DELETE CASCADE` y `FOREIGN KEY (member_id, household_id) REFERENCES members(id, household_id) ON DELETE CASCADE`. Un plato compartido por todo el hogar se vincula explícitamente con todos los miembros del hogar (mínimo `1` miembro garantizado por dominio y por la RPC de alta), habilitando desde el día 1 subconjuntos arbitrarios en hogares de 3 o más adultos y limpiando automáticamente las filas puente al desasignar un plato (`CU-05.1`) o abrir un nuevo menú (`CU-09.2`).

#### 4. Lista de la compra única y continua (`shopping_list_items`)

- **Diferenciación estructural explícita `menu` vs. `free` (`PH-6`, `CU-07.2`):** columna `origin TEXT NOT NULL CHECK (origin IN ('menu', 'free'))`. Los ítems `'free'` jamás se mezclan en operaciones destinadas a `'menu'`.
- **Invariante cruzado de origen, unidad y cantidad (`CHECK` compuesto):**
  - Cuando `origin = 'free'`: `canonical_unit IS NULL AND quantity IS NULL` (`CU-07.1`).
  - Cuando `origin = 'menu'`: `canonical_unit IN ('unidades', 'gramos', 'kilos', 'mililitros', 'litros', 'cucharadas', 'al_gusto')` y `((canonical_unit = 'al_gusto' AND quantity IS NULL) OR (canonical_unit <> 'al_gusto' AND quantity IS NOT NULL AND quantity > 0))` (aplicable también al ajuste manual `CU-10`).
- **Estado y consulta:** `is_purchased BOOLEAN NOT NULL DEFAULT false`, indexada por `(household_id, is_purchased, origin)`.

### 3.4. Fronteras transaccionales (Funciones RPC en PostgreSQL)

Mientras que las acciones puntuales (`CU-05`, `CU-07`, `CU-08`, `CU-10`) operan sobre una única fila por su `UUID`, el esquema define **cuatro funciones RPC transaccionales (`SECURITY INVOKER`)** para las operaciones multi-fila del Slice 0 (coordinadas con [ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)):

| Función RPC | Caso de uso | Qué garantiza atómicamente en una sola transacción SQL |
| --- | --- | --- |
| `save_recipe_with_ingredients` | `CU-02`, `CU-03.1`, `CU-03.3` | Valida que la receta incluya `>= 1` ingrediente; si es edición, adquiere **`SELECT 1 FROM recipes WHERE id = p_id AND household_id = p_household_id FOR UPDATE`** (que serializa frente al bloqueo `FOR KEY SHARE` de la FK al insertar en `dish_assignments`, eliminando la condición de carrera *write skew*) antes de verificar que no exista en `dish_assignments` (`CU-03.3`); inserta/actualiza `recipes` y reemplaza sus filas en `recipe_ingredients`. |
| `add_dish_assignment_with_members` | `CU-04` | Valida que el arreglo `p_member_ids` contenga `>= 1` miembro del hogar; inserta la fila en `dish_assignments` y sus `1..N` filas en `dish_assignment_members` en una sola transacción ACID, impidiendo asignaciones huérfanas sin miembros. |
| `replace_pending_menu_items` | `CU-06`, `CU-06.5`, `CU-10.4` | Recibe la lista ya consolidada en Dart por `ConsolidationEngine`; borra `WHERE household_id = p_household_id AND origin = 'menu' AND is_purchased = false` e inserta los nuevos pendientes `'menu'`, respetando `is_purchased = true` y todos los `origin = 'free'`. |
| `reset_active_menu_and_clear_purchased` | `CU-09.2` | Ejecuta `DELETE FROM dish_assignments WHERE household_id = p_household_id` (limpiando `dish_assignment_members` por `ON DELETE CASCADE`) y `DELETE FROM shopping_list_items WHERE household_id = p_household_id AND is_purchased = true`, conservando todos los pendientes (`is_purchased = false`). |

### 3.5. Estrategia de migraciones SQL versionadas y límites de esta decisión

- **Fuente única de verdad del esquema:** todo el DDL del Slice 0 (las 7 tablas, `CHECK`, índices, *triggers* `updated_at`, las 4 funciones RPC y las políticas `RLS`) vive en archivos SQL secuenciales bajo `supabase/migrations/`. Prohibido aplicar cambios manuales no versionados en consola web.
- **Evolución futura vía `ALTER TABLE` / `CREATE TABLE` *just-in-time*:** ninguna estructura de Slices 1–4 se crea por adelantado en `supabase/migrations/` durante el Slice 0; se añadirán mediante nuevas migraciones aditivas únicamente al iniciar el slice correspondiente.
- **Qué NO se decide en este ADR:**
  - Suscripciones Realtime, concurrencia desde cliente, manejo de cortes de red y transición técnica a *offline-first* (`PH-9`): [ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md).
  - Persistencia local en el teléfono del `MemberId` seleccionado (`CU-01`): [ADR-005](ADR-005-arquitectura-de-presentacion-navegacion-y-gestion-de-estado.md).
  - Sesión técnica silenciosa de *dogfooding*, `--dart-define-from-file` y políticas `RLS`: [ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md).
  - Datos iniciales (*seed*) del hogar y los 2 perfiles fijos: `ADR-008`.

## 4. Consecuencias

- **Positivas:**
  - **Esquema 100 % limpio y sin peso muerto:** cada una de las 7 tablas y cada columna cumple una función activa en `CU-01`..`CU-10`, modelando desde el día 1 la relación `N:M` plato ↔ miembros sin arrastrar columnas especulativas de futuros slices.
  - Los **5 blindajes del día 1** ([slice-0-definition.md](../product/slice-0-definition.md) sección 7.2) quedan garantizados tanto en Dart como físicamente en PostgreSQL (`1:N`, `"al gusto"`, `menu` vs. `free`, `NUMERIC` exacto y `ON DELETE RESTRICT` sobre recetas en uso).
  - Supabase CLI permite ejecutar tests de integración reales contra PostgreSQL local en contenedores ([ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md)) sin tocar el entorno compartido de casa.
- **Negativas / riesgos asumidos:**
  - No disponer de caché *offline* implícita en `supabase_flutter` exige degradación honesta ante falta de red en el Slice 0 e incorporar `Drift` en `infrastructure/` en el Slice 2 ([ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)).
  - En los Slices 1 y 3 habrá que escribir migraciones SQL (`CREATE TABLE` / `ALTER TABLE`) para introducir rangos de fechas de menú y vinculación de usuarios autenticados.
- **Mitigación:**
  - Dichas migraciones futuras sobre PostgreSQL son operaciones DDL aditivas triviales (pocas líneas de SQL) y se diseñarán con evidencia real tras el *dogfooding*, evitando haber arrastrado suposiciones equivocadas desde el Slice 0.

## 5. Impacto en Slices 1–4

Todas las ampliaciones siguientes están **excluidas del DDL del Slice 0** y se incorporarán mediante migraciones SQL aditivas al abrir cada slice:

| Slice | Nuevas capacidades de datos | Migración SQL aditiva a ejecutar en ese Slice (`ALTER TABLE` / `CREATE TABLE`) |
| --- | --- | --- |
| **Slice 1** | Horizontes de 7/14 días o fechas personalizadas, campos avanzados de receta y diccionario `PH-2`. | `CREATE TABLE weekly_menus` (con rango de fechas) + `ALTER TABLE dish_assignments ADD COLUMN weekly_menu_id` / fecha; `ALTER TABLE recipes` para campos opcionales (`notes`, `tags`); creación del índice/vista de autocompletado de ingredientes por hogar (`PH-2`). |
| **Slice 2** | *Offline-First* integral (`PH-9`), propagación CRUD (`PH-1`) y recálculo diferencial (`PH-5`). | Réplica local SQLite (`Drift`) en `infrastructure/` de las tablas vigentes ([ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)); nueva RPC para propagar edición/borrado confirmado (`PH-1`) y soporte de estado de despensa para `PH-5`. |
| **Slice 3** | *Magic Links* multi-hogar (`PH-7`), menú ejemplo, avisos 15 min (`PH-8`) y telemetría de activación. | `ALTER TABLE members ADD COLUMN auth_user_id UUID UNIQUE REFERENCES auth.users(id)` (sin alterar `members.id` ni `dish_assignment_members.member_id`); `CREATE TABLE household_invitations`; actualización de la función `RLS` ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)); tablas de eventos de activación y reportes de fricción. |
| **Slice 4** | *Drop-off analytics* y medición longitudinal del *Outcome Principal* en 10–100 hogares. | Registro de cierre de ciclo sobre `weekly_menus` al iniciar nuevo menú para calcular con consultas SQL por cohorte el porcentaje de hogares que superan el `70 %` de compra en dos ciclos consecutivos. |

## 6. Criterios de verificación

El cumplimiento de este ADR se verificará en `docs/slice-0/tech-spec.md` (`T0.11`) y en las tareas de persistencia de cada micro-hito (`T1.2`, `T2.2`, `T3.2`):

1. **Aislamiento del SDK en `infrastructure/`:** ningún archivo fuera de `**/infrastructure/**` y la `Raíz de Composición` (`app/`) importa `package:supabase_flutter/**` ni tipos PostgREST.
2. **Esquema mínimo sin campos especulativos:** revisión de `supabase/migrations/` confirmando que existen únicamente las **7 tablas del Slice 0** (`households`, `members`, `recipes`, `recipe_ingredients`, `dish_assignments`, `dish_assignment_members`, `shopping_list_items`) y que no figuran columnas ni tablas adelantadas de slices posteriores (`auth_user_id`, `start_date`, `end_date`, `weekly_menus`, `household_invitations`).
3. **Migraciones reproducibles desde cero:** `supabase db reset` sobre Supabase CLI local aplica limpiamente todas las migraciones creando las 7 tablas, índices, *triggers* `updated_at` y las 4 funciones RPC sin intervención manual.
4. **Pruebas de integración de invariantes SQL:** tests automatizados contra PostgreSQL local verifican que el motor rechaza: (a) unidades fuera de las 7 canónicas, (b) `"al gusto"` con `quantity IS NOT NULL` o unidades numéricas con `quantity <= 0` / `NULL`, (c) ítems `'free'` con unidad/cantidad o `'menu'` sin unidad, (d) alta vía `add_dish_assignment_with_members` con lista vacía de miembros o miembros de otro hogar, y (e) `DELETE` o edición vía RPC de una `recipe` referenciada en `dish_assignments` (`CU-03.3`).
5. **Verificación de atomicidad, `REPLICA IDENTITY FULL` y exactitud decimal:** tests de integración sobre `replace_pending_menu_items` (`CU-06.5`) y `reset_active_menu_and_clear_purchased` (`CU-09.2`) confirman atomicidad ACID; se comprueba `REPLICA IDENTITY FULL` en las tablas con borrado suscritas a Realtime, el bloqueo `FOR UPDATE` en `save_recipe_with_ingredients` y que guardar/recuperar `NUMERIC(12, 4)` (p. ej. `0,125`) y multiplicadores `0.5 | 1.0 | 2.0` preserva valores exactos sin redondeo silencioso ni desviación de coma flotante.

## Enmienda 2026-12-30 (C1.1)

A raíz del cambio de alcance urgente **`C1.1`** ([C1.1.md](../slice-0/tasks/C1.1.md)), se añade la clasificación obligatoria de cada receta en `1..4` franjas de comida canónicas (`desayuno`, `almuerzo`, `merienda`, `cena`) mediante una **migración SQL aditiva** (`supabase/migrations/20261230000001_recipe_meal_slots.sql`), sin reescribir la migración inicial:

- **Decisión física:** se añade la columna `meal_slots text[] NOT NULL` directamente en `public.recipes` en lugar de crear una tabla puente `recipe_meal_slots`.
  - **Motivo:** conserva el esquema exacto de **7 tablas**, no añade nuevas suscripciones Realtime ni políticas RLS y permite blindar el invariante declarativamente en PostgreSQL con `CHECK`:
    `cardinality(meal_slots) BETWEEN 1 AND 4 AND meal_slots <@ ARRAY['desayuno', 'almuerzo', 'merienda', 'cena']::text[] AND array_position(meal_slots, NULL) IS NULL`.
  - Para compatibilidad al aplicar la migración sobre bases con datos previos, se añade con un `DEFAULT ARRAY['almuerzo']::text[]` transitorio seguido de `ALTER COLUMN meal_slots DROP DEFAULT`.
- **Actualización de la RPC transaccional:** se reemplaza `public.save_recipe_with_ingredients` eliminando la firma anterior de 5 parámetros (`DROP FUNCTION`) para evitar sobrecarga ambigua en PostgREST y creando la nueva firma de 6 parámetros con `p_meal_slots text[]`, que valida, deduplica y normaliza el orden canónico (`desayuno`, `almuerzo`, `merienda`, `cena`), reaplicando `REVOKE ALL ... FROM PUBLIC, anon` y `GRANT EXECUTE ... TO authenticated`.

## Enmienda 2027-01-02 (C3.1)

A raíz del cambio de alcance urgente **`C3.1`** (Variante B, [C3.1.md](../slice-0/tasks/C3.1.md)), se actualiza el comportamiento de `public.replace_pending_menu_items(uuid, jsonb)` mediante una **migración SQL aditiva** (`supabase/migrations/20270102000001_c3_1_prune_obsolete_purchased_menu_items.sql`), sin reescribir la migración inicial:

- **Decisión física:** se mantiene exactamente el esquema de **7 tablas**, así como el nombre, la firma `(uuid, jsonb)` y los permisos (`REVOKE ALL ... FROM PUBLIC, anon`, `GRANT EXECUTE ... TO authenticated`) de la RPC.
- **Lógica transaccional actualizada:**
  1. Elimina todos los ítems `origin = 'menu'` con `is_purchased = false`.
  2. Elimina los ítems `origin = 'menu'` con `is_purchased = true` cuya clave `(lower(btrim(display_name)), familia_de_unidad)` no exista en `p_items`.
  3. Inserta los nuevos ítems pendientes `origin = 'menu'` de `p_items` **excepto** aquellos cuya clave `(lower(btrim(display_name)), familia_de_unidad)` ya exista como `origin = 'menu' AND is_purchased = true`, evitando duplicados sin introducir recálculo diferencial de cantidades (`PH-5`, Slice 2).
- **Ítems libres (`origin = 'free'`):** nunca se ven afectados (ni pendientes ni comprados).
