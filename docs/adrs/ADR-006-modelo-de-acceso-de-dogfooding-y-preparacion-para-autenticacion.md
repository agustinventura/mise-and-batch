# ADR-006: Modelo de acceso de dogfooding y preparación para autenticación (PH-7)

- **Estado:** Aprobado
- **Fecha:** 2026-12-24
- **Tarea relacionada:** `T0.6` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto directo en Slice 1 y Slice 3 — `PH-7`)

## 1. Contexto

El **Slice 0 (*Walking Skeleton*)** de **Mise and Batch** valida en casa (*dogfooding*) durante dos ciclos semanales reales el bucle **Receta → Menú Semanal → Lista de la Compra Única (con ítems libres `PH-6`) → Compra Compartida**, según [slice-0-definition.md](../product/slice-0-definition.md).

En materia de acceso, identidad y seguridad de datos confluyen cinco condicionantes que este ADR resuelve de forma coordinada con [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md), [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) y [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md):

1. **Prohibición estricta de pantallas de registro o login en el Slice 0:** [slice-0-definition.md](../product/slice-0-definition.md) (§1.2, §6.1 y `CU-01`) excluye el alta de cuentas, el inicio de sesión y las invitaciones (`PH-7`). Al abrir la app en cualquiera de los dos móviles Android de casa, el usuario solo elige con un toque qué perfil preconfigurado del hogar utiliza (`CU-01`), elección recordada localmente en ese teléfono.
2. **Protección del backend en internet desde el día 1:** siguiendo [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md), el cliente Flutter se conecta a **Supabase (PostgreSQL con *Row-Level Security* — RLS — y Supabase Auth)**. Al ser un servicio accesible en internet, **no podemos dejar las tablas abiertas públicamente al tráfico anónimo ni subir secretos a Git**.
3. **Aislamiento multi-hogar temprano antes de `PH-7`:** en el **Slice 1** entrarán al menos 2 hogares externos en prueba guiada ([vertical-slices-plan.md](../product/vertical-slices-plan.md) §2), mientras que `PH-7` (*Magic Links*) llega en el **Slice 3**. El mecanismo de acceso debe aislar hogares sin adelantar UI de autenticación.
4. **Disciplina YAGNI hoy sin hipotecar el Slice 3 (`PH-7`):** en el Slice 0 no debemos añadir columnas ni tablas de autenticación individual que aún no se usan (como `auth_user_id` o tablas de invitaciones), pero sí evitar acoplar los identificadores de miembro a cuentas externas para que en el Slice 3 baste un `ALTER TABLE` aditivo sin migrar datos históricos (`dish_assignment_members.member_id` en `CU-04`).
5. **Pureza del núcleo (`ADR-001`):** `domain` y `application` deben permanecer 100 % agnósticos de Supabase Auth, JWTs o credenciales técnicas.

## 2. Opciones evaluadas

Analizamos dos decisiones complementarias: **cómo proteger el acceso a datos durante el *dogfooding* sin login de usuario** (Dimensión A) y **cómo modelar la identidad de `Member` sin adelantar columnas del Slice 3** (Dimensión B).

### 2.1. Dimensión A: Acceso al backend durante el dogfooding en Slice 0

#### Opción A1: Acceso público anónimo sin autenticación técnica

El cliente Flutter se conecta únicamente con la URL del proyecto y la `anon key` pública, dejando RLS desactivado o abierto (`USING (true)`) para el rol `anon`.

- **Pros:** cero configuración de sesión en `infrastructure`.
- **Contras:** **riesgo inaceptable en internet** (la `anon key` es pública; cualquier filtración expone lectura y borrado total de la base de datos), deja RLS sin validar y no permite aislar hogares piloto en el Slice 1.

#### Opción A2: Autenticación técnica silenciosa de dogfooding con RLS activo desde el día 1

