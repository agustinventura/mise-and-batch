# ADR-004: Sincronización en tiempo real, concurrencia y camino a offline-first

- **Estado:** Aprobado
- **Fecha:** 2026-12-24
- **Tarea relacionada:** `T0.4` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con puente técnico directo al Slice 2 `PH-9` e impacto en Slices 3–4)

## 1. Contexto

Sobre la base establecida por [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) (*Thick Client* hexagonal con dominio puro en local), [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) (cliente móvil en Flutter y Dart 3 para Android `.apk`) y [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md) (persistencia relacional en **Supabase / PostgreSQL** con 7 tablas normalizadas estrictas para el Slice 0, claves `UUID`, `household_id` transversal y 4 funciones RPC transaccionales), debemos definir cómo se mantienen sincronizados los dos móviles del hogar en el **Slice 0** y cómo esa misma base habilita sin reescritura la operación ***Offline-First* integral (`PH-9`)** en el **Slice 2**.

De acuerdo con [slice-0-definition.md](../product/slice-0-definition.md) (sección 5 y `CU-04` a `CU-10`) y [vertical-slices-plan.md](../product/vertical-slices-plan.md) (sección 3.3), la solución debe resolver cinco tensiones concretas:

1. **Visibilidad compartida casi inmediata en casa y en el supermercado:** cuando un miembro crea una receta, apila un plato en el tablero, añade un ítem libre (`PH-6`) o tacha un producto (`CU-08`), el cambio debe aparecer automáticamente en el teléfono del otro miembro en pocos segundos, sin recargar ni reabrir la app.
2. **Escrituras simultáneas sin pérdida de cambios:** el tachado concurrente de productos distintos (`CU-08.2`) y el apilado simultáneo de platos en un mismo hueco (`CU-04.2`) no pueden sufrir colisiones de tipo *"el último en guardar sobrescribe toda la lista o todo el menú"*.
3. **Coherencia ante operaciones multi-fila:** regenerar los ítems pendientes del menú (`CU-06.5`) o abrir un "Nuevo menú" limpiando comprados (`CU-09.2`) no debe dejar al otro dispositivo en estados intermedios incoherentes ni destruir un tachado recién confirmado en el supermercado.
4. **Degradación honesta ante falta de cobertura (límite explícito del Slice 0):** en el Slice 0 no se construye persistencia *offline* de mutaciones, pero está prohibido simular guardados optimistas que puedan perderse en silencio al cerrar la app sin red; el usuario debe percibir con claridad cuándo no hay conexión o cuándo una acción no pudo confirmarse.
5. **Transición limpia y aditiva hacia `PH-9` (Slice 2):** introducir operación local completa sin conexión en el Slice 2 (con prevalencia de los productos marcados como comprados) no debe obligar a cambiar casos de uso, entidades, puertos de `domain` ni vistas de `presentation`.

## 2. Opciones evaluadas

### Opción A1: Estrategia evolutiva en 2 etapas detrás de puertos hexagonales (Elegida)

- **Etapa 1 — Slice 0 (Online-First reactivo con degradación honesta):** los adaptadores de `infrastructure/` mantienen suscripciones WebSocket activas mediante **Supabase Realtime (`Postgres Changes`)** filtradas por `household_id`, emitiendo `Stream` de entidades de `domain`, y ejecutan las escrituras mediante mutaciones SQL granulares por fila (`INSERT` / `UPDATE` / `DELETE` por `id` UUID) o las funciones RPC atómicas de [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md). Un puerto de estado de conexión expone a la UI la disponibilidad real del canal y evita falsos positivos sin red.
- **Etapa 2 — Slice 2 (`PH-9`, Local-First sobre el mismo contrato):** se incorpora **SQLite local en el dispositivo mediante `Drift`** como fuente inmediata de lecturas (`Stream` reactivos locales) y escrituras instantáneas sin red, sincronizado en segundo plano con el mismo PostgreSQL de Supabase mediante **`PowerSync`** (conector Postgres WAL ↔ SQLite para Flutter) o una **cola *outbox* transaccional sobre `Drift` + PostgREST/RPC**, sustituyendo exclusivamente los adaptadores en `infrastructure/`.
- **Pros:**
  - Cumple al 100 % el alcance del *Walking Skeleton* sin adelantar infraestructura del Slice 2 (*cero scope creep*).
  - Ofrece propagación en `< 1–2 s` con red disponible y elimina por diseño las sobrescrituras de lista o tablero en concurrencia.
  - Mantiene intactas las capas `domain`, `application` y `presentation` al pasar del Slice 0 al Slice 2.
