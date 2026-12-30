# ADR-005: Arquitectura de presentación, navegación y gestión de estado

- **Estado:** Aprobado
- **Fecha:** 2026-12-24
- **Tarea relacionada:** `T0.5` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto transversal en Slices 1–4)

## 1. Contexto

Con [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) y [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) aprobados, el cliente de **Mise and Batch** queda establecido como una aplicación móvil en **Flutter (`stable`) y Dart 3** orientada a Android en el Slice 0 (y lista para iOS en Slices 1–4), diseñada con **Material 3 en orientación vertical (*portrait*) para uso a una mano**, estructurada internamente mediante **Arquitectura Hexagonal pragmática** en cinco módulos funcionales acíclicos (`shared ← household ← recipes ← weekly_menu ← shopping_list`) y **evitando `build_runner` / generación de código**.

Para poder redactar `docs/slice-0/tech-spec.md` (`T0.11`) y paralelizar la construcción de las pantallas en *git worktrees* independientes (`T1.3`, `T1.4`, `T2.3`, `T2.4`, `T3.3`, `T3.4`) sin colisiones ni divergencias de estilo entre agentes de IA, este ADR debe fijar cuatro decisiones acopladas en la capa `presentation` y en la `Raíz de Composición` (`app`):

1. **Gestión de estado reactivo e inyección de dependencias (DI):** cómo se suscriben las vistas a los `Stream` de dominio (catálogo compartido, menú activo, lista única y estado de conexión), cómo invocan los casos de uso de `application` sin importar jamás `infrastructure`, y cómo se inyectan adaptadores reales en producción frente a dobles en memoria en *Widget Tests* sin usar `*.g.dart`.
2. **Navegación declarativa y ergonomía a una mano:** cómo transita el usuario entre las **4 vistas mínimas** definidas en la sección 6 de [slice-0-definition.md](../product/slice-0-definition.md), los diálogos/hojas inferiores (`CU-01`, `CU-04`, `CU-09.1`, `CU-10`) y el aviso honesto de estado de red, dejando preparada la entrada de enlaces externos (`PH-7` *Magic Links* en el Slice 3).
3. **Estado efímero de formularios dinámicos y exploración del tablero `7x4`:** cómo gobernar localmente las filas dinámicas de ingredientes con reacción inmediata a `"al gusto"` (`CU-02.4`), preservación de entrada ante errores (`CU-02.2`, `CU-02.3`) y bloqueo por uso en menú (`CU-03.3`), así como una disposición vertical de los 7 días × 4 franjas que evolucione limpiamente hacia el *Bottom Drawer* con *drag-and-drop* (`PH-3`) en el Slice 1.
4. **Persistencia local del perfil activo del hogar (`CU-01`):** cómo recordar en cada teléfono qué miembro (`1:N`) está operando y permitir alternar instantáneamente entre Miembro A y Miembro B sin alterar ni borrar datos compartidos del hogar.

## 2. Opciones evaluadas

### 2.1. Dimensión A: Gestión de estado reactivo e inyección de dependencias

#### Opción A1: Riverpod manual con flutter_riverpod sin generación de código

Uso de `flutter_riverpod` declarando explícitamente en Dart 3 `Provider`, `StreamProvider`, `Notifier` y `AsyncNotifier` (con modificadores `.autoDispose` y `.family` donde aplique), prescindiendo por completo de `riverpod_annotation`, `riverpod_generator` y `build_runner`. Los contratos de los puertos de `application/ports/` se exponen como `Provider<Puerto>` abstractos cuyos valores reales de `infrastructure` se inyectan exclusivamente mediante `ProviderScope(overrides: [...])` en la `Raíz de Composición` (`app`).

- **Pros:**
  - **Cero `build_runner` y cero `get_it`:** un único mecanismo ligero resuelve estado reactivo, composición de `Stream` e inyección de dependencias sin archivos `*.g.dart` ni *service locators* globales mutables.
  - **Composición declarativa de `Stream` y *pattern matching* en Dart 3:** `AsyncValue` (`AsyncData`, `AsyncLoading`, `AsyncError`) permite cruzar de forma reactiva varios flujos (p. ej. `ActiveWeeklyMenu` + catálogo de `Recipe` + `Member` en la Vista 3, o `Recipe` + `RecipeUsageQueryPort` en la Vista 2) gestionando suscripciones y `dispose` automáticamente.
  - **Cumplimiento estricto de `ADR-001` y *Widget Tests* herméticos:** las lecturas simples consumen los `Stream` de los puertos sin *UseCases* pasamanos, `presentation` solo conoce interfaces de `application/ports/` y tipos de `domain`, y cada *Widget Test* monta su propio `ProviderScope` aislado en milisegundos.
- **Contras:**
  - La declaración manual en **Riverpod `^2.6.x`** es ligeramente más verbosa que las anotaciones `@riverpod` (unas 3–4 líneas por `AutoDisposeNotifierProvider`), y exige disciplina para no meter reglas de dominio dentro de los `Notifier` de UI.

#### Opción A2: flutter_bloc con Bloc, Cubit y RepositoryProvider o get_it

Modelado de cada pantalla o flujo mediante `Cubit` o `Bloc` (eventos y estados inmutables) combinado con `RepositoryProvider` en el árbol de widgets o `get_it` para localizar repositorios y casos de uso.