Se aprovisiona en Supabase Auth una **cuenta técnica con rol `authenticated` acotada al hogar de *dogfooding*** (nunca `service_role`). Las credenciales de conexión al proyecto Supabase (`config/supabase-credentials.json`) y los datos del primer arranque silencioso del hogar (`config/bootstrap.json`) se mantienen separados en dos archivos locales en `.gitignore` e inyectados al compilar el `.apk` privado mediante múltiples `--dart-define-from-file`. Al arrancar la app, un adaptador en `infrastructure` inicia o restaura silenciosamente esa sesión en segundo plano sin ninguna pantalla de login. En PostgreSQL, **RLS nace activo en las 7 tablas desde el Hito 0.1**, restringiendo toda operación al `household_id` estampado en `app_metadata.household_id` de la cuenta técnica.

- **Pros:**
  - **Cero UI de login (`CU-01` intacto):** el usuario entra directo al selector de perfil en un toque.
  - **Base de datos cerrada al tráfico anónimo:** el rol `anon` no tiene acceso a ninguna tabla de negocio.
  - **Mínimo código y reutilizable en Slice 1:** permite aislar también los 2 hogares piloto externos del Slice 1 reutilizando el mismo `config/supabase-credentials.json` y variando únicamente el `bootstrap` de cada hogar, sin adelantar `PH-7`.
- **Contras:**
  - Requiere un *bootstrap* ligero de sesión en `infrastructure` y mantener `config/supabase-credentials.json` y `config/bootstrap.json` en local fuera de Git.
  - Quien extrajera el binario del `.apk` privado instalado en los 2 móviles de casa podría obtener la credencial de ese hogar de pruebas (riesgo acotado al no publicarse el `.apk` y retirarse la cuenta técnica en el Slice 3).

#### Opción A3: Pantalla de login tradicional visible para el usuario en Slice 0

Incluir una pantalla de inicio de sesión individual antes de entrar en la app.

- **Pros:** sesión autenticada individual por adulto desde el inicio.
- **Contras:** **viola directamente la frontera funcional del Slice 0** ([slice-0-definition.md](../product/slice-0-definition.md) §1.2 y §7.2) e introduce *scope creep* en UI y flujos de cuenta.

| Criterio | A1: Público anónimo (`anon` abierto) | A2: Sesión técnica silenciosa + RLS (Elegida) | A3: Login visible en Slice 0 |
| --- | :---: | :---: | :---: |
| Cumple frontera del Slice 0 (cero UI de login) | Sí | **Sí** | No (*scope creep* prohibido) |
| Protección frente a acceso anónimo en internet | Nula | **Alta** (`anon` bloqueado + RLS activo) | Alta |
| Valida políticas RLS por `household_id` desde Hito 0.1 | No | **Sí** | Sí |
| Soporta hogares piloto guiados en Slice 1 sin `PH-7` | No | **Sí** (1 cuenta técnica por hogar piloto) | Sí (con coste de *onboarding*) |

### 2.2. Dimensión B: Identidad de miembro y preparación YAGNI para PH-7

#### Opción B1: Acoplar MemberId al UID de Supabase Auth (`members.id == auth.users.id`)

- **Pros:** relación 1:1 directa con el proveedor de Auth cuando existen cuentas individuales.
- **Contras:** **incompatible con `CU-01` en Slice 0** (dos perfiles `Miembro A` y `Miembro B` no pueden existir sin cuentas individuales de Auth) y acopla las claves primarias del dominio al proveedor externo.

#### Opción B2: Añadir ya en Slice 0 columnas/tablas anticipadas de Auth (`members.auth_user_id NULL`)

- **Pros:** deja la columna creada de antemano en la migración inicial.
- **Contras:** **viola el principio YAGNI fijado con [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md)**: introduce columnas permanentemente a `NULL` y ramas SQL muertas en funciones RLS que no se ejecutan ni prueban con usuarios reales hasta el Slice 3, cuando añadir una columna anulable en PostgreSQL mediante `ALTER TABLE` cuesta una sola línea y cero migración destructiva.