- **Contras:**
  - Durante las dos compras de *dogfooding* del Slice 0, si un pasillo del supermercado pierde por completo la cobertura de datos, el usuario verá el aviso de sin conexión y deberá esperar a recuperar señal para confirmar el tachado (limitación asumida en [slice-0-definition.md](../product/slice-0-definition.md) sección 5 y registrable en `docs/slice-0/friction-log.md`).

### Opción A2: Infraestructura Offline-First completa (SQLite/Drift + PowerSync o cola outbox/CRDT) desde el Slice 0

Desplegar ya en el Hito 0.1 la base de datos SQLite local en ambos móviles, las migraciones locales del cliente, la cola persistente de comandos diferidos y el motor de reconciliación bidireccional contra PostgreSQL.

- **Pros:**
  - Tolerancia total a cortes prolongados de cobertura desde la primera prueba en supermercado y latencia cero de lectura/escritura local desde el día 1.
- **Contras:**
  - **Rompe la secuenciación de reducción de riesgo de [vertical-slices-plan.md](../product/vertical-slices-plan.md):** introduce la mayor complejidad técnica del Slice 2 (doble esquema Postgres + SQLite, sincronización inicial, resolución de conflictos diferidos entre regeneración de menú y tachados offline, diagnóstico de colas atascadas) antes de haber validado si el bucle funcional básico sustituye a WhatsApp y al papel en casa.
  - Penaliza la velocidad de iteración con agentes de IA en los Hitos 0.1–0.3 al duplicar artefactos de infraestructura en cada cambio.

### Opción A3: Polling periódico HTTP (PostgREST cada N segundos) sin canal en tiempo real

Prescindir de WebSockets/Realtime en el Slice 0 y refrescar periódicamente las tablas del hogar mediante peticiones HTTP `GET` temporizadas (además de refrescar tras cada acción local).

- **Pros:**
  - Implementación muy simple basada solo en peticiones REST sin estado y sin gestionar reconexiones de canal WebSocket.
- **Contras:**
  - **Degrada la compra compartida simultánea (`CU-08.2`):** con intervalos conservadores (`10–30 s`), ambos miembros ven desactualizada la cesta del otro mientras recorren pasillos distintos (riesgo directo de coger el mismo producto dos veces); con intervalos agresivos (`1–2 s`), desperdicia batería, datos móviles y cuota de peticiones del backend sin igualar la inmediatez de eventos *push*.

### Matriz comparativa

| Criterio | A1: 2 etapas — Realtime hoy + Drift/Sync en Slice 2 (Elegida) | A2: Offline-First completo desde Slice 0 | A3: Polling HTTP periódico |
| --- | :---: | :---: | :---: |
| Velocidad de entrega del Slice 0 (*dogfooding*) | **Alta** | Baja (adelanta Slice 2) | **Alta** |
| Experiencia en compra simultánea con red (`CU-08.2`) | **Excelente (`< 1–2 s` vía WebSocket)** | **Excelente** | Deficiente (retardo o alto consumo) |
| Respeto a la frontera funcional del Slice 0 | **Estricto (degradación honesta)** | Incumple (introduce `PH-9` prematuro) | Parcial (incumple fluidez sección 5) |
| Coste de transición a `PH-9` en Slice 2 | **Bajo (aditivo solo en `infrastructure/`)** | Ya pagado por adelantado con alto riesgo | Medio (rehacer flujo reactivo + local) |
| Complejidad operativa y de depuración en Hitos 0.1–0.3 | **Baja** | Alta (doble BD + colas desde día 1) | **Muy baja** |

## 3. Decisión

Adoptamos la **Opción A1**: implementar en el **Slice 0** una sincronización **Online-First reactiva basada en Supabase Realtime (`Postgres Changes`), mutaciones granulares por fila / RPCs transaccionales y degradación honesta de conectividad**, diseñada detrás de contratos de puertos en `application/ports/` que permiten inyectar **SQLite local (`Drift`) + motor de sincronización (`PowerSync` o cola *outbox*)** en el **Slice 2 (`PH-9`)** sin modificar el núcleo ni la interfaz.

