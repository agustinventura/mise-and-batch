# ADR-009: Manejo de errores, validaciones y diagnóstico mínimo

- **Estado:** Aprobado
- **Fecha:** 2026-12-24
- **Tarea relacionada:** `T0.8` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto transversal en Slices 1–4)

## 1. Contexto

Con [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) y [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) aprobados, **Mise and Batch** se construye como un **Cliente Móvil con Dominio Local (*Thick Client*)** en **Flutter y Dart 3** (sin `build_runner` en el núcleo), estructurado mediante **Arquitectura Hexagonal pragmática** en cinco módulos acíclicos (`shared`, `household`, `recipes`, `weekly_menu`, `shopping_list`).

Antes de congelar los contratos en `docs/slice-0/tech-spec.md` (`T0.11`) y abrir los carriles paralelos de implementación (`infrastructure/` frente a `presentation/`), necesitamos estandarizar **cómo se representan, propagan, presentan y diagnostican los fallos** bajo cuatro condicionantes del **Slice 0** ([slice-0-definition.md](../product/slice-0-definition.md)):

1. **Desarrollo paralelo asistido con IA sin *checked exceptions*:** Dart no declara en las firmas qué excepciones lanza una función. Si las validaciones de dominio o los repositorios comunicaran fallos mediante `throw`, un agente trabajando de forma aislada en `presentation/` omitiría fácilmente bloques `try-catch`, provocando cierres inesperados o errores silenciosos.
2. **Pureza estricta de capas (`ADR-001`):** `domain` y `application` no pueden contener textos acoplados a controles de interfaz ni dejar escapar excepciones crudas del SDK externo de persistencia/sincronización (`ADR-003`, `ADR-004`).
3. **Compra real en supermercado y degradación honesta:** la arquitectura *offline-first* integral (`PH-9`) llega en el Slice 2 ([vertical-slices-plan.md](../product/vertical-slices-plan.md)). En el Slice 0, si cae la cobertura móvil dentro del supermercado, la aplicación tiene prohibido simular un guardado exitoso falso o fallar en silencio (sección 5 de [slice-0-definition.md](../product/slice-0-definition.md)).
4. **Diagnóstico técnico en dos móviles Android sin *scope creep*:** durante las dos semanas reales de *dogfooding* necesitamos poder inspeccionar errores técnicos reproducibles en dispositivo, pero respetando la frontera negativa del Slice 0: **cero telemetría automatizada de producto y cero plataformas externas de *crash reporting*** hasta el Slice 3.

## 2. Opciones evaluadas

Evaluamos dos dimensiones complementarias: el **mecanismo de propagación de errores entre capas** y el **alcance del diagnóstico técnico** durante el *dogfooding*.

### 2.1. Dimensión A: Representación y propagación de errores entre capas

#### Opción A1: Tipo Result ligero propio en shared/domain y jerarquías sealed class en Dart 3

Definir en `shared/domain` un tipo mínimo `Result<T, E>` (~25 líneas: `Success<T, E>` y `Failure<T, E>`) sin dependencias externas ni generación de código, combinado con jerarquías cerradas `sealed class` para errores esperados de negocio e infraestructura. El compilador de Dart 3 obliga a resolver todos los casos mediante *pattern matching* exhaustivo (`switch`), reservando las excepciones (`throw` / `AssertionError`) exclusivamente para defectos de programación (*bugs*).

- **Pros:** contratos explícitos y autodescriptivos en firmas congeladas; verificación exhaustiva en compilación; 100 % Dart 3 puro sin librerías externas en `domain` ni `build_runner`; ideal para paralelizar `infrastructure/` y `presentation/` con agentes de IA.
- **Contras:** añade un envoltorio ligero (`Success` / `Failure`) al retornar y consumir operaciones falibles.

#### Opción A2: Excepciones lanzadas (throw / try-catch) a través de todas las capas

Las entidades, casos de uso y repositorios lanzan excepciones ante validaciones fallidas o errores de red, confiando en que la capa superior las capture con `try / on ... catch`.

- **Pros:** estilo imperativo directo sin envolver el tipo de retorno en el camino feliz.
- **Contras:** invisibles en las firmas de Dart; propensas a fallos silenciosos, pantallas rojas/grises o fugas de excepciones del SDK BaaS cuando agentes de IA editan vistas en paralelo; se pierde la comprobación exhaustiva del compilador al añadir un nuevo motivo de rechazo.