#### Opción B3: MemberId de dominio independiente hoy + extensión vía ALTER TABLE en Slice 3 (Elegida)

Cada `Member` tiene exclusivamente su `MemberId` (`members.id UUID`) propio del dominio dentro de `Household` (`1:N`), sin ninguna columna de autenticación en `public.members` durante el Slice 0. Toda clave foránea de negocio (`dish_assignment_members.member_id`) apunta a `members.id`. Cuando llegue el Slice 3 (`PH-7`), una migración aditiva ejecutará `ALTER TABLE public.members ADD COLUMN auth_user_id uuid UNIQUE REFERENCES auth.users(id)`.

- **Pros:**
  - **100 % YAGNI en Slice 0:** cero columnas vacías ni SQL especulativo hoy.
  - **Cero migración destructiva mañana:** como `members.id` ya es un `UUID` independiente de Auth, añadir `auth_user_id` en el Slice 3 no altera ninguna clave primaria ni ninguna referencia en `dish_assignment_members`, recetas o listas.
- **Contras:** ninguno.

| Criterio | B1: `MemberId == auth.users.id` | B2: `MemberId` + `auth_user_id NULL` hoy | B3: Solo `MemberId` hoy + `ALTER TABLE` en Slice 3 (Elegida) |
| --- | :---: | :---: | :---: |
| Soporta perfiles `CU-01` sin login individual | No | Sí | **Sí** |
| Esquema Slice 0 libre de columnas/código muerto (YAGNI) | No | No (`NULL` permanente en Slice 0–2) | **Sí (100 % limpio)** |
| Evita reescribir FKs históricas al activar `PH-7` | No | Sí | **Sí (`members.id` inmutable)** |

## 3. Decisión

Adoptamos **Opción A2 + Opción B3**: **Autenticación técnica silenciosa por hogar en `infrastructure` con políticas *Row-Level Security* (RLS) activas sobre las 7 tablas del Slice 0**, combinada con **identidad de dominio `MemberId` limpia y sin columnas anticipadas de Auth** (posponiendo `auth_user_id` y `household_invitations` a migraciones `ALTER TABLE` / `CREATE TABLE` del Slice 3) e inyección de configuración fuera de Git separada en dos archivos (`config/supabase-credentials.json` y `config/bootstrap.json`) mediante `--dart-define-from-file`.

### 3.1. Autenticación técnica silenciosa y RLS estricto del Slice 0

```mermaid
flowchart TB
    CFG_SB["config/supabase-credentials.json (URL + Anon Key por entorno)"]
    CFG_BS["config/bootstrap.json (Hogar + cuenta técnica para arranque silencioso)"]

    subgraph App["Cliente Móvil Flutter (Móviles Android A y B)"]
        BOOT["Raíz de Composición (app/bootstrap)"]
        UI1["Presentación: Vista 1 Selector de Perfil (CU-01, 1 toque, sin login)"]
        CORE["Dominio + Aplicación: Household, Member (MemberId), DishAssignment"]
        AUTH_ADAPTER["Infraestructura: SupabaseSessionBootstrap (sesión silenciosa)"]
        LOCAL_STORE["Infraestructura: Almacenamiento local de active_member_id"]
        REPO["Infraestructura: Repositorios Supabase (PostgreSQL + Realtime)"]
    end

    subgraph Supabase["Backend Gestionado Supabase (ADR-003)"]
        SBAUTH["Supabase Auth (Cuenta técnica rol authenticated, app_metadata.household_id)"]
        RLS["PostgreSQL + RLS activo en las 7 tablas: household_id = current_household_id()"]
    end

    CFG_SB -.->|"--dart-define-from-file"| BOOT
    CFG_BS -.->|"--dart-define-from-file"| BOOT
    BOOT -->|"1. asegura sesión técnica antes de abrir streams"| AUTH_ADAPTER
    AUTH_ADAPTER <-->|"JWT authenticated (sin UI)"| SBAUTH
    UI1 -->|"lee y cambia MemberId activo"| CORE
    CORE --> LOCAL_STORE
    CORE --> REPO
    REPO <-->|"consultas y sync filtrados por RLS"| RLS
```