### 3.1. Contratos de puertos en `application/ports/`: Streams de instantáneas y comandos orientados a intención

Para que ni `application` ni `presentation` sepan si los datos provienen de red en vivo (Slice 0) o de SQLite local (Slice 2), todos los puertos de repositorio siguen tres reglas:

1. **Lecturas reactivas mediante `Stream<T>` de instantáneas completas de dominio (sin errores en `onError`):** métodos como `watchRecipes(HouseholdId)`, `watchActiveWeeklyMenu(HouseholdId)` y `watchShoppingList(HouseholdId)` emiten colecciones o agregados inmutables de `domain` ya ensamblados (primero la carga inicial y después cada actualización). Para que una caída de red en el supermercado **no** oculte la última instantánea válida en pantalla (`AsyncError` en Riverpod), estos `Stream<T>` nunca emiten excepciones del SDK ni `Result`: cualquier incidencia del canal se canaliza exclusivamente por `SyncStatusPort` y se registra en `DiagnosticLogger` ([ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)).
2. **Comandos granulares por intención de negocio devolviendo `Result`:** los puertos exponen acciones atómicas alineadas con los casos de uso (`addFreeItem`, `deleteFreeItem`, `setItemPurchased`, `adjustPendingMenuItemQuantity`, `replacePendingMenuItems`, `addDishAssignment`, `removeDishAssignment`, `resetActiveMenuAndClearPurchased`) que devuelven `Future<Result<T, ...>>` ([ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)), nunca un `saveShoppingList(fullList)` que sobrescriba el trabajo concurrente del otro móvil.
3. **Puerto explícito de estado de sincronización (`SyncStatusPort` en `shared/application/ports/`):** expone un `Stream<SyncConnectionState>` con valores puros (`connected`, `reconnecting`, `offline`) para que la UI muestre el estado real de conectividad sin acoplarse a `supabase_flutter`.

### 3.2. Protocolo de suscripción y recomposición en Slice 0

Cada dispositivo abre un canal de **Supabase Realtime (`Postgres Changes`)** filtrado por `household_id=eq.<id>` sobre las tablas activas del hogar:

- **Tablas de grano por fila (`shopping_list_items`, `members`) y `REPLICA IDENTITY FULL`:** el adaptador carga la instantánea inicial (`SELECT` filtrado por `household_id`) indexada en memoria por su clave primaria `id` (`UUID`) y aplica los eventos `INSERT`, `UPDATE` y `DELETE` entrantes sobre ese mapa antes de emitir al `Stream`. **Requisito obligatorio con RLS activo ([ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md), [ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)):** con `REPLICA IDENTITY DEFAULT` el registro `old` de un `DELETE` no contiene `household_id` y Supabase Realtime descartaría silenciosamente el evento al evaluar RLS y el filtro `household_id=eq.<id>`. Por ello, las tablas con borrado (`recipes`, `recipe_ingredients`, `dish_assignments`, `dish_assignment_members`, `shopping_list_items`) activan **`REPLICA IDENTITY FULL`**, garantizando la entrega fiable de borrados (`CU-05.1`, `CU-07.3`, `CU-06.5`, `CU-09.2`).
- **Agregados maestro-detalle (`recipes` + `recipe_ingredients` y `dish_assignments` + `dish_assignment_members`):** dado que PostgreSQL emite cambios por tabla individual, cualquier notificación sobre `recipes`/`recipe_ingredients` o sobre `dish_assignments`/`dish_assignment_members` del hogar dispara (con un *debounce* breve de `75 ms` para agrupar lotes) una lectura anidada (`select('*, recipe_ingredients(*)')` o `select('*, dish_assignment_members(member_id)')`), garantizando que ni `watchRecipes` ni `watchActiveWeeklyMenu` emitan nunca una receta sin ingredientes ni un plato sin sus miembros asignados.
- **Reconciliación tras operaciones de lote o reconexión:** al completar una llamada RPC multi-fila (`CU-06.5`, `CU-09.2`) y cada vez que el canal WebSocket pasa a estado `SUBSCRIBED` tras una caída, el adaptador ejecuta una lectura completa (*snapshot catch-up*) para asegurar convergencia exacta aunque se hubiera perdido algún evento durante un microcorte.