- **Pros:**
  - Separación muy explícita entre eventos de entrada y estados emitidos, excelente trazabilidad de transiciones complejas y amplia presencia en el corpus de entrenamiento de modelos de IA.
- **Contras:**
  - **Mayor ceremonia (*boilerplate*):** incluso consultas reactivas simples o combinaciones de dos `Stream` requieren clases `State` dedicadas y gestión explícita de suscripciones (`emit.forEach` o `StreamSubscription` manuales), rozando la regla anti-*boilerplate* de `ADR-001`.
  - **Doble herramienta para estado y DI:** obliga a mantener `RepositoryProvider` anidados o un contenedor global `get_it` (cuyo estado singleton requiere `reset()` cuidadoso entre tests paralelos).

#### Opción A3: Primitivas nativas de Flutter con ChangeNotifier, ValueNotifier, StreamBuilder e inyección manual

Uso exclusivo del SDK de Flutter (`ValueNotifier`, `ChangeNotifier`, `ListenableBuilder`, `StreamBuilder`) junto con un `InheritedWidget` propio para pasar repositorios y casos de uso desde `app`.

- **Pros:**
  - Cero dependencias externas en `pubspec.yaml` y control directo sobre primitivas estándar del framework.
- **Contras:**
  - **Reinvención propensa a fugas y errores con IA:** cruzar múltiples `Stream` en tiempo real (menú + recetas + miembros + estado de red), cachear el último valor emitido, unificar estados `loading/data/error` y liberar suscripciones sin fugas deriva rápidamente en `StreamBuilder` profundamente anidados o infraestructura reactiva casera difícil de mantener.

#### Matriz comparativa de gestión de estado y DI

| Criterio | A1: Riverpod manual sin codegen (Elegida) | A2: `flutter_bloc` + `RepositoryProvider`/`get_it` | A3: Primitivas nativas + DI manual |
| --- | :---: | :---: | :---: |
| Cero `build_runner` / `*.g.dart` (`ADR-002`) | Sí | Sí | Sí |
| Baja ceremonia / anti-*boilerplate* (`ADR-001`) | **Alta** (`StreamProvider` directo) | Media (clases Estado/Evento por flujo) | Media-Baja (`StreamBuilder` anidados) |
| Composición reactiva de múltiples `Stream` | **Excelente** (`ref.watch` declarativo) | Media (orquestación manual en `Cubit`) | Baja (propenso a errores de ciclo de vida) |
| DI limpia en `app` y aislamiento en *Widget Tests* | **Excelente** (`ProviderScope` overrides) | Alta con `RepositoryProvider` / Media con `get_it` | Media (árbol `InheritedWidget` propio) |
| Consistencia del código generado por IA | **Muy alta** | Muy alta | Media (patrones ad-hoc entre vistas) |

### 2.2. Dimensión B: Navegación entre las 4 vistas mínimas y preparación para enlaces externos

En todas las alternativas se adopta una estructura ergonómica común de **Material 3 a una mano**: pantalla puerta inicial para **Vista 1 (Selector de Perfil)** cuando el dispositivo aún no tiene miembro activo, y un **Shell principal** con `NavigationBar` inferior de 3 destinos al alcance del pulgar (**Menú Semanal**, **Lista de la Compra**, **Recetas**) más acceso superior al **Perfil Activo** (`CU-01.2`). Se evalúa el motor de enrutamiento subyacente:

#### Opción B1: Enrutamiento declarativo con go_router sin generación de código

Configuración explícita de `GoRouter` (paquete oficial mantenido por el equipo de Flutter, sin `go_router_builder`) usando `StatefulShellRoute.indexedStack` para los 3 destinos principales, `redirect` reactivo vinculado al proveedor del perfil activo (`CU-01.1`) y subrutas tipadas por identificador (`/recipes/new`, `/recipes/:recipeId`, `/recipes/:recipeId/edit`).

- **Pros:**
  - **Guardián declarativo para `CU-01`:** la función `redirect` redirige automáticamente a `/profile-select` si no hay perfil local válido y libera el paso al shell en cuanto el usuario elige perfil, sin lógica imperativa acoplada a los botones.
  - **Preservación de estado por pestaña:** `StatefulShellRoute.indexedStack` conserva la posición de *scroll* del Tablero Semanal al saltar a consultar la Lista de la Compra o una Receta y volver, gestionando correctamente el botón físico/gesto *Atrás* de Android.
  - **Camino directo a `PH-7` (*Magic Links*, Slice 3):** resuelve rutas basadas en URI de serie (*Android App Links* / *iOS Universal Links*), permitiendo añadir `/invite/:token` en el Slice 3 sin reescribir la navegación ni añadir *codegen*.
- **Contras:**
  - Incorpora una dependencia externa oficial (`go_router`) y exige pasar IDs tipados en ruta en lugar de instancias mutables arbitrarias.

#### Opción B2: Navigator imperativo del SDK con IndexedStack manual

Un widget raíz comprueba con un `if` si existe perfil activo para mostrar el selector o un `Scaffold` con `IndexedStack`, empujando pantallas secundarias mediante `Navigator.of(context).push(...)` *(descartando usar `RouterDelegate` crudo de Navigator 2.0 por su elevado boilerplate)*.

- **Pros:**
  - Cero paquetes adicionales y curva mínima para las 4 pantallas planas del Slice 0.