1. **Arranque silencioso en `infrastructure` y manejo del primer arranque sin red:**
   - En `app/bootstrap`, `SupabaseSessionBootstrap` comprueba si el SDK de Supabase ya conserva sesión válida en el dispositivo; si no existe, ejecuta `signInWithPassword` en segundo plano con las credenciales técnicas inyectadas en compilación.
   - El usuario **jamás ve pantallas de login**; si el teléfono aún no recuerda un perfil local, entra directamente en la **Vista 1: Selector de Perfil del Hogar (`CU-01`)**.
   - **Caso borde (primer arranque sin conexión):** si tras instalar el `.apk` la app se abre por primera vez sin cobertura (sin sesión cacheada aún en el teléfono), `SupabaseSessionBootstrap` devuelve `NetworkUnavailable` ([ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)) mostrando una pantalla limpia de recuperación (*"Se necesita conexión a internet la primera vez para conectar con el hogar"*) con botón **"Reintentar"**; en arranques posteriores el SDK reutiliza la sesión cacheada.
2. **Separación entre sesión de transporte y perfil activo del dispositivo (`CU-01`):**
   - Ambos teléfonos comparten en el Slice 0 la sesión técnica del hogar contra Supabase, mientras cada teléfono persiste localmente su `MemberId` activo (`Miembro A` o `Miembro B`) mediante `ActiveProfileLocalStorePort` ([ADR-005](ADR-005-arquitectura-de-presentacion-navegacion-y-gestion-de-estado.md)).
3. **Políticas RLS simples y sin código muerto en las 7 tablas ([ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md)):**
   - Las 7 tablas del Slice 0 (`households`, `members`, `recipes`, `recipe_ingredients`, `dish_assignments`, `dish_assignment_members`, `shopping_list_items`) habilitan `ROW LEVEL SECURITY` desde el Hito 0.1 y bloquean por completo al rol `anon`.
   - Todas las políticas RLS delegan en una única función SQL `STABLE` mínima `public.current_household_id()` que en el Slice 0 lee exclusivamente `(auth.jwt() -> 'app_metadata' ->> 'household_id')::uuid` (metadato administrativo `raw_app_meta_data` fijado en el *seed* de `ADR-008`, no modificable desde el cliente). No se incluye ninguna consulta anticipada sobre columnas futuras.

### 3.2. Modelo de identidad limpio en el Slice 0

```mermaid
erDiagram
    HOUSEHOLDS ||--|{ MEMBERS : "contiene (1:N)"
    HOUSEHOLDS ||--o{ DISH_ASSIGNMENTS : "aisla por RLS"
    DISH_ASSIGNMENTS ||--|{ DISH_ASSIGNMENT_MEMBERS : "asigna a 1..N (CU-04)"
    MEMBERS ||--o{ DISH_ASSIGNMENT_MEMBERS : "participa en N:M"

    HOUSEHOLDS {
        uuid id PK "HouseholdId de dominio"
        text name "Nombre del hogar"
    }
    MEMBERS {
        uuid id PK "MemberId de dominio (independiente de Auth)"
        uuid household_id FK "FK a households.id"
        text display_name "Nombre visible en CU-01 y CU-04"
    }
    DISH_ASSIGNMENTS {
        uuid id PK "AssignmentId de dominio"
        uuid household_id FK "FK a households.id (filtro RLS y Realtime)"
        uuid recipe_id FK "FK a recipes.id"
    }
    DISH_ASSIGNMENT_MEMBERS {
        uuid dish_assignment_id PK "FK a dish_assignments.id"
        uuid member_id PK "FK a members.id"
        uuid household_id FK "FK a households.id (filtro RLS y Realtime)"
    }
```