### 3.3. Resolución de concurrencia y operaciones críticas en Slice 0

#### 1. Tachado simultáneo sin pisarse (`CU-08.2`) y ajuste de cantidades (`CU-10`)

- Marcar o desmarcar un producto ejecuta exclusivamente `UPDATE shopping_list_items SET is_purchased = $1 WHERE id = $2 AND household_id = $3`.
- Cuando Miembro A tacha `"Tomates"` y Miembro B tacha `"Papel higiénico"` al mismo tiempo, PostgreSQL actualiza dos filas independientes sin contención y difunde ambos eventos por Realtime.
- Si ambos tocaran exactamente la **misma** fila en el mismo instante, PostgreSQL serializa los dos `UPDATE` atómicos (*Last-Write-Wins* determinista a nivel de fila con actualización automática de `updated_at`), convergiendo ambos móviles al mismo estado sin corromper el resto de la lista.
- Del mismo modo, ajustar la cantidad de un pendiente del menú (`CU-10.1`) actualiza únicamente `quantity` y `canonical_unit` de esa fila concreta con condición `WHERE id = $1 AND origin = 'menu' AND is_purchased = false`.

#### 2. Apilado concurrente y bloqueo de recetas en el tablero (`CU-04.2`, `CU-05.1`, `CU-03.3`)

- Cada `DishAssignment` recibe su propio `UUID` al crearse y se persiste atómicamente junto con sus `1..N` miembros mediante la RPC `add_dish_assignment_with_members`; retirarla ejecuta `DELETE FROM dish_assignments WHERE id = $1` (limpiando `dish_assignment_members` por `ON DELETE CASCADE`). Dos miembros pueden añadir platos al mismo hueco `"Martes — Desayuno"` en paralelo coexistiendo ambas filas apiladas (`PH-10`).
- Si Miembro A intenta editar o eliminar una receta en el preciso instante en que Miembro B acaba de asignarla al menú activo desde el otro teléfono, la verificación transaccional de `save_recipe_with_ingredients` y la restricción `ON DELETE RESTRICT` de [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md) abortan la operación de Miembro A devolviendo un error de dominio tipado (`RecipeInUseInActiveMenu`, [ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md)).

#### 3. Operaciones compuestas atómicas (`CU-06.5` y `CU-09.2`)

- **Regeneración parcial (`CU-06.5`):** `ConsolidationEngine` consolida en el cliente y el adaptador invoca `rpc('replace_pending_menu_items', ...)`. Al ejecutarse en una sola transacción ACID con filtro estricto `WHERE origin = 'menu' AND is_purchased = false`, si el otro miembro acaba de marcar un ítem del menú como `is_purchased = true` un instante antes en el supermercado, PostgreSQL **no** borra ese ítem ya comprado ni toca ningún ítem `origin = 'free'`.
- **"Nuevo menú" (`CU-09.2`):** invoca `rpc('reset_active_menu_and_clear_purchased', ...)`, vaciando las 28 celdas (`dish_assignments`) y borrando únicamente los `shopping_list_items` con `is_purchased = true` en un único *commit*.

```mermaid
sequenceDiagram
    participant A as Móvil Android A
    participant PG as Supabase PostgreSQL
    participant RT as Supabase Realtime
    participant B as Móvil Android B

    Note over A,B: Compra simultánea en dos pasillos (CU-08.2)
    par Tachado en Móvil A
        A->>PG: UPDATE shopping_list_items SET is_purchased=true WHERE id=uuid_tomate
    and Tachado en Móvil B
        B->>PG: UPDATE shopping_list_items SET is_purchased=true WHERE id=uuid_papel
    end
    PG-->>RT: Eventos WAL independientes para uuid_tomate y uuid_papel
    RT-->>B: Evento UPDATE uuid_tomate (is_purchased=true)
    RT-->>A: Evento UPDATE uuid_papel (is_purchased=true)
    Note over A,B: Ambos teléfonos muestran los 2 productos comprados sin pisarse

    Note over A,B: Regeneración parcial de lista (CU-06.5)
    A->>A: ConsolidationEngine calcula pendientes menu en Dart 3
    A->>PG: RPC replace_pending_menu_items (ACID)
    Note right of PG: Borra solo origin=menu AND is_purchased=false e inserta nuevos pendientes
    PG-->>A: OK transacción confirmada
    PG-->>RT: Eventos de cambio en shopping_list_items
    RT-->>B: Notificación de lote -> refresco consistente de lista
```