- **Contras:**
  - **Fricción en Android y retrabajo en Slice 3:** coordinar pilas independientes por pestaña con el botón *Atrás* del sistema Android (`PopScope`) requiere código manual repetitivo, y en el Slice 3 (`PH-7` *Magic Links* y `PH-8` apertura desde notificación) obligaría a acoplar un parser de enlaces profundo externo o migrar tardíamente a `go_router`.

#### Matriz comparativa de navegación

| Criterio | B1: `go_router` manual + `StatefulShellRoute` (Elegida) | B2: `Navigator` imperativo + `IndexedStack` |
| --- | :---: | :---: |
| Cero `build_runner` (`ADR-002`) | Sí | Sí |
| Puerta reactiva de perfil inicial (`CU-01.1`) | **Nativa** (`redirect` centralizado) | Manual (condicional + limpieza de pila) |
| Preservación de *scroll* y botón *Atrás* en Android | **Nativa** (`StatefulShellRoute.indexedStack`) | Requiere `Navigator` anidados y `PopScope` manual |
| Preparación para *Magic Links* `PH-7` (Slice 3) | **Directa** (rutas URI declarativas) | Baja (requiere refactor o *routing* paralelo) |
| Mantenimiento y soporte oficial | 1st-party (`flutter.dev`) | SDK base Flutter |

### 2.3. Dimensión C: Estado efímero de formularios dinámicos y disposición del tablero 7x4

#### Subdimensión C.1: Formulario dinámico de recetas (`CU-02`, `CU-03`)

- **Opción C1 — Controlador efímero inmutable (`AutoDisposeNotifier`) con filas identificadas por clave local estable (Elegida):** el borrador del formulario vive en un estado inmutable de presentación (`RecipeFormDraftState`) donde cada fila de ingrediente posee un `localRowId` estable, nombre, `CanonicalUnit`, texto de cantidad y error de validación por campo. Cambiar la unidad a `"al gusto"` limpia y oculta/deshabilita inmediatamente la cantidad en el estado (`CU-02.4`); al guardar se invoca la validación de `domain`/`application` preservando íntegro el borrador si hay errores (`CU-02.2`, `CU-02.3`).
  - *Pros:* 100 % testeable en unit/widget tests sin gestos frágiles; inmune a errores de reciclaje de `TextEditingController` al borrar filas intermedias.
  - *Contras:* requiere sincronizar controladores de texto por `localRowId` en widgets hoja dedicados.
- **Opción C2 — `Form` clásico con `GlobalKey<FormState>` y `setState` local:** sencillo en formularios estáticos de 2 campos, pero propenso a desincronización de índices al añadir/quitar ingredientes dinámicos y mezcla reglas de negocio (`"al gusto"`, validación decimal) dentro de callbacks de widgets.

#### Subdimensión C.2: Exploración vertical de los 7 días × 4 franjas (Vista 3) y evolución a `PH-3`

- **Opción D1 — Barra superior anclada de días (`L`–`D`) sincronizada con lista vertical continua de días y sus 4 franjas apiladas (Elegida):** una tira horizontal compacta de chips (`L M X J V S D`) permite saltar con el pulgar a cualquier día, mientras el cuerpo recorre en un único *scroll* vertical continuo los 7 días con sus 4 tarjetas de hueco (`Desayuno`, `Almuerzo`, `Merienda`, `Cena`) apiladas.
  - *Pros:* legibilidad total en vertical con áreas táctiles `>= 48x48 dp`; permite ojear días contiguos al planificar *batch cooking* (`2x`); en el Slice 1 (`PH-3`) el mismo lienzo vertical incorpora debajo un `DraggableScrollableSheet` (*Bottom Drawer*) envolviendo cada tarjeta de hueco en un `DragTarget<Recipe>` sin rehacer la vista.
  - *Contras:* requiere coordinar el desplazamiento al pulsar un chip de día (`Scrollable.ensureVisible` o controlador por sección).
- **Opción D2 — Pestañas aisladas de un solo día (`TabBarView`) o rejilla bidimensional `7x4`:** una rejilla `7x4` en *portrait* colapsa el ancho útil por debajo de `48 dp` haciendo ilegibles los platos apilados (`PH-10`), mientras que aislar un único día por pantalla dificulta ver la continuidad semanal y entorpece arrastrar platos entre días en `PH-3` (Slice 1).

| Dimensión de UI local | Opción elegida | Alternativa descartada | Motivo decisivo |
| --- | --- | --- | --- |
| **Formulario dinámico (`CU-02`)** | **C1:** `AutoDisposeNotifier` + estado inmutable con `localRowId` | **C2:** `GlobalKey<FormState>` + `setState` | Reacción determinista a `"al gusto"` (`CU-02.4`), preservación de errores y borrado seguro de filas. |
| **Tablero Semanal `7x4` (`CU-04`)** | **D1:** Chips de día anclados + *scroll* vertical continuo de 4 franjas/día | **D2:** Rejilla 2D o vista aislada de 1 solo día | Ergonomía con un pulgar hoy y encaje directo de *Bottom Drawer* + *drag-and-drop* (`PH-3`) en Slice 1. |

### 2.4. Dimensión D: Persistencia local del perfil activo seleccionado (`CU-01`)