- **`MemberId` como única referencia de miembro:** tanto el selector local de perfil (`CU-01`) como la tabla puente `dish_assignment_members.member_id` (`CU-04`) apuntan exclusivamente a `members.id`.
- **Cero artefactos del Slice 3 en el esquema actual:** ni `auth_user_id` ni `household_invitations` existen en las migraciones ni en el código del Slice 0.

### 3.3. Gestión de configuración compilada y protección de secretos

La configuración se divide explícitamente en **dos archivos con distinto eje de cambio y ciclo de vida**, inyectados conjuntamente aprovechando el soporte nativo de Flutter para múltiples `--dart-define-from-file`:

```bash
flutter build apk \
  --dart-define-from-file=config/supabase-credentials.json \
  --dart-define-from-file=config/bootstrap.json
```

| Artefacto / Variable | Versionado en Git | Uso y reglas de seguridad |
| --- | :---: | --- |
| `config/supabase-credentials.example.json` y `config/bootstrap.example.json` | **Sí** | Plantillas documentadas sin secretos reales (`https://example.supabase.co`, `replace-me`). |
| `config/supabase-credentials.json` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`) | **No** (`.gitignore`) | Credenciales de conexión al proyecto Supabase (local o Cloud). Permanece vigente a lo largo de todos los Slices 0–4. |
| `config/bootstrap.json` (`BOOTSTRAP_HOUSEHOLD_ID`, `BOOTSTRAP_TECH_EMAIL`, `BOOTSTRAP_TECH_PASSWORD`) | **No** (`.gitignore`) | Datos del hogar semilla y cuenta técnica (`authenticated`) usados únicamente para el primer arranque silencioso en Slices 0–2; se retira limpiamente en el Slice 3 (`PH-7`). |
| `SUPABASE_SERVICE_ROLE_KEY` / `DATABASE_URL` | **Jamás en cliente** | **Prohibidos** en ambos JSON, en `lib/` y en cualquier `.apk` (`service_role` elude RLS; reservado a scripts locales de `ADR-008`). |

1. **Cero secretos *hardcodeados*** en archivos `.dart`, tests o scripts versionados.
2. **Validación *fail-fast* en arranque real** si faltan variables requeridas de `String.fromEnvironment` ([ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)).
3. **Tests unitarios y de widgets 100 % independientes:** `flutter test` corre en memoria con *Fakes* ([ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md)) sin leer `config/supabase-credentials.json` ni `config/bootstrap.json`.

### 3.4. Límites de esta decisión (qué NO se decide ni construye en este ADR)

- **Esquema físico completo de las 7 tablas y RPCs:** definido en [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md).
- **Persistencia local del `MemberId` activo en dispositivo (`CU-01`):** definida en [ADR-005](ADR-005-arquitectura-de-presentacion-navegacion-y-gestion-de-estado.md).
- **Script de *seed* de la cuenta técnica + hogar semilla y distribución del `.apk`:** competencia de `ADR-008`.
- **Tablas, columnas, *deep links* y pantallas de `PH-7` (*Magic Links*):** se diseñarán y añadirán mediante migración aditiva exclusivamente al abrir el **Slice 3**.

## 4. Consecuencias

- **Positivas:**
  - Cumple la prohibición de pantallas de login en el Slice 0 (`CU-01`) manteniendo la base de datos cerrada al tráfico anónimo con RLS real desde el Hito 0.1.
  - Respeta estrictamente YAGNI: cero columnas `NULL` anticipadas ni ramas SQL sin uso en el Slice 0.
  - Al tener `Member` su propio `UUID` de dominio independiente, la futura incorporación de autenticación individual en el Slice 3 será puramente aditiva (`ALTER TABLE`) sin tocar datos históricos.
- **Negativas / riesgos asumidos:**
  - En el Slice 0 el servidor no distingue criptográficamente qué teléfono ejecutó una escritura dentro del mismo hogar (ambos comparten la cuenta técnica del hogar), lo cual es plenamente asumible para *dogfooding* doméstico.
  - La credencial de la cuenta técnica viaja en el `.apk` privado instalado en los dos móviles de casa.
- **Mitigación:**
  - La cuenta técnica solo tiene rol `authenticated` acotado por RLS a un único `household_id` (nunca `service_role`), el `.apk` no es público y la credencial puede rotarse o desactivarse al instante en Supabase Auth.

## 5. Impacto en Slices 1–4

```mermaid
flowchart LR
    S0["Slice 0: Sesión técnica silenciosa + RLS app_metadata + MemberId limpio"]
    S1["Slice 1: 1 cuenta técnica aislada por hogar piloto (0 cambios de esquema Auth)"]
    S3["Slice 3 (PH-7): ALTER TABLE members ADD auth_user_id + CREATE TABLE household_invitations"]

    S0 -->|"Reutiliza tal cual para 3 hogares piloto"| S1
    S1 -->|"Migración SQL aditiva sin tocar MemberId ni FKs"| S3