### 3.4. Degradación honesta ante falta de red en el Slice 0

Para cumplir la sección 5 de [slice-0-definition.md](../product/slice-0-definition.md) sin introducir aún almacenamiento *offline* en disco:

1. **Prohibición de mutaciones optimistas no confirmadas en el Slice 0:** ninguna acción modifica definitivamente el estado visual como "guardado" antes de recibir confirmación de PostgreSQL; mientras la petición está en vuelo (`timeout` acotado de `6 s`), el control muestra estado de progreso ligero y previene toques duplicados.
2. **Indicador honesto de conexión:** `SyncStatusPort` combina el estado de red del dispositivo con los eventos de ciclo de vida del canal Realtime (`SUBSCRIBED`, `TIMED_OUT`, `CHANNEL_ERROR`, `CLOSED`). Cuando el estado es `offline` o `reconnecting`, la UI muestra una barra de aviso clara indicando que no hay conexión y mantiene accesible en modo consulta la última instantánea cargada en memoria.
3. **Fallo explícito y reintento limpio:** si una escritura expira o falla por pérdida de cobertura, el adaptador traduce la excepción a un fallo tipado de sincronización (`ADR-009`) y la interfaz informa al usuario ofreciendo acción inmediata de **"Reintentar"** sin perder los datos escritos en un formulario abierto (como una receta en edición o el texto de un ítem libre).
4. **Recuperación automática al volver la señal:** el cliente Realtime reconecta automáticamente con *backoff* y, al restablecer `SUBSCRIBED`, fuerza la reconciliación completa (*snapshot catch-up*) actualizando todos los `Stream` activos sin obligar a reiniciar la app.

```mermaid
flowchart TD
    ACT["Usuario ejecuta acción (tachar, asignar plato o guardar receta)"]
    SPIN["UI muestra progreso breve sobre la acción (sin falso guardado)"]
    SEND["Adaptador envía mutación fila UUID o RPC a PostgreSQL (timeout 6 s)"]
    OK{"¿Confirmado por PostgreSQL?"}
    APPLY["Estado confirmado emitido al Stream y difundido por Realtime"]
    ERR["Fallo tipado de red -> Aviso honesto con botón Reintentar (conserva formulario)"]
    NET["Monitor de red y canal WebSocket Realtime"]
    BANNER["Banner visible en UI: Sin conexión o Reconectando"]
    RECON["Canal vuelve a SUBSCRIBED -> Snapshot Catch-up completo"]

    ACT --> SPIN --> SEND --> OK
    OK -->|"Sí"| APPLY
    OK -->|"No (sin cobertura / timeout)"| ERR
    NET -->|"Caída de señal"| BANNER
    BANNER -->|"Recupera cobertura"| RECON --> APPLY
```

### 3.5. Puente técnico concreto hacia Offline-First integral (`PH-9`, Slice 2)

Las decisiones tomadas hoy en [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md) y en este ADR dejan pavimentada la transición del **Slice 2 (`PH-9`)** para que ocurra **íntegramente dentro de `infrastructure/` y `app/`**:

```mermaid
flowchart LR
    subgraph Inmutable["Intacto entre Slice 0 y Slice 2"]
        UI["Presentación (4 Vistas)"]
        APP["Aplicación (Casos de Uso)"]
        PORTS["Puertos Application (application/ports/: Streams + Comandos por intención + UUIDs)"]
        UI --> APP --> PORTS
    end

    subgraph S0["Adaptador infrastructure/ en Slice 0"]
        AD0["Supabase Direct Adapter (PostgREST + RPC + Realtime)"]
    end

    subgraph S2["Adaptador infrastructure/ en Slice 2 (PH-9)"]
        DRIFT["SQLite Local (Drift: lectura y escritura 0 ms sin red)"]
        SYNC["Motor Sync Background (PowerSync o Cola Outbox)"]
        DRIFT <--> SYNC
    end

    PG["Supabase PostgreSQL (7 tablas UUID + household_id + updated_at)"]

    PORTS -.->|"Cableado Slice 0"| AD0
    AD0 <--> PG

    PORTS ==>|"Cableado Slice 2"| DRIFT
    SYNC <--> PG
```