- **Opción E1 — Puerto `ActiveProfileStorePort` en `household/application/ports` + adaptador `shared_preferences` en `household/infrastructure` (Elegida):** almacena en el dispositivo únicamente el valor primitivo del `MemberId` activo bajo una clave local dedicada. La vista cruza ese `MemberId` con la lista reactiva `Household.members` (`1:N`) del hogar compartido.
  - *Pros:* cambio instantáneo entre Miembro A y Miembro B (`CU-01.2`), persistencia entre reinicios (`CU-01.1`), cero riesgo de pisar la identidad del otro teléfono ni tocar datos compartidos, y dependencia oficial ultraligera (`shared_preferences`) sustituible en tests por un doble en memoria de 10 líneas.
  - *Contras:* ninguno relevante para un único identificador escalar.
- **Opción E2 — Guardar el perfil activo en memoria o en el registro remoto del hogar:** en memoria incumple `CU-01.1` al cerrar la app; en remoto rompe la operación multi-dispositivo (cambiar de perfil en el Móvil A cambiaría también el perfil del Móvil B).
- **Opción E3 — Base de datos SQLite/Drift local en el Slice 0 solo para `CU-01`:** sobrecoste innecesario antes del Slice 2 (`PH-9`) para persistir una única clave escalar.

| Criterio | E1: Puerto en `application/ports` + `shared_preferences` (Elegida) | E2: Memoria o campo remoto | E3: BD SQL local en Slice 0 |
| --- | :---: | :---: | :---: |
| Persiste al cerrar y reabrir la app (`CU-01.1`) | Sí | No (memoria) / Colisiona entre móviles (remoto) | Sí |
| Cambio instantáneo sin alterar datos del hogar (`CU-01.2`) | **Sí** (solo actualiza clave local) | Frágil | Sí |
| Simplicidad y respeto a `ADR-001` / cero *scope creep* | **Muy alta** | Baja | Media-Baja (adelanta `PH-9`) |

## 3. Decisión

Adoptamos la combinación **Opción A1 + Opción B1 + Opciones C1/D1 + Opción E1**:

1. **Gestión de estado y DI:** **`flutter_riverpod ^2.6.x` manual (fijado en la serie mayor 2.x, sin `riverpod_generator` ni `build_runner`)**, inyectando las implementaciones concretas de `infrastructure` exclusivamente mediante `ProviderScope(overrides: [...])` en la `Raíz de Composición` (`app`) para evitar que agentes de IA mezclen APIs de Riverpod 2.x (`AutoDisposeNotifier`) y 3.x.
2. **Navegación y ergonomía:** **`go_router` manual (sin `go_router_builder`)** sobre un **Shell Material 3 vertical a una mano** con `NavigationBar` inferior de 3 destinos (**Menú Semanal**, **Lista de la Compra**, **Recetas**), selector superior de **Perfil Activo**, banner no intrusivo de estado de sincronización y puerta reactiva hacia el **Selector de Perfil** inicial.
3. **Formularios y tablero `7x4`:** estado efímero inmutable controlado por `AutoDisposeNotifier` para el formulario dinámico de recetas (`CU-02`/`CU-03`) y exploración del tablero semanal mediante selector superior de días (`L`–`D`) sincronizado con lista vertical continua preparada para `PH-3`.
4. **Perfil activo local (`CU-01`):** puerto `ActiveProfileStorePort` en `household/application/ports` implementado en `household/infrastructure` con `shared_preferences` guardando únicamente el `MemberId` activo en ese dispositivo.

### 3.1. Arquitectura reactiva e inyección de dependencias en la Raíz de Composición

```mermaid
flowchart TB
    subgraph Root["Raíz de Composición (app: ProviderScope + GoRouter)"]
        OVERRIDES["Overrides de Puertos en ProviderScope (Producción vs Fakes en Widget Tests)"]
    end

    subgraph Infra["Capa Infrastructure (Prohibida en Presentation)"]
        SYNC_REPO["Adaptadores BD y Sync Remoto (Recetas, Menú, Lista, Estado Red)"]
        PREFS_ADAPTER["SharedPreferencesActiveProfileStore (MemberId local)"]
    end

    subgraph Core["Núcleo Puro Dart 3 (Domain + Application)"]
        PORTS["Puertos abstract interface class en application/ports/ (Repositorios, RecipeUsageQueryPort, ActiveProfileStorePort)"]
        USECASES["Casos de Uso Application (CU-01..CU-10 con orquestación)"]
    end

    subgraph Pres["Capa Presentation por Módulo (Flutter + Material 3 + Riverpod manual)"]
        PORT_PROV["Provider de Puerto (lanza UnimplementedError si no se inyecta en Root)"]
        STREAM_PROV["StreamProvider (Lectura reactiva directa sin UseCase pasamanos)"]
        FORM_NOTIFIER["Notifier y AsyncNotifier (Estado efímero UI y ejecución de comandos)"]
        WIDGETS["ConsumerWidget (4 Vistas, Hojas Inferiores y Banner de Red)"]
    end

    OVERRIDES -.->|"inyecta instancias concretas"| PORT_PROV
    OVERRIDES -.->|"instancia"| SYNC_REPO
    OVERRIDES -.->|"instancia"| PREFS_ADAPTER
    SYNC_REPO -->|"implementa"| PORTS
    PREFS_ADAPTER -->|"implementa"| PORTS
    PORT_PROV -->|"expone contrato"| PORTS
    STREAM_PROV -->|"observa Stream"| PORT_PROV
    FORM_NOTIFIER -->|"invoca comandos"| USECASES
    USECASES -->|"orquesta"| PORTS
    WIDGETS -->|"ref.watch"| STREAM_PROV
    WIDGETS -->|"ref.watch y ref.read"| FORM_NOTIFIER
```