```

| Slice | Evolución funcional prevista | Qué se añade en ese momento (sin haberlo adelantado al Slice 0) |
| --- | --- | --- |
| **Slice 1** | Prueba guiada con 3 hogares piloto (el propio + 2 externos). | Cero cambios de código o esquema de acceso: cada hogar piloto recibe su `household_id` y cuenta técnica propia aislada por RLS reutilizando el mismo `config/supabase-credentials.json` y compilando su `.apk` con su `config/bootstrap-<hogar>.json` *(viable para 2 hogares Android; si algún piloto usara iPhone, requeriría habilitar compilación/distribución iOS anticipada sobre el mismo código Flutter según [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md))*. |
| **Slice 2** | Operación *Offline-First* integral (`PH-9`). | La sesión técnica cacheada por el SDK y el `MemberId` local permiten operar offline y sincronizar bajo las mismas políticas RLS al reconectar ([ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)). |
| **Slice 3** | Alta de hogar e invitación por *Magic Link* con caducidad y revocación (`PH-7`). | Migración SQL aditiva: `ALTER TABLE public.members ADD COLUMN auth_user_id uuid UNIQUE REFERENCES auth.users(id)` + `CREATE TABLE public.household_invitations`, actualización en un único punto de la función auxiliar de RLS para validar `members.auth_user_id = auth.uid()`, y retirada limpia de `config/bootstrap.json` y la cuenta técnica manteniendo intacto `config/supabase-credentials.json`. |
| **Slice 4** | Escala de 10 a 100 hogares activos. | Operación estándar con sesiones individuales por miembro y RLS por pertenencia en `members`. |

## 6. Criterios de verificación

El cumplimiento de este ADR se comprobará en `docs/slice-0/tech-spec.md` (`T0.11`), en el *scaffolding* (`T0.12`) y en el Hito 0.1 (`Fase 1`):

1. **Cero pantallas de autenticación y cero columnas especulativas en Slice 0:** la app solo contiene las 4 vistas de [slice-0-definition.md](../product/slice-0-definition.md) (§6), y la tabla `public.members` en `supabase/migrations/` contiene únicamente `id`, `household_id`, `display_name`, `created_at` y `updated_at` (sin `auth_user_id` ni tabla `household_invitations`).
2. **Bloqueo efectivo de acceso anónimo y cruzado (test de integración RLS):** cualquier operación sobre las 7 tablas usando solo `SUPABASE_ANON_KEY` sin sesión `authenticated`, o con una sesión autenticada de otro `household_id`, devuelve cero filas o rechazo RLS.
3. **Pureza del dominio frente a Auth:** ningún archivo en `**/domain/**` ni `**/application/**` referencia `supabase`, tokens JWT ni `String.fromEnvironment`.
4. **Higiene de secretos en Git:** `.gitignore` excluye `config/supabase-credentials.json`, `config/bootstrap.json` (y variantes locales `config/bootstrap-*.json`), existen `config/supabase-credentials.example.json` y `config/bootstrap.example.json` sin secretos reales, y no existen claves `service_role` ni credenciales reales en archivos rastreados por Git.