| Pieza preparada desde el Slice 0 | Por qué desbloquea `PH-9` en el Slice 2 sin reescribir nada fuera de `infrastructure/` |
| --- | --- |
| **PKs `UUID` aceptadas desde cliente** (`ADR-003`) | Permite crear recetas, asignaciones de menú e ítems libres en SQLite local estando en modo avión sin colisionar IDs al sincronizar después con PostgreSQL. |
| **Puertos basados en `Stream<T>`** | En el Slice 2, `Drift` emite `Stream` reactivos directamente desde consultas SQLite locales con exactamente la misma firma Dart que los adaptadores Realtime del Slice 0. |
| **Comandos por intención de grano fino** | Cada método del puerto se traduce 1:1 en una transacción local en `Drift` más una entrada tipada en la cola de subida (*upload crud queue* de PowerSync o tabla `outbox_mutations`), aplicando las mismas RPCs y `UPDATE` por fila en servidor. |
| **`household_id` + `updated_at` en las 7 tablas** | Usados ya en Slice 0 para filtrar Realtime/RLS y ordenar inserciones, definen también el criterio de particionado (*Sync Bucket* por `household_id`) y marcas temporales para el Slice 2. |
| **Regla de prevalencia de `is_purchased = true`** | En el Slice 2, al reconciliar operaciones offline concurrentes con un recálculo diferencial (`PH-5`), la cola de subida y las RPCs preservarán siempre `is_purchased = true` frente a actualizaciones pendientes del menú, cumpliendo la regla de negocio de [vertical-slices-plan.md](../product/vertical-slices-plan.md) (sección 3.3). |

- **Opción preferente para el motor de sync del Slice 2 (a ratificar al abrir el Slice 2):** **`PowerSync` + `Drift`** sobre el mismo PostgreSQL de Supabase si su conector gestionado encaja en coste/operación para la escala de 3–100 hogares, manteniendo como **alternativa directa sin proveedor adicional** una **cola `outbox` transaccional en `Drift`** sincronizada contra PostgREST/RPC + descarga incremental por `updated_at` / Realtime.
- **Guardrail estricto del Slice 0 (qué NO se instala ni adelanta hoy):** en el Slice 0 queda prohibido añadir `drift`, `sqlite3_flutter_libs` o `powersync` a `pubspec.yaml` ni implementar colas persistentes de mutaciones offline.

## 4. Consecuencias

- **Positivas:**
  - Resuelve el tachado compartido en tiempo real (`CU-08.2`) y el apilado concurrente (`CU-04.2`) con mínima complejidad técnica para poner el Hito 0.1–0.3 en los dos teléfonos Android en días.
  - Elimina el riesgo más peligroso de una app no *offline-first* (dar por guardado un tachado que luego desaparece en silencio) mediante confirmación explícita y reconciliación completa al reconectar.
  - Protege al 100 % la inversión en pruebas BDD/TDD, dominio, casos de uso e interfaz cuando llegue `PH-9` en el Slice 2.
- **Negativas / riesgos asumidos:**
  - En zonas interiores de supermercado con corte total de cobertura móvil y sin Wi-Fi, la app del Slice 0 quedará en modo lectura con aviso de sin conexión hasta recuperar señal.
  - Las reconexiones frecuentes en cobertura inestable generan lecturas de reconciliación (*snapshot catch-up*) de las tablas del hogar.
- **Mitigación:**
  - Cualquier roce real de cobertura observado durante las 2 semanas de *dogfooding* se documentará en `docs/slice-0/friction-log.md` como insumo empírico directo para el Slice 2.
  - El volumen de datos de un hogar (decenas de recetas, `<= 50–100` asignaciones/ítems de compra) ocupa pocos kilobytes en JSON, por lo que un *snapshot catch-up* al reconectar tarda milisegundos y consume un tráfico despreciable.

## 5. Impacto en Slices 1–4