**Reglas operativas de Riverpod y DI para proteger el DAG de `ADR-001`:**

1. **Prohibición total de `infrastructure` en `presentation`:** cada módulo expone sus proveedores de puerto tipados contra las interfaces `abstract interface class` de `application/ports/` con cuerpo `(ref) => throw UnimplementedError(...)`. Solo `app` importa los adaptadores de `infrastructure` para rellenar `overrides` al arrancar (y `test/` para inyectar dobles en memoria).
2. **Lecturas reactivas directas vs. comandos de negocio:**
   - Las vistas se suscriben mediante `StreamProvider` directamente a los flujos de lectura de los puertos (`watchHousehold`, `watchRecipes`, `watchActiveMenu`, `watchShoppingList`, `watchSyncStatus`), cumpliendo la regla anti-*boilerplate* de `ADR-001`.
   - Toda mutación o regla con invariantes/orquestación (`CU-02` a `CU-10`) pasa por entidades de `domain` o casos de uso de `application`, invocados desde métodos explícitos en un `Notifier`/`AsyncNotifier` de la vista.
3. **Aislamiento entre carriles paralelos de UI:** el ensamblaje de `GoRouter` y el `Scaffold` exterior con `NavigationBar` viven en `app`, de modo que `household/presentation`, `recipes/presentation`, `weekly_menu/presentation` y `shopping_list/presentation` nunca se importan entre sí y pueden desarrollarse en *worktrees* paralelos sin conflictos.

### 3.2. Mapa de navegación, ergonomía a una mano y feedback de sincronización

```mermaid
flowchart TD
    START(["Arranque de la App"]) --> GUARD{"¿Existe MemberId válido en ActiveProfileStorePort?"}

    GUARD -->|"No (Primer uso CU-01.1)"| V1["Vista 1: Selector de Perfil del Hogar (/profile-select)"]
    V1 -->|"Toque en Miembro (guarda MemberId local)"| SHELL

    GUARD -->|"Sí (Perfil recordado)"| SHELL["Shell Principal Material 3 (Portrait, 1 mano)"]

    subgraph ShellUI["Estructura Común del Shell Principal"]
        TOPBAR["Barra Superior: Chip de Perfil Activo + Banner no intrusivo de Estado de Red/Sync"]
        TAB_MENU["Destino 1 NavigationBar: Vista 3 Tablero Semanal (/menu)"]
        TAB_SHOP["Destino 2 NavigationBar: Vista 4 Lista de la Compra (/shopping-list)"]
        TAB_REC["Destino 3 NavigationBar: Vista 2 Catálogo de Recetas (/recipes)"]
    end

    SHELL --> TOPBAR
    SHELL --> TAB_MENU
    SHELL --> TAB_SHOP
    SHELL --> TAB_REC

    TOPBAR -->|"Toque en Chip de Perfil"| SHEET_PROF["Hoja Inferior: Cambio Rápido de Perfil (CU-01.2)"]

    TAB_MENU -->|"Botón + en Hueco"| SHEET_ASSIGN["Hoja Inferior: Selector de Plato + Multiplicador (0,5x, 1x, 2x) + Miembros 1..N (CU-04)"]
    TAB_MENU -->|"Acción Generar / Regenerar lista (CU-06)"| TAB_SHOP
    TAB_MENU -->|"Acción Nuevo menú"| DIALOG_NEW["Diálogo de Confirmación Obligatoria: Nuevo Menú y Limpieza de Comprados (CU-09.1, CU-09.2)"]

    TAB_SHOP -->|"Campo rápido superior (CU-07)"| TAB_SHOP
    TAB_SHOP -->|"Toque en ítem (tachar/desmarcar CU-08)"| TAB_SHOP
    TAB_SHOP -->|"Editar cantidad en ítem de menú pendiente numérico"| SHEET_QTY["Hoja Inferior: Ajuste Manual de Cantidad y Unidad Métrica Compatible (CU-10)"]

    TAB_REC -->|"FAB Nueva receta"| FORM_NEW["Pantalla Formulario de Receta: Alta (CU-02)"]
    TAB_REC -->|"Toque en receta"| REC_DETAIL["Pantalla Detalle de Receta (consulta y verificación RecipeUsageQueryPort)"]
    REC_DETAIL -->|"Editar (habilitado solo si libre CU-03.1)"| FORM_EDIT["Pantalla Formulario de Receta: Edición (CU-03.1)"]
    REC_DETAIL -->|"Eliminar (habilitado solo si libre CU-03.2)"| DIALOG_DEL["Diálogo de Confirmación: Eliminar Receta (CU-03.2)"]
```