#### Opción A3: Librerías externas de programación funcional (fpdart / dartz)

Incorporar un paquete funcional de `pub.dev` para modelar flujos con `Either<L, R>`, `TaskEither`, `Option` y encadenamientos monádicos (`flatMap`, `fold`, `traverse`).

- **Pros:** combinadores funcionales ya implementados y conocidos en arquitecturas funcionales puras.
- **Contras:** introduce conceptos pesados (`Either`, `Left`/`Right`, `TaskEither`, mónadas) innecesarios en Dart 3 moderno —que ya ofrece `sealed class`, *records* y *pattern matching* nativo—; rompe la preferencia de `ADR-001` y `ADR-002` por mantener `domain` sin dependencias de terceros y aumenta la fricción cognitiva y verbosidad del código generado por IA.

| Criterio | A1: `Result<T, E>` propio + `sealed class` (Elegida) | A2: Excepciones `throw` / `try-catch` | A3: Librerías FP externas (`fpdart` / `dartz`) |
| --- | :---: | :---: | :---: |
| Visibilidad del fallo en firmas congeladas | **Explícita** | Nula (no hay *checked exceptions*) | Explícita |
| Exhaustividad verificada por compilador Dart 3 | **Sí** (`switch` sobre `sealed class`) | No | Parcial (`fold`, sin idiomatismo nativo) |
| Pureza de `domain` (0 deps externas, 0 *codegen*) | **Total** (~25 líneas Dart puro) | Total | Baja (acopla todo el núcleo al paquete FP) |
| Seguridad en trabajo paralelo humano + IA | **Muy alta** | Baja (olvidos frecuentes de `catch`) | Media (verbosidad monádica innecesaria) |
| Fricción cognitiva y legibilidad | **Muy baja** | Media | Alta |

### 2.2. Dimensión B: Diagnóstico técnico en el Slice 0

#### Opción B1: Registro estructurado local ligero sobre dart:developer consultable por adb logcat

Definir un contrato/utilidad mínima `DiagnosticLogger` en `shared` apoyada en la librería estándar (`dart:developer` / salida estándar en modo desarrollo), consultable desde Linux mediante `adb logcat` en los dos móviles Android de casa, con sanitización obligatoria de secretos (`ADR-006`) y barrera global de errores de Flutter.

- **Pros:** cero dependencias nativas adicionales, cero cuentas ni claves externas, cumplimiento estricto del alcance del Slice 0 y trazabilidad inmediata por cable o red local cuando aparezca un fallo en casa.
- **Contras:** los logs residen en el buffer circular local del teléfono y no se envían solos a un servidor remoto.

#### Opción B2: Plataformas externas de crash reporting o analítica (Crashlytics, Sentry, PostHog)

Integrar desde el Hito 0.1 un SDK externo con envío automático de trazas, eventos y sesiones a un panel en la nube.

- **Pros:** captura remota sin conectar el teléfono al equipo de desarrollo.
- **Contras:** **viola explícitamente la frontera negativa del Slice 0** ([slice-0-definition.md](../product/slice-0-definition.md) sección 1.2 y [vertical-slices-plan.md](../product/vertical-slices-plan.md) sección 3.1), añade plugins Gradle/nativos, gestión de claves y coste de configuración para una audiencia de solo 2 adultos convivientes en casa.

#### Opción B3: Sin diagnóstico estructurado ni captura global (print ad-hoc)

Usar llamadas `print()` puntuales durante el desarrollo y dejar el comportamiento por defecto del framework ante errores no controlados.

- **Pros:** esfuerzo inicial nulo.
- **Contras:** riesgo de volcar tokens o configuración sensible en consola, ausencia de contexto uniforme por módulo/categoría y bloqueo visual (pantalla gris en *release*) ante un bug inesperado en una vista.

| Criterio | B1: Logger local estructurado + `adb logcat` (Elegida) | B2: Crashlytics / Sentry / PostHog | B3: `print` ad-hoc sin captura global |
| --- | :---: | :---: | :---: |
| Respeto al alcance del Slice 0 (cero *scope creep*) | **Sí** | **No** (diferido a Slice 3) | Sí |
| Coste de configuración nativa / Gradle / claves | **Nulo** | Medio-Alto | Nulo |
| Protección de secretos (`ADR-006`) y estructura | **Sí** (redacción centralizada) | Requiere *scrubbers* de SDK | No |
| Recuperación limpia en UI ante bug inesperado | **Sí** (barrera global en arranque) | Solo reporta; requiere UI igualmente | No (pantalla gris/roja) |