| Slice | Impacto sobre sincronización y concurrencia |
| --- | --- |
| **Slice 1** | Las acciones rápidas como *"Repetir en días"* (`PH-4`, inserción de varias `DishAssignment` con sus `UUID`) se agrupan en un `INSERT` multi-fila atómico de PostgREST para emitir un único refresco limpio en el otro móvil; el resto del mecanismo Realtime del Slice 0 sigue igual para los 3 hogares piloto. |
| **Slice 2** | **Activación de `PH-9`:** reemplazo de los adaptadores directos de `infrastructure/` por adaptadores locales sobre `Drift` (SQLite) + motor de sincronización en segundo plano, incorporando resolución optimista local inmediata y prevalencia de `is_purchased = true` al converger con `PH-5` y `PH-1`. |
| **Slice 3** | Las suscripciones Realtime y/o la réplica local pasan a autenticarse con el JWT individual de Supabase Auth (`PH-7`, `ADR-006`) bajo políticas `RLS` por `household_id`; se añaden indicadores sutiles de presencia/colaboración en vivo y la lógica en servidor para disparar avisos agrupados tras 15 minutos de inactividad en la edición del menú (`PH-8`). |
| **Slice 4** | Escala de 10 a 100 hogares recurrentes: al estar todas las suscripciones particionadas estrictamente por `household_id` (2–5 dispositivos por hogar), el tráfico de eventos crece de forma lineal y aislada por hogar sin efecto de difusión global (*fan-out*). |

## 6. Criterios de verificación

El cumplimiento de este ADR se comprobará en `docs/slice-0/tech-spec.md` (`T0.11`), en las tareas de infraestructura (`T1.2`, `T2.2`, `T3.2`) y en la validación E2E en dos móviles (`T1.5`, `T2.5`, `T3.5`):

1. **Ausencia de escrituras tipo *blob* en puertos y adaptadores:** revisión de contratos en `application/ports/` e implementaciones en `infrastructure` confirmando que `CU-05`, `CU-07`, `CU-08` y `CU-10` mutan filas individuales por `UUID`, y `CU-02`/`CU-03`, `CU-04`, `CU-06.5` y `CU-09.2` invocan sus respectivas funciones RPC transaccionales.
2. **Prueba automatizada y manual de concurrencia y borrados Realtime con RLS (`CU-08.2`, `CU-04.2`, `CU-05.1`, `CU-07.3`):** disparar en paralelo dos tachados sobre ítems distintos, dos asignaciones sobre el mismo hueco y borrados individuales bajo políticas RLS activas verifica que tanto escrituras como eventos `DELETE` (`REPLICA IDENTITY FULL`) persisten y se propagan a los `Stream<T>` de ambos clientes en pocos segundos sin pérdida.
3. **Verificación de degradación honesta sin red (`T3.2`, `T3.3`, `T3.5`):** con modo avión activado en uno de los teléfonos Android, la UI muestra el estado `offline` de `SyncStatusPort`, cualquier intento de mutación falla explícitamente sin alterar como confirmado el estado previo, y al desactivar el modo avión el canal reconecta y reconcilia automáticamente los cambios realizados entretanto desde el segundo teléfono.
4. **Cero dependencias adelantadas del Slice 2:** `pubspec.yaml` en el Slice 0 no incluye `drift`, `powersync` ni motores SQLite locales.

## Enmienda 2027-01-02 (C3.1)

A raíz del cambio de alcance urgente **`C3.1`** (Variante B, [C3.1.md](../slice-0/tasks/C3.1.md)), `rpc('replace_pending_menu_items', ...)` pasa a evaluar de forma atómica el estado `is_purchased` vigente en servidor al regenerar la lista:

- Si otro miembro acaba de marcar un ítem de menú como comprado **antes** de la regeneración y ese ingrediente **sigue en el menú**, PostgreSQL conserva la fila comprada y omite insertar una copia pendiente duplicada.
- Si el plato que aportaba ese ingrediente ya fue **retirado del menú** (o cambió a una magnitud incompatible), la misma transacción ACID borra tanto pendientes como comprados obsoletos de `origin = 'menu'`, propagando los eventos `DELETE` por Realtime a todos los clientes gracias a `REPLICA IDENTITY FULL`.
- Los ítems `origin = 'free'` nunca se eliminan ni alteran durante la regeneración.