| Ruta / Superficie | Vista de `slice-0-definition.md` | Casos de uso cubiertos | Decisiones de ergonomía táctil a una mano (`>= 48x48 dp`) |
| --- | --- | --- | --- |
| **`/profile-select`** | **Vista 1:** Selector de Perfil del Hogar | `CU-01.1` | Tarjetas amplias centradas verticalmente para elegir perfil con un toque sin teclado ni login. |
| **Hoja cambio de perfil** | Extensión rápida de **Vista 1** desde `AppBar` | `CU-01.2` | Chip visible en `AppBar` con nombre/inicial del miembro activo; abre `ModalBottomSheet` en zona del pulgar. |
| **`/menu`** *(pestaña inicial)* | **Vista 3:** Tablero Semanal (`7x4`) | `CU-04`, `CU-05`, `CU-06`, `CU-09` | Selector de día `L`–`D` anclado; botón `+` en cada hueco abre hoja inferior; CTA primario `"Generar lista"` accesible al pulgar; `"Nuevo menú"` separado en acción secundaria con diálogo de confirmación obligatoria (`CU-09.1`). |
| **`/shopping-list`** | **Vista 4:** Lista de la Compra Única | `CU-07`, `CU-08`, `CU-10` | Campo superior fijo para añadir ítems libres en un toque (`Enter`/botón `+`); filas altas para tachar en movimiento sin falsos toques; sección *Pendientes* arriba y *Comprados* debajo; botón específico de ajuste de cantidad (`CU-10`) solo en pendientes numéricos de menú. |
| **`/recipes`**, **`/recipes/new`**, **`/recipes/:id`**, **`/recipes/:id/edit`** | **Vista 2:** Catálogo, Detalle y Formulario de Recetas | `CU-02`, `CU-03` | `FloatingActionButton` inferior derecho para crear receta; rutas direccionables por `RecipeId` tipado; bloqueo visual explícito cuando la receta está en uso (`CU-03.3`). |
| **Banner global de sincronización** | Transversal en el Shell principal | Sección 5 de `slice-0-definition.md` | Franja compacta no bloqueante bajo el `AppBar` que aparece únicamente cuando no hay red o existen cambios pendientes/fallidos de sincronizar (`ADR-004`, `ADR-009`), evitando fallos silenciosos durante la compra. |

### 3.3. Diseño de estado efímero de formularios y preparación del Tablero Semanal para PH-3

#### Ciclo de estado del detalle y formulario dinámico de receta (`CU-02`, `CU-03`)

```mermaid
stateDiagram-v2
    state "Detalle de Receta (observa RecipeUsageQueryPort)" as Detalle
    state "Bloqueada por Menú Activo (CU-03.3 — edición y borrado deshabilitados + aviso visible)" as Bloqueada
    state "Receta Libre (CU-03.1 y CU-03.2 habilitados)" as Libre
    state "Borrador en Edición (RecipeFormDraftState)" as Borrador
    state "Fila con Unidad Numérica (campo cantidad visible y positivo obligatorio)" as FilaNumerica
    state "Fila con Unidad al gusto (CU-02.4 — limpia texto y oculta/deshabilita cantidad)" as FilaAlGusto
    state "Error de Validación (CU-02.2 y CU-02.3 — conserva entrada e indica campo)" as ErrorValidacion
    state "Persistiendo en Catálogo Compartido" as Guardando

    [*] --> Detalle : Consulta receta existente
    [*] --> Borrador : Alta de nueva receta CU-02

    Detalle --> Bloqueada : Asignada en al menos 1 hueco
    Detalle --> Libre : Sin huecos en menú activo
    Bloqueada --> Libre : Se retira del menú CU-05.2
    Libre --> Borrador : Pulsa Editar CU-03.1

    state Borrador {
        [*] --> FilaNumerica : Unidad inicial numérica
        FilaNumerica --> FilaAlGusto : Selecciona unidad al gusto
        FilaAlGusto --> FilaNumerica : Selecciona unidad numérica
    }

    Borrador --> ErrorValidacion : Guardar incompleto o cantidad no positiva
    ErrorValidacion --> Borrador : Usuario corrige sin perder texto escrito
    Borrador --> Guardando : Validación de dominio superada
    Guardando --> [*] : Catálogo actualizado
    Guardando --> ErrorValidacion : Bloqueo concurrente o fallo reportado ADR-009
```

1. **Filas dinámicas e invariante de `"al gusto"` (`CU-02.4`):**
   - `RecipeFormNotifier` mantiene una lista inmutable de `IngredientRowDraft(localRowId, name, unit, quantityText, error)` e inicia una receta nueva con una primera fila lista para escribir.
   - Al seleccionar `CanonicalUnit.toTaste` (`"al gusto"`), el `Notifier` ejecuta de forma atómica `quantityText: ''` y limpia cualquier error numérico previo; el widget de fila oculta el `TextField` numérico (sustituyéndolo por una etiqueta pasiva `"Sin cantidad"` para mantener la alineación visual sin permitir entrada de números).
2. **Preservación de datos ante errores (`CU-02.2`, `CU-02.3`) y bloqueo reactivo (`CU-03.3`):**
   - Ningún error de validación ni de red cierra el formulario ni resetea los campos escritos por el usuario.
   - `RecipeDetailScreen` observa de forma reactiva `isRecipeInActiveMenuProvider(recipeId)` (alimentado por `RecipeUsageQueryPort`). Si devuelve `true`, los botones *Editar* y *Eliminar* quedan deshabilitados y se renderiza un banner informativo fijo indicando que primero debe retirarse la receta del menú semanal activo.