## 3. Decisión

Adoptamos **Opción A1 + Opción B1**:

1. Representar y propagar todos los errores esperados de negocio y fallos operativos de infraestructura mediante un **tipo `Result<T, E>` ligero propio en `shared/domain` (~25 líneas en Dart 3 puro)** combinado con **jerarquías `sealed class` y *pattern matching* exhaustivo**.
2. Clasificar todo fallo del cliente en una **taxonomía estricta de tres categorías** con reglas claras de traducción entre capas.
3. Implementar un **diagnóstico técnico mínimo estrictamente local** (`DiagnosticLogger` sobre `dart:developer` consultable vía `adb logcat`, más captura global en el arranque), prohibiendo cualquier SDK de telemetría o *crash reporting* remoto en el Slice 0.

### 3.1. Contrato Result, AppFailure por módulo en Dart 3 puro y frontera frente a excepciones

En Dart 3 una `sealed class` **solo puede subclasificarse dentro del mismo archivo (*library*) donde se declara**. Para preservar el aislamiento modular de [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) sin acoplar `shared/domain` a los módulos funcionales, `shared/domain` expone únicamente `Result<T, E>`, `Unit`, `InfrastructureFailure` y un envoltorio genérico `AppFailure<D>`, mientras que **cada módulo declara su propia `sealed class` de fallos de dominio** (`RecipeFailure`, `ShoppingListFailure`, `QuantityFailure`, etc.):

```dart
// shared/domain/result.dart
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

/// Valor vacío explícito para comandos sin carga útil de retorno: Result<Unit, E>.
final class Unit {
  const Unit._();
  static const value = Unit._();
}

// shared/domain/app_failure.dart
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

- **Operaciones síncronas falibles en `domain`** (constructores/factorías validados como `Recipe.create`, `RecipeIngredient.create`, `Quantity.create` o mutaciones como `ShoppingList.adjustMenuItemQuantity`) devuelven `Result<T, <Modulo>Failure>` (p. ej. `Result<Recipe, RecipeFailure>`).
- **Casos de uso y comandos asíncronos** devuelven `Future<Result<T, AppFailure<<Modulo>Failure>>>` (o `Future<Result<T, InfrastructureFailure>>` en puertos de persistencia puros). En `presentation`, Dart 3 verifica en compilación el *pattern matching* anidado tanto sobre `BusinessFailure` (todos los subtipos de `<Modulo>Failure`) como sobre `InfraFailure` (todos los subtipos de `InfrastructureFailure`).
- **Streams reactivos de lectura (alineación estricta con [ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md)):** los puertos de lectura devuelven **`Stream<T>`** de instantáneas puras de dominio (nunca `Stream<Result<...>>` ni excepciones por `onError` que harían que `StreamProvider` oculte en `AsyncError` la última instantánea válida al perder cobertura). Cualquier corte o error del canal Realtime se canaliza exclusivamente a través de `SyncStatusPort` (`Stream<SyncConnectionState>`) y se registra en `DiagnosticLogger`.
- **Regla de oro `Result` frente a `throw`:**
  - **Se devuelve `Failure(error)`:** siempre que el fallo pueda ocurrir por entrada del usuario, estado del negocio o condiciones externas (red, *timeout*, servicio remoto, almacenamiento local).
  - **Se lanza `Error` / `AssertionError`:** únicamente ante violaciones de precondiciones internas del código (*bugs* de programación que jamás deberían ocurrir si se respetan los tipos).

### 3.2. Taxonomía en tres categorías y propagación entre capas

```mermaid
flowchart TD
    subgraph Core["Dominio y Aplicación (Dart 3 puro)"]
        CAT1["Categoría 1: Validaciones por módulo (RecipeFailure, ShoppingListFailure, etc.)"]
        UC["Casos de Uso CU-01..CU-10 (Result de T y AppFailure de D)"]
    end

    subgraph Infra["Infraestructura (Adaptadores)"]
        SDK["Excepción cruda de SDK BaaS, Red o Storage Local"]
        MAP["Frontera try-catch y Stream handler (Traductor de errores)"]
        CAT2["Categoría 2: Fallo operativo tipado (InfrastructureFailure sealed class)"]
    end

    subgraph Pres["Presentación (Vistas 1 a 4)"]
        SW["Pattern matching exhaustivo (switch sobre Result)"]
        UI1["Mensaje claro en español junto al control o aviso de bloqueo"]
        UI2["Indicador honesto sin conexión y aviso no destructivo con Reintentar"]
    end

    subgraph Root["Raíz de Composición (Barrera Global y Diagnóstico Local)"]
        CAT3["Categoría 3: Bug inesperado (AssertionError, StateError, Widget build error)"]
        HOOKS["FlutterError.onError + PlatformDispatcher.onError"]
        SAFE["ErrorWidget seguro con acción de recarga o vuelta al inicio"]
        LOG["DiagnosticLogger local (dart:developer / adb logcat, sin secretos)"]
    end

    SDK -->|"capturada al 100%"| MAP
    MAP -->|"traduce sin filtrar SDK"| CAT2
    MAP -.->|"registra warning sanitizado"| LOG
    CAT1 -->|"Failure"| UC
    CAT2 -->|"Failure"| UC
    UC -->|"Result"| SW
    SW -->|"Categoría 1"| UI1
    SW -->|"Categoría 2"| UI2
    CAT3 -->|"excepción no controlada"| HOOKS
    HOOKS -->|"registra error + stackTrace"| LOG
    HOOKS -->|"sustituye pantalla gris/roja"| SAFE
```

| Categoría | Naturaleza y ejemplos | Representación en código | Traducción y respuesta en UI | Registro en `DiagnosticLogger` |
| --- | --- | --- | --- | --- |
| **1. Validaciones e invariantes de dominio/negocio** | Datos incompletos, cantidades no positivas, `"al gusto"` con número, receta en uso, ítem comprado. | `Failure<T, BusinessFailure<D>>` (`sealed class` por módulo sin textos de UI). | `presentation` traduce el código semántico a español claro junto al campo afectado o aviso contextual. | **No** (interacción normal del usuario; cero ruido en logs). |
| **2. Fallos operativos de infraestructura y conectividad** | Corte de red en supermercado, *timeout*, rechazo transitorio del BaaS o error de storage local. | `Failure<T, InfraFailure<D>>` (`InfrastructureFailure` traduciendo el SDK en `infrastructure`). | Indicador visible de desconexión/pendiente + aviso no destructivo conservando datos y botón **Reintentar**. | **Sí (`warning`)**, estructurado y sin secretos ni tokens. |
| **3. Errores inesperados (*bugs* no recuperables)** | `AssertionError`, `StateError`, fallo de renderizado o estado imposible por defecto de código. | `Error` / excepción no capturada en capas inferiores. | Captura global en `app` mostrando vista de recuperación segura con botón para volver a estado estable. | **Sí (`error` / `fatal`)**, con *stack trace* local acotado. |

### 3.3. Categoría 1: Validaciones e invariantes de dominio y negocio

Los errores de Categoría 1 nacen en el módulo correspondiente (`RecipeFailure` en `recipes/domain`, `ShoppingListFailure` en `shopping_list/domain`, `QuantityFailure` en `shared/domain`) como subtipos inmutables de su `sealed class` local. **Ningún subtipo contiene frases de interfaz en español**; portan únicamente el tipo semántico y, cuando aporta contexto técnico seguro, metadatos del dominio (p. ej. el índice de ingrediente inválido o el `RecipeId` bloqueado).

| Caso de uso | Regla de negocio / invariante violado | Subtipo semántico en `domain` | Traducción en `presentation` (español claro en UI) |
| --- | --- | --- | --- |
| **`CU-02.2`, `CU-03.1`** | Título de receta vacío tras `trim()`. | `EmptyRecipeTitle` | Mensaje inline bajo el campo título indicando que el nombre de la receta es obligatorio. |
| **`CU-02.2`, `CU-03.1`** | Lista de ingredientes vacía (`0` filas). | `EmptyRecipeIngredients` | Mensaje junto al bloque de ingredientes exigiendo añadir al menos un ingrediente. |
| **`CU-02.2`, `CU-03.1`** | Nombre de ingrediente vacío tras `trim()`. | `EmptyIngredientName(index)` | Error inline en la fila concreta del ingrediente afectado. |
| **`CU-02.3`, `CU-10.2`** | Cantidad vacía, `0` o negativa en unidad numérica (`!= alGusto`). | `NonPositiveQuantity` | Error inline junto al campo cantidad exigiendo un valor mayor que cero. |
| **`CU-02.4`, `CU-10.3`** | Intento de asignar o editar cantidad numérica en unidad `"al gusto"`. | `QuantityNotAllowedForToTaste` | La UI oculta/deshabilita el campo numérico al elegir `"al gusto"`; si se invoca por código, se rechaza con aviso contextual. |
| **`CU-10.1` (§3.7)** | Intento de ajustar cantidad cambiando a una magnitud incompatible (p. ej. `gramos` → `litros`). | `IncompatibleUnitAdjustment` | El selector de edición solo ofrece la pareja métrica compatible (`g ↔ kg`, `ml ↔ l`) o la misma unidad; el dominio blinda el invariante. |
| **`CU-03.3`** | Intento de editar o eliminar una receta asignada al menú semanal activo (`RecipeUsageQueryPort`). | `RecipeInUseInActiveMenu(recipeId)` | Acciones de editar/eliminar bloqueadas en catálogo con aviso claro indicando retirarla primero del menú activo. |
| **`CU-04`** | Intento de asignar un plato al menú sin ningún miembro asociado (`assignedMemberIds` vacío). | `EmptyAssignedMembers` (`WeeklyMenuFailure`) | El selector de asignación mantiene todos los miembros marcados por defecto e impide confirmar con `0` miembros seleccionados. |
| **`CU-10.3`** | Intento de ajustar cantidad de un ítem de menú ya marcado como comprado. | `CannotAdjustPurchasedItem` | Edición numérica deshabilitada en ítems comprados indicando desmarcarlo primero si necesita ajuste. |
| **`CU-07.1`** | Texto vacío tras `trim()` al añadir un ítem libre manual (`PH-6`). | `EmptyFreeItemText` | El botón rápido no envía altas vacías o muestra indicación breve junto al campo superior sin limpiar la vista. |

#### Distinción explícita de dominio: la convivencia de magnitudes incompatibles (CU-06.4) NO es un error

Es crítico para la generación de código con IA no confundir una incompatibilidad aritmética de unidades con un fallo de validación:

- **En la consolidación de la lista (`CU-06.4`, sección 3.3 de [slice-0-definition.md](../product/slice-0-definition.md)):** cuando el menú activo combina un mismo ingrediente en magnitudes no convertibles entre sí (p. ej. `"Queso — 200 gramos"` y `"Queso — 2 unidades"`, o `"Sal — 500 gramos"` y `"Sal — al gusto"`), **`ConsolidationEngine` NO devuelve `Failure` ni emite advertencias de error**. Es un resultado válido y determinista del dominio que genera líneas pendientes separadas por cada magnitud incompatible.
- **Evolución prevista:** recién en el **Slice 2** ([vertical-slices-plan.md](../product/vertical-slices-plan.md) sección 3.3) esta convivencia válida se enriquecerá visualmente como *Diagnósticos accionables de unidades* ("toca aquí para unificarlas"), manteniendo intacta la ausencia de error al generar la lista.

### 3.4. Categoría 2: Fallos operativos de infraestructura y conectividad

#### Frontera hermética de traducción en infrastructure

Todo adaptador en `**/infrastructure/**` actúa como cortafuegos frente a librerías externas (`ADR-003`, `ADR-004`):

1. **Captura exhaustiva:** toda llamada o suscripción al SDK del BaaS, cliente de red o almacenamiento local del perfil (`CU-01`) se envuelve en `infrastructure` para interceptar cualquier excepción (`SocketException`, `TimeoutException`, excepciones propias del SDK de base de datos/sync o errores de serialización).
2. **Traducción a tipos del dominio (incluyendo mapeo explícito de `SQLSTATE 23503`):** el adaptador convierte la excepción capturada en un subtipo cerrado de `sealed class InfrastructureFailure` definido en `shared/domain`, limitado estrictamente a los fallos reales del Slice 0:
   - `NetworkUnavailable`: ausencia de conectividad o caída de red móvil durante la compra o planificación.
   - `OperationTimedOut`: tiempo de espera agotado sin confirmación del servicio gestionado.
   - `SyncOperationFailed`: rechazo operativo o indisponibilidad temporal del servicio de persistencia/sincronización.
   - `LocalStorageFailure`: error al leer o guardar localmente la selección del perfil activo en el dispositivo (`CU-01`).
   - **Excepción semántica de integridad referencial (`ADR-003`):** un `DELETE` sobre `recipes` o una edición concurrente en `save_recipe_with_ingredients` que devuelva **`SQLSTATE 23503`** (*foreign key violation* por `dish_assignments`) o el código de negocio de receta en uso se mapea explícitamente en `recipes/infrastructure` a **`BusinessFailure(RecipeInUseInActiveMenu(recipeId))`** y **nunca** a `SyncOperationFailed`.
3. **Cero fuga de tipos externos:** ninguna firma de `domain`, `application` ni `presentation` importa ni menciona excepciones del SDK externo.

#### Degradación honesta en UI durante el Slice 0

```mermaid
sequenceDiagram
    actor U as Usuario en Supermercado
    participant UI as Presentación Vista 4
    participant APP as Aplicación Caso de Uso
    participant INF as Adaptador Infraestructura
    participant SDK as SDK BaaS Remoto
    participant LOG as DiagnosticLogger Local

    U->>UI: Toca producto o guarda ajuste sin cobertura
    UI->>APP: Ejecuta comando asíncrono
    APP->>INF: Invoca puerto del repositorio
    INF->>SDK: Envía escritura remota
    SDK--xINF: Lanza excepción de red o timeout del SDK
    INF->>LOG: Registra warning estructurado sin secretos
    INF-->>APP: Devuelve Failure con NetworkUnavailable
    APP-->>UI: Propaga Failure tipado
    UI-->>U: Activa indicador Sin conexión y muestra aviso con Reintentar conservando estado
```

Para cumplir la sección 5 de [slice-0-definition.md](../product/slice-0-definition.md) (*"evitando dar una falsa sensación de guardado fallido silencioso"*):

1. **Indicador visible de estado sin conexión o pendiente:** cuando el canal de sincronización pierda conexión o una operación falle por `NetworkUnavailable` / `OperationTimedOut`, la interfaz muestra un indicador visible y persistente de estado sin conexión en la barra/cabecera de la vista activa (`T3.2`, `T3.3`).
2. **Aviso no destructivo con reintento directo:** ante cualquier `Failure` de Categoría 2 al crear/editar una receta, asignar un plato o operar en la lista, la vista **conserva intactos los datos introducidos por el usuario** (nunca cierra el formulario descartando cambios) y presenta un aviso claro en español con acción **"Reintentar"**.
3. **Política estrictamente no optimista en Slice 0 (alineada con [ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md) §3.4):** mientras no exista persistencia local *offline* (`PH-9`, Slice 2), ninguna mutación marca visualmente un cambio como confirmado antes del ACK de PostgreSQL. Mientras dura la petición (`timeout 6 s`), el control muestra un indicador ligero de progreso evitando toques duplicados; si falla por red, conserva el estado previo confirmado y ofrece reintento en un toque.

### 3.5. Categoría 3: Errores inesperados (bugs no recuperables)

En la `Raíz de Composición` (`main.dart` / `bootstrap` en `app`) se instalan tres mecanismos globales antes de montar el árbol de widgets:

1. **`FlutterError.onError`:** intercepta fallos de construcción, *layout* o pintado del árbol de widgets y los envía a `DiagnosticLogger.error(...)` con su *stack trace*.
2. **`PlatformDispatcher.instance.onError`:** intercepta errores asíncronos no capturados en el *isolate* principal de Dart, los registra en `DiagnosticLogger.fatal(...)` y evita terminaciones silenciosas sin traza local.
3. **`ErrorWidget.builder` personalizado:** reemplaza la pantalla roja de depuración o el bloque gris vacío de *release* en Android por un componente de recuperación seguro en Material 3, escrito en español comprensible (*"Ha ocurrido un problema inesperado al mostrar esta pantalla"*) con una acción **"Volver a cargar / Ir a la lista"** que permite continuar la compra sin cerrar forzosamente la app desde ajustes del sistema.

### 3.6. Diagnóstico técnico mínimo y límite negativo estricto en Slice 0

#### Contrato de registro local y sanitización

`shared` define en `shared/application/ports/` una interfaz ligera `DiagnosticLogger` cuya única implementación en el Slice 0 escribe entradas estructuradas locales mediante `dart:developer` (`log()`), legibles al conectar cualquiera de los dos teléfonos Android con `adb logcat`:

- **Estructura uniforme de entrada:** `[MiseBatch][<nivel>][<módulo>][<operación>] code=<código> msg=<resumen técnico>` más `error` y `stackTrace` acotado cuando exista.
- **Política estricta de redacción de secretos (`ADR-006`):** el logger aplica filtrado explícito y prohíbe pasar configuraciones de `--dart-define`, URLs completas con parámetros sensibles, *API keys*, cabeceras `Authorization`, tokens de sesión o identificadores secretos del entorno de *dogfooding*. Solo se registran códigos tipados de fallo (`NetworkUnavailable`, `SyncOperationFailed`), nombres de operación e IDs funcionales no secretos.

#### Guardrail negativo de alcance (prohibición de telemetría y crash reporting remoto)

Para blindar la disciplina por *vertical slices* ([vertical-slices-plan.md](../product/vertical-slices-plan.md) secciones 1 y 3.1):

- **Queda estrictamente prohibido en el Slice 0** añadir dependencias, SDKs, contenedores nativos o endpoints remotos de *crash reporting*, observabilidad o analítica de producto —incluyendo **Firebase Crashlytics, Sentry, PostHog, Mixpanel, Amplitude, Datadog o tablas remotas de logs técnicos**.
- **Canal único de aprendizaje de producto hasta el Slice 3:** toda fricción funcional, duda de usabilidad, duplicado de ingredientes (`"Tomate"` vs. `"tomates"`) o corte real de cobertura sufrido en el supermercado se anota manualmente en `docs/slice-0/friction-log.md` (`T4.2`, `T5.1`, `T5.3`).

### 3.7. Límites de esta decisión (qué NO se decide en este ADR)

| ADR destino | Decisión delegada |
| --- | --- |
| **`ADR-004`** | Comportamiento interno de caché temporal/reconexión del SDK de sincronización elegido, política de *backoff* y diseño de la cola *offline-first* para `PH-9`. |
| **`ADR-005`** | Integración concreta de `Result<T, E>` con los controladores/notificadores de estado reactivo de UI y patrón exacto de componentes visuales (`SnackBar`, banners, formularios). |
| **`ADR-006`** | Listado concreto de variables `--dart-define` y credenciales de *dogfooding* sujetas a exclusión obligatoria en logs. |
| **`ADR-007`** | Reglas automatizadas de análisis/tests arquitectónicos para verificar el no acoplamiento de excepciones externas y la cobertura BDD de los escenarios de rechazo. |

## 4. Consecuencias

- **Positivas:**
  - **Contratos a prueba de olvidos para humanos e IA:** al devolver `Result<T, E>` con jerarquías `sealed class`, el compilador de Dart 3 impide ignorar una validación nueva o un fallo de red al integrar los carriles paralelos de `infrastructure/` y `presentation/`.
  - **Núcleo limpio y determinista:** `domain` expresa invariantes ricos (`"al gusto"`, bloqueo `CU-03.3`, cantidades positivas, distinción respecto a `CU-06.4`) sin una sola cadena de interfaz acoplada ni una sola excepción de proveedor externo.
  - **Confianza durante las dos compras reales en casa:** la degradación honesta impide perder el contenido de un formulario o creer que un producto quedó guardado cuando cayó la señal en el supermercado, y `ErrorWidget.builder` evita bloqueos visuales en builds *release*.
  - **Cero deuda de infraestructura de telemetría prematura:** el proyecto mantiene un `pubspec.yaml` y un build Android ligeros, enfocando el aprendizaje del Slice 0 en observación directa y `friction-log.md`.
- **Negativas / riesgos asumidos:**
  - Cada repositorio en `infrastructure/` debe traducir explícitamente las excepciones del SDK externo a `InfrastructureFailure`.
  - Si ocurre un fallo técnico puntual fuera de casa y el buffer de `logcat` rota antes de conectar el móvil por `adb`, no existirá traza histórica en la nube.
- **Mitigación:**
  - Centralizar la traducción de excepciones del proveedor BaaS y de red en un único *mapper* reutilizable dentro de `shared/infrastructure` (o módulo adaptador base), evitando bloques `try-catch` repetitivos y divergentes.
  - Para dos móviles de uso propio en casa, la combinación de mensaje honesto en pantalla + anotación inmediata del paso exacto en `friction-log.md` + inspección `adb logcat` al llegar a casa cubre con creces las necesidades del *Walking Skeleton*.

## 5. Impacto en Slices 1–4

| Slice | Evolución funcional prevista | Cómo escala el modelo de `ADR-009` |
| --- | --- | --- |
| **Slice 1** | Horizonte flexible (7–14 días), diccionario `PH-2`, *drag-and-drop* `PH-3`, repetir `PH-4`, Revisión de Despensa. | Las nuevas validaciones (p. ej. rango de fechas inválido) se añaden como variantes en la `sealed class` del módulo afectado (`WeeklyMenuFailure`, `RecipeFailure`); el compilador guía exactamente qué vistas deben añadir su mensaje en español. |
| **Slice 2** | *Offline-First* integral (`PH-9`), recálculo diferencial (`PH-5`), propagación CRUD (`PH-1`), Diagnósticos accionables de unidades. | Con `PH-9`, la falta de red deja de abortar comandos con `Failure(NetworkUnavailable)` y pasa a resolverse localmente en `infrastructure` exponiendo estado de sincronización diferida. `RecipeInUseInActiveMenu` evoluciona de bloqueo duro a disparador del diálogo `PH-1`, y `CU-06.4` añade agrupación accionable sin haber sido nunca un error. |
| **Slice 3** | *Magic Links* (`PH-7`), avisos `PH-8`, embudo de activación y *Friction Logging* integrado en la app. | Se incorporan fallos tipados de invitación/acceso (`ExpiredMagicLink`, `RevokedMagicLink`). La telemetría de producto entra por un **puerto de analítica separado** (nunca mezclada con `DiagnosticLogger`), y al abrir a hogares externos sin acceso a `adb` puede conectarse opcionalmente un adaptador remoto ligero detrás de `DiagnosticLogger` sin tocar `domain` ni `application`. |
| **Slice 4** | *Drop-off analytics*, retención longitudinal y escala a 10–100 hogares. | La separación neta entre rechazos de validación (Categoría 1) y fallos técnicos (Categorías 2 y 3) permite instrumentar dónde abandonan los usuarios un formulario sin contaminar métricas de estabilidad técnica. |

## 6. Criterios de verificación

El cumplimiento de este ADR se comprobará en `docs/slice-0/tech-spec.md` (`T0.11`), en el *scaffolding* (`T0.12`) y en el cierre de cada micro-hito (`Fases 1–3`):

1. **Contrato `Result<T, E>` puro y sin librerías FP:** `shared/domain` contiene la definición `sealed class Result<T, E>` (`Success` / `Failure`) sin `build_runner` ni dependencias como `fpdart` o `dartz` en `pubspec.yaml`.
2. **Cero textos de UI en `domain` y `application`:** revisión estática/código confirmando que todos los subtipos de las `sealed class` de dominio por módulo (`RecipeFailure`, `ShoppingListFailure`, etc.) y de `InfrastructureFailure` carecen de mensajes en español hardcodeados para el usuario; la función de mapeo a texto vive únicamente en `**/presentation/**`.
3. **Aislamiento total frente a excepciones de SDK externo:** ningún archivo fuera de `**/infrastructure/**` y `app` importa tipos de error del SDK BaaS/red, y existen tests unitarios de adaptadores que fuerzan errores del SDK verificando su traducción a `InfrastructureFailure`.
4. **Verificación BDD/TDD de Categoría 1 y del no-error `CU-06.4`:** tests unitarios en memoria verifican los fallos tipados de `CU-02.2`, `CU-02.3`, `CU-02.4`, `CU-03.3`, `CU-07`, `CU-10.2` y `CU-10.3`, y comprueban explícitamente que `CU-06.4` (magnitudes incompatibles) devuelve éxito con líneas separadas.
5. **Prueba de degradación honesta sin red:** *Widget Tests* y validación manual activando el modo avión en los dos móviles Android (`T3.2`, `T3.3`, `T3.5`) confirman el indicador visible de desconexión y el aviso no destructivo con opción de reintento sin pérdida de datos en pantalla.
6. **Barrera global activa, sanitización y cero SDKs remotos:** el arranque configura `FlutterError.onError`, `PlatformDispatcher.instance.onError` y `ErrorWidget.builder`; `DiagnosticLogger` dispone de test unitario de redacción/exclusión de secretos (`ADR-006`), y `pubspec.yaml` no incluye ningún paquete de Crashlytics, Sentry, PostHog ni telemetría remota.