3. **Ajuste manual de despensa en hoja inferior (`CU-10`):**
   - Solo los `MenuShoppingItem` en estado `pending` cuya unidad no sea `"al gusto"` exponen acción de editar cantidad (`CU-10.3`).
   - La hoja inferior precarga el valor actual y restringe el selector de unidad exclusivamente a su familia compatible (`gramos ↔ kilos`, `mililitros ↔ litros`, o unidad fija para `unidades` y `cucharadas`), validando `> 0` (`CU-10.2`) con la aritmética decimal exacta de `domain` (`ADR-002`).
4. **Composición limpia del Tablero Semanal (`Vista 3`) sin adelantar `PH-3`:**
   - Cada uno de los 28 huecos se encapsula en un widget presentacional simple `MealSlotCard` que recibe por parámetros el `MealSlot`, sus asignaciones apiladas resueltas (`PH-10`) y los callbacks `onAddDishTap` / `onRemoveAssignment`.
   - En el Slice 0 la asignación ocurre exclusivamente por toque abriendo `DishAssignmentBottomSheet` (con listado simple de recetas del catálogo, `SegmentedButton` de multiplicador `0,5x | 1x | 2x` con `1x` preseleccionado, y `FilterChip` multi-selección de los miembros `1:N` del hogar con **todos seleccionados por defecto** = plato compartido y mínimo 1 miembro obligatorio). En `MealSlotCard`, si están seleccionados todos los miembros del hogar se muestra como compartido; si es un subconjunto, se enseñan sus etiquetas.
   - **Guardrail estricto del Slice 0:** no se añaden buscadores/filtros de recetas, indicadores extra no pedidos, rutas anticipadas (`/invite`, `/pantry-review`) ni widgets de *drag-and-drop* o `DraggableScrollableSheet`; la modularidad de `MealSlotCard` basta para incorporar `PH-3` limpiamente en el Slice 1.

### 3.4. Persistencia local del perfil activo seleccionado (`CU-01`)

Para cumplir `CU-01` respetando `ADR-001` y la cardinalidad `1:N` del hogar:

1. **Contrato en `household/application/ports`:**
   - Se define `abstract interface class ActiveProfileStorePort` con operaciones asíncronas mínimas sobre `MemberId`: `readActiveMemberId()`, `writeActiveMemberId(MemberId id)` y `clearActiveMemberId()`.
2. **Adaptador en `household/infrastructure`:**
   - `SharedPreferencesActiveProfileStore` implementa el puerto usando el paquete oficial `shared_preferences`, persistiendo únicamente el identificador string (`mise_and_batch.active_member_id`) en el almacenamiento local de preferencias de Android (y `NSUserDefaults` cuando se habilite iOS).
3. **Resolución segura frente al hogar `1:N`:**
   - Un `AsyncNotifier` de perfil activo combina el `MemberId?` local con los miembros vigentes de `Household` (`1:N`). Si aún no hay `MemberId` guardado o si el ID guardado no pertenece a los miembros actuales del hogar, el estado efectivo es *"sin perfil seleccionado"* y `go_router` muestra la **Vista 1**.
   - Al alternar de Miembro A a Miembro B desde el selector rápido superior (`CU-01.2`), solo muta la clave local y el proveedor del miembro activo: la transición es inmediata, funciona incluso sin red y jamás borra ni altera recetas, asignaciones del menú ni líneas de la lista de la compra.

### 3.5. Límites de esta decisión (qué NO se decide en este ADR)

- **SDK concreto de base de datos remota y protocolo de sync:** corresponde a `ADR-003` y `ADR-004` (este ADR solo exige que sus adaptadores expongan `Stream` en Dart e informen del estado de conectividad/sincronización a través de puertos).
- **Credenciales de *dogfooding* y validación criptográfica de *Magic Links* (`PH-7`):** corresponde a `ADR-006`.
- **Estructura de clases de fallo (`sealed class`) y mapeo uniforme de mensajes de error/logs:** corresponde a `ADR-009`.
- **Convenciones de tests BDD ejecutables y *linters* arquitectónicos de imports:** corresponde a `ADR-007`.
- **Árbol físico exacto de carpetas y nombres de paquetes en `lib/` y `test/`:** corresponde a `ADR-010`.

## 4. Consecuencias

- **Positivas:**
  - **Velocidad máxima para desarrollo paralelo humano + IA:** cero pasos de `build_runner`, fronteras claras por vista y un patrón único y predecible (`StreamProvider` para lecturas, `Notifier` para formularios/comandos, `ProviderScope` para DI).
  - **Testabilidad *headless* instantánea:** las 4 vistas, sus hojas inferiores y el flujo completo de `CU-01` a `CU-10` pueden probarse con `flutter test` en milisegundos sustituyendo puertos en `ProviderScope(overrides: [...])` sin tocar red, emulador Android ni almacenamiento real.
  - **Ergonomía real de supermercado y cocina:** destinos principales en la zona inferior del pulgar, acciones frecuentes a un toque y protecciones explícitas frente a toques accidentales (`CU-09.1`, `CU-03.3`).
  - **Evolución sin reescrituras hacia Slices 1–3:** `go_router` deja lista la recepción de *Magic Links* (`PH-7`) y la composición vertical de `MealSlotCard` deja preparado el terreno para el *Bottom Drawer* con *drag-and-drop* (`PH-3`).
- **Negativas / riesgos asumidos:**
  - Declarar proveedores de Riverpod y rutas de `go_router` sin generadores exige mantener manualmente la firma de tipos y constantes de ruta.
  - Existe el riesgo habitual en aplicaciones reactivas de que un agente de IA coloque lógica de consolidación o validaciones de negocio dentro de un `Notifier` de presentación en vez de delegar en `domain`/`application`.
- **Mitigación:**
  - Con solo 4 vistas en el Slice 0, una clase centralizada de constantes/constructores de ruta en `app` ocupa menos de 50 líneas y ofrece tipado explícito sin magia de *codegen*.
  - `ADR-007` y `ADR-010` fijarán revisiones y tests BDD directamente contra `domain`/`application` (que fallarían o quedarían huérfanos si una regla viviera en un widget o `Notifier`), además de verificar automáticamente que `presentation` no importe `infrastructure`.

## 5. Impacto en Slices 1–4

La arquitectura de presentación y navegación acompaña sin reescrituras la hoja de ruta definida en [vertical-slices-plan.md](../product/vertical-slices-plan.md):

| Slice | Nuevas capacidades de producto | Cómo absorbe el cambio la arquitectura de `ADR-005` |
| --- | --- | --- |
| **Slice 1** | Horizonte flexible (7/14 días), revelación gradual en receta, diccionario `PH-2`, *Bottom Drawer* + *drag-and-drop* `PH-3`, repetir en días `PH-4` y Revisión de Despensa. | `RecipeFormDraftState` añade sección colapsable opcional y sugerencias reactivas desde el puerto de diccionario (`PH-2`); `WeeklyMenuBoardScreen` añade `DraggableScrollableSheet` y `DragTarget<Recipe>` sobre `MealSlotCard` (`PH-3`); `go_router` suma la ruta intermedia `/shopping-list/pantry-review`. |
| **Slice 2** | *Offline-First* integral `PH-9`, propagación de edición/borrado `PH-1`, recálculo diferencial `PH-5` y diagnósticos accionables de unidades. | El cambio a persistencia local `PH-9` ocurre detrás de los mismos `Provider` de puerto en `app`; el bloqueo rígido `CU-03.3` en `RecipeDetailScreen` se sustituye por el diálogo de propagación `PH-1`; los diagnósticos en Vista 4 navegan directamente a `/recipes/:id/edit` vía `go_router`. |
| **Slice 3** | *Magic Links* `PH-7` + *Share Sheet*, escenario de descubrimiento, avisos `PH-8`, embudo de activación y botón de *Friction Log*. | `go_router` incorpora la ruta profunda `/invite/:token` conectada a *App Links* / *Universal Links* (`PH-7`) y abre `/menu` o `/shopping-list` al tocar notificaciones `PH-8`; el Shell añade el acceso rápido de reporte de fricciones sin alterar los 3 destinos principales. |
| **Slice 4** | *Drop-off analytics* detallado y escala a 10–100 hogares. | Un `NavigatorObserver` en `GoRouter` y eventos discretos en los `Notifier` de formulario y tablero capturan puntos exactos de abandono manteniendo `domain` libre de SDKs de analítica. |

## 6. Criterios de verificación

El cumplimiento de este ADR se verificará en `docs/slice-0/tech-spec.md` (`T0.11`), en el *scaffolding* (`T0.12`) y en la integración de los Hitos `0.1`, `0.2` y `0.3`:

1. **Dependencias limpias y cero *codegen* en presentación:** `pubspec.yaml` fija `flutter_riverpod: ^2.6.1` (serie 2.x), `go_router` y `shared_preferences` sin `riverpod_generator` ni `go_router_builder`; ningún archivo bajo `**/presentation/**` importa rutas de `**/infrastructure/**` ni contiene directivas `part '*.g.dart'`.
2. **Pruebas de widgets aisladas con `ProviderScope`:** cada una de las 4 vistas cuenta con *Widget Tests* ejecutables con `flutter test` en Linux que inyectan dobles en memoria mediante `ProviderScope(overrides: [...])`, sin red ni emulador.
3. **Verificación completa de `CU-01`:** un test verifica que sin `MemberId` previo en `ActiveProfileStorePort` la app aterriza en `/profile-select`, que tras elegir perfil persiste la selección al reiniciar y que alternar entre Miembro A y Miembro B desde el selector superior conserva intactos el catálogo, el menú y la lista.
4. **Invariantes interactivos en formularios y acciones destructivas:** *Widget Tests* comprueban que elegir `"al gusto"` limpia e impide editar la cantidad numérica (`CU-02.4`), que un error de validación conserva los textos introducidos (`CU-02.2`, `CU-02.3`), que una receta en uso muestra aviso y deshabilita edición/borrado (`CU-03.3`), que `"Nuevo menú"` exige confirmación explícita (`CU-09.1`) y que `CU-10` solo permite editar ítems pendientes numéricos de menú en unidades métricas compatibles.
5. **Ergonomía vertical y estado de conexión honesto:** el Shell renderiza `NavigationBar` inferior de Material 3 con los 3 destinos principales, objetivos interactivos mínimos de `48x48 dp` y muestra el indicador no bloqueante cuando el flujo de estado de sincronización reporta desconexión o cambios pendientes.
