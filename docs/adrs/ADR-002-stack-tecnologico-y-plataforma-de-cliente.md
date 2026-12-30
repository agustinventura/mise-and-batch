# ADR-002: Stack tecnológico y plataforma de cliente

- **Estado:** Aprobado
- **Fecha:** 2026-12-24
- **Tarea relacionada:** `T0.2` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto transversal en Slices 1–4)

## 1. Contexto

Con [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) aprobado, la arquitectura de **Mise and Batch** queda definida como un **Cliente Móvil con Dominio Local (*Thick Client*)** conectado mediante puertos a un backend gestionado de persistencia y sincronización, estructurado internamente con **Arquitectura Hexagonal pragmática** en cinco módulos acíclicos (`shared`, `household`, `recipes`, `weekly_menu`, `shopping_list`).

Este segundo ADR fundacional debe fijar el **lenguaje de programación**, el **framework de interfaz**, el **formato de ejecución móvil** y las **convenciones base del stack** que condicionarán todas las elecciones posteriores (`ADR-003` a `ADR-010`), atendiendo a seis factores concretos:

1. **Dispositivos objetivo en el Slice 0:** los dos teléfonos reales del hogar donde se ejecutará el *dogfooding* ([slice-0-definition.md](../product/slice-0-definition.md)) son **Android**.
2. **Experiencia previa del equipo:** existe experiencia previa y preferencia explícita por **Flutter**, lo que reduce a cero la curva de arranque frente a ecosistemas desconocidos.
3. **Productividad y fiabilidad con agentes de IA:** el lenguaje debe ofrecer tipado estático estricto, comprobación exhaustiva en compilación y ejecución instantánea de tests en consola (Linux) sin pasos lentos ni frágiles entre ediciones.
4. **Pureza del núcleo (`ADR-001`):** el mismo lenguaje debe servir tanto para construir un núcleo `domain`/`application` 100 % puro y determinista (sin dependencias gráficas ni nativas) como para renderizar la interfaz móvil y conectar los adaptadores de red/almacenamiento.
5. **Ergonomía táctil hoy y `PH-3` mañana:** uso cómodo con una sola mano en vertical (*portrait*) en el supermercado (Slice 0) y soporte fluido a 60/120 fps para bandeja inferior anclada (*Bottom Drawer*) combinada con *scroll* vertical y *drag-and-drop* táctil sin conflictos de gestos en el Slice 1.
6. **Evolución a hogares externos (Slices 1–4):** aunque en casa ambos móviles sean Android, a partir del Slice 1 (3 hogares piloto) y especialmente en los Slices 3 y 4 (10–100 hogares, [vertical-slices-plan.md](../product/vertical-slices-plan.md)) entrarán convivientes con **iOS**, además de requerirse almacenamiento local robusto sin evicción para *Offline-First* (`PH-9`, Slice 2), *Share Sheet* + enlaces mágicos (`PH-7`, Slice 3) y notificaciones push (`PH-8`, Slice 3).

## 2. Opciones evaluadas

### 2.1. Plataforma de cliente, lenguaje y formato de ejecución

Se comparan cuatro alternativas con capacidad multiplataforma real para cubrir hoy los **2 móviles Android de casa** (Slice 0) y mañana la apertura a hogares externos con mezcla de **Android e iOS** (Slices 1–4):

#### Opción A1: Aplicación compilada con Flutter y Dart 3 (target Android en Slice 0, iOS listo)

Aplicación móvil compilada nativamente (AOT en *release*, JIT con *hot reload* en desarrollo) usando **Flutter (canal `stable`)** y **Dart 3**, empaquetada como `.apk` Android en el Slice 0 y preparada para compilar a iOS sin tocar dominio ni vistas.

- **Pros:**
  - **Experiencia previa directa del autor:** curva de aprendizaje nula y velocidad máxima desde el primer commit del *Walking Skeleton*.
  - **Bucle TDD/BDD y verificación con IA ultrarrápido en Linux:** `dart analyze`, `dart test` y *Widget Tests* completos en memoria con `flutter test` corren en fracciones de segundo sin levantar emulador ni *daemon* pesado, y el corpus de Flutter/Dart en modelos de IA es amplio y muy homogéneo.
  - **Ecosistema de 1.ª línea para `ADR-003` y `ADR-004`:** soporte mediante **SDKs oficiales mantenidos por el propio proveedor** en los principales BaaS y motores *offline-first* (Supabase, Firebase/Firestore, PowerSync, Drift, Appwrite), exponiendo `Stream` nativos de Dart.
  - **Control unificado de gestos e interfaz (`PH-3`):** motor gráfico propio (Impeller) y *Gesture Arena* idéntico en Android e iOS para resolver *Bottom Drawer* + *scroll* + *drag-and-drop* táctil a 60/120 fps.
- **Contras:**
  - Exige distribuir e instalar un `.apk` en los dos teléfonos Android frente a abrir una URL (automatizable en segundos según `ADR-008`).
  - Dart 3 carece de `data class` nativas con igualdad por valor y `copyWith` automáticos: si se abusa de `build_runner`/`freezed` se penaliza el bucle con IA, por lo que conviene escribir clases de dominio explícitas (o usar utilidades ligeras sin *codegen*).

#### Opción A2: Aplicación Web Móvil / PWA (TypeScript + React / Svelte / Vue)

Cliente web *single-page* optimizado para pantalla móvil vertical e instalable como *Progressive Web App* desde el navegador.

- **Pros:**
  - Despliegue instantáneo por URL sin instalar `.apk`, tests *headless* muy rápidos (Vitest) y el mayor corpus de código para modelos de IA, además de SDKs JS/TS oficiales en cualquier BaaS.
- **Contras:**
  - **Fricción táctil en `PH-3` (Slice 1):** coordinar en navegador móvil un cajón inferior deslizable, el *scroll* vertical del calendario y *drag-and-drop* táctil compite con gestos nativos del navegador y barras dinámicas.
  - **Fragilidad en `PH-9` (*Offline-First*) y `PH-8` (notificaciones) al incorporar iOS (Slices 1–4):** políticas más restrictivas de almacenamiento local, *background sync* e instalación en pantalla de inicio en iOS Safari frente a una app nativa instalada.
  - Desaprovecha la experiencia previa en Flutter.

#### Opción A3: Aplicación multiplataforma con React Native / Expo (TypeScript)

Aplicación móvil instalada construida con TypeScript y React Native sobre Expo, renderizando componentes nativos en Android e iOS.

- **Pros:**
  - App instalada con acceso nativo a SQLite/sistema de archivos (`PH-9`), *Share Sheet* y *deep links* (`PH-7`), buen ecosistema de SDKs JS de BaaS y amplia familiaridad de los modelos de IA con TypeScript/React.
- **Contras:**
  - Introduce curva innecesaria al no existir la experiencia previa que sí hay en Flutter.
  - TypeScript borra los tipos en ejecución (*type erasure*), ofreciendo menores garantías frente al tipado *sound* compilado AOT de Dart 3 o Kotlin.
  - La composición de gestos simultáneos de `PH-3` depende de combinar varias librerías nativas externas (`react-native-gesture-handler`, `reanimated`, `bottom-sheet`) más sensibles a fricciones entre versiones de SDK.

#### Opción A4: Kotlin Multiplatform + Compose Multiplatform (KMP + CMP)

Núcleo de dominio, casos de uso e infraestructura compartidos en Kotlin 2 (`commonMain` compilado a JVM/ART en Android y Kotlin/Native en iOS) junto con interfaz declarativa compartida mediante **Compose Multiplatform** *(descartando la variante KMP con doble UI Jetpack Compose + SwiftUI por duplicar el esfuerzo de presentación en Slices 1–4)*.

- **Pros:**
  - **Excelente ergonomía de lenguaje para DDD (`ADR-001`):** Kotlin ofrece `data class`, `sealed interface`, `value class` y `Coroutines`/`Flow` de serie sin necesidad de generación de código para inmutabilidad o igualdad, y ejecuta Jetpack Compose nativo en los 2 móviles Android del Slice 0.
  - **Base local sólida y multiplataforma real hacia iOS:** buen ecosistema de persistencia local en `commonMain` (SQLDelight, Room KMP, Ktor) y compilación nativa a Android e iOS desde un solo proyecto.
- **Contras:**
  - **Menor madurez de SDKs *oficiales* de BaaS/Sync en `commonMain` (`ADR-003`/`ADR-004`):** a diferencia de Flutter o JS, varios proveedores clave no mantienen SDK KMP *first-party* completo (p. ej. Firebase depende de *wrappers* comunitarios como `gitliveapp`, y motores *offline-first* tienen soporte KMP más reciente o con menor recorrido que en Flutter).
  - **Bucle de compilación/test más pesado y mayor ruido con IA:** la estructura Gradle multi-target (`commonMain`/`androidMain`/`iosMain`) tiene tiempos de ciclo superiores a `dart test` / `flutter test` *headless*, y los modelos de IA mezclan con frecuencia APIs de Jetpack Compose exclusivas de Android/JVM dentro de código `commonMain` multiplataforma.
  - **Sin experiencia previa directa frente a Flutter**, añadiendo fricción de configuración (especialmente en el puente Kotlin/Native + Xcode al abrir iOS) sin ganancia funcional para el producto.

#### Matriz comparativa y síntesis

| Criterio | A1: Flutter + Dart 3 (Elegida) | A2: Web Móvil / PWA | A3: React Native / Expo | A4: KMP + Compose Multiplatform |
| --- | :---: | :---: | :---: | :---: |
| Experiencia previa del autor y arranque en Slice 0 | **Alta** (directa) | Media | Baja-Media | Baja-Media (curva Gradle/KMP) |
| Expresividad para Dominio Puro (`ADR-001`) | Muy alta (Dart 3 *sound*) | Media-Alta (TS *erased*) | Media-Alta (TS *erased*) | **Excelente** (Kotlin 2 nativo) |
| Velocidad de tests BDD + UI *headless* en Linux | **Muy alta** (`flutter test` ms) | **Muy alta** (Vitest ms) | Alta (Jest + mocks nativos) | Media (sobrecoste Gradle/CMP) |
| Fiabilidad del código generado por IA | **Muy alta** (API única estable) | **Muy alta** (corpus web) | Alta | Media (confusión JVM vs `commonMain`) |
| SDKs *oficiales* de BaaS y Sync (`ADR-003`/`004`) | **Muy alta** (1st-party maduros) | **Muy alta** (JS 1st-party) | Alta-Muy alta | Media (frecuentes *wrappers* comunidad) |
| Fluidez táctil y gestos complejos (`PH-3` Slice 1) | **Muy alta** (Impeller unificado) | Baja-Media (límites DOM móvil) | Media-Alta (3 libs nativas) | Alta-Muy alta (nativo Android / Skia iOS) |
| Persistencia *Offline-First* (`PH-9`) + iOS futuro | **Muy alta** (nativa directa) | Limitada en iOS Safari | **Muy alta** (nativa directa) | **Muy alta** (SQLDelight/Room KMP) |

**Síntesis:** **KMP + Compose Multiplatform (`A4`)** es el competidor técnico más fuerte frente a **Flutter (`A1`)** por la expresividad de Kotlin en el dominio y su ejecución nativa en Android. Sin embargo, **`A1` (Flutter + Dart 3)** se impone para **Mise and Batch** por cuatro factores decisivos: **(1)** experiencia previa directa del autor, **(2)** bucle de tests de dominio y widgets sin emulador mucho más rápido para iterar con IA, **(3)** disponibilidad de SDKs oficiales *first-party* para los candidatos de persistencia y sincronización de `ADR-003`/`ADR-004`, y **(4)** menor tasa de alucinaciones de IA al no coexistir dos variantes del framework visual (`androidx.compose` JVM vs. `commonMain`).

### 2.2. Política de modelado en Dart y generación de código (`build_runner`)

En el ecosistema Flutter existen dos enfoques para definir entidades, estados y contratos: apoyarse intensivamente en metaprogramación (`freezed`, `json_serializable`, generadores de DI/estado) o aprovechar las capacidades nativas de **Dart 3**.

- **Opción B1 — Generación de código extensiva en todas las capas:** reduce líneas manuales de `copyWith`/igualdad, pero introduce archivos `*.g.dart` y `*.freezed.dart` que rompen el análisis estático hasta ejecutar `build_runner`, añaden esperas en cada ciclo TDD y multiplican conflictos al fusionar ramas paralelas de agentes de IA.
- **Opción B2 — Núcleo en Dart 3 puro sin `build_runner` y uso mínimo/justificado en capas externas (Elegida):** `domain` y `application` utilizan exclusivamente construcciones nativas de Dart 3 (`sealed class`, `final class`, `abstract interface class`, `extension type` o clases de valor inmutables, *pattern matching*). Solo se admitirá generación de código en `infrastructure` (y nunca en `domain`) si un ADR posterior demuestra un ahorro sustancial sin penalizar el paralelismo (p. ej. esquemas SQL tipados en Slice 2).

## 3. Decisión

Adoptamos **Opción A1 + Opción B2**: construir el cliente de **Mise and Batch** como una **aplicación móvil en Flutter (canal `stable`) y Dart 3**, compilada y distribuida como paquete nativo **Android (`.apk`)** en el Slice 0, con **núcleo de dominio en Dart 3 puro libre de generación de código (`build_runner`)** e interfaz basada en **Material 3** optimizada para uso vertical con una mano.

### 3.1. Mapa del stack tecnológico sobre las capas de ADR-001

```mermaid
flowchart TB
    subgraph Client["Aplicación Móvil Flutter (Target Slice 0: Android APK)"]
        UI["Presentación: Flutter SDK + Material 3 (Portrait, 1 mano, sin UI kits pesados)"]
        APP["Aplicación: Dart 3 puro (Casos de uso CU-01..CU-10, 0 imports Flutter, 0 codegen)"]
        DOM["Dominio: Dart 3 puro (sealed class, abstract interface class, aritmética decimal exacta, 0 codegen)"]
        INFRA["Infraestructura: SDKs oficiales Dart/Flutter (Sync/BD remota + Storage local perfil CU-01)"]
        ROOT["Raíz de Composición: main.dart / bootstrap con configuración por --dart-define"]
    end

    subgraph Host["Entorno de Desarrollo y Verificación (Linux)"]
        TEST["dart test / flutter test headless (Dominio, BDD y Widget Tests sin emulador)"]
        ANALYZE["dart analyze estricto + reglas arquitectónicas de imports"]
    end

    UI --> APP
    UI --> DOM
    APP --> DOM
    INFRA --> DOM
    ROOT -.-> UI
    ROOT -.-> APP
    ROOT -.-> INFRA
    TEST -.-> DOM
    TEST -.-> APP
    TEST -.-> UI
    ANALYZE -.-> Client
```

### 3.2. Estándares técnicos fijados para el cliente

| Dimensión | Decisión concreta para el Slice 0 | Motivo principal |
| --- | --- | --- |
| **Lenguaje y SDK** | **Dart 3.x** (*sound null safety* estricto) + **Flutter 3.x (`stable`)** con versión fijada de forma reproducible en el repo (`ADR-008`). | Estabilidad, *pattern matching* exhaustivo y reproducibilidad entre sesiones. |
| **Plataforma activa (Slice 0)** | **Android** (`minSdk 26` / Android 8.0+, `targetSdk` vigente) + tests *headless* en **Linux**. Carpetas `ios/`, `web/`, `desktop/` omitidas en el Slice 0. | Foco 100 % en los 2 móviles Android de casa evitando mantener plataformas inactivas (*cero scope creep*), sin bloquear añadir `ios/` después. |
| **Portabilidad multiplataforma** | Prohibido usar `dart:io` específico de Android o canales nativos fuera de adaptadores concretos de `infrastructure`. | Garantiza poder habilitar compilación iOS en Slices 1–3 sin tocar `domain`, `application` ni `presentation`. |
| **Política de `build_runner`** | **Prohibido en `domain` y `application`**. Evitado por defecto en el Slice 0 también en `presentation` e `infrastructure` (preferir *mappers* Dart explícitos). | Compilación y tests instantáneos para humanos e IA; cero conflictos de merge en archivos `*.g.dart` entre *worktrees* paralelos. |
| **Precisión numérica en dominio** | Prohibido operar con `double` binario crudo para sumas/conversiones de ingredientes (`CU-06`, `CU-10`); `Quantity` usará aritmética decimal exacta (enteros escalados o tipo `Decimal` puro en Dart). | Evita artefactos IEEE 754 (`0.1 + 0.2`, `1.2 - 0.4`) y garantiza la regla de `≤ 2` decimales limpios sin redondeo al alza. |
| **Sistema visual y orientación** | **Material 3 nativo (`useMaterial3: true`)**, orientación bloqueada en **vertical (*portrait*)**, áreas táctiles mínimas de `48x48 dp`. | Ergonomía real a una mano en el supermercado, cero dependencias visuales frágiles y generación de widgets limpia por IA. |
| **Política de dependencias** | Prioridad absoluta a la librería estándar de Dart/Flutter y paquetes oficiales o de primer nivel mantenidos activamente en `pub.dev`. | Minimiza deuda de actualización y alucinaciones de APIs oscuras en agentes de IA. |

### 3.3. Idiomas de Dart 3 adoptados en el núcleo

1. **Contratos y puertos:** `abstract interface class` en `application/ports/` para impedir herencia accidental de repositorios o servicios externos y mantener `domain/` libre de interfaces de salida.
2. **Identificadores tipados (`Regla 2` de `ADR-001`):** `extension type` o clases de valor ligeras e inmutables (`HouseholdId`, `MemberId`, `RecipeId`, `AssignmentId`, `ShoppingItemId`) para que el compilador impida cruzar IDs de distintos agregados por error.
3. **Uniones cerradas y errores de dominio:** `sealed class` para unidades/magnitudes, orígenes de ítem (`MenuItem` vs. `FreeItem`) y resultados/fallos de negocio (`ADR-009`), obligando por compilador a cubrir todos los casos en `switch`.

### 3.4. Cómo condiciona este ADR las decisiones posteriores (`ADR-003` a `ADR-010`)

La elección de **Flutter + Dart 3 sobre Android** actúa como filtro tecnológico vinculante para el resto de ADRs de la Fase 0:

```mermaid
flowchart LR
    BASE["ADR-001 (Hexagonal + Thick Client) + ADR-002 (Flutter + Dart 3 + Android)"]

    A3["ADR-003 Persistencia"]
    A4["ADR-004 Sync y camino a PH-9"]
    A5["ADR-005 Estado, Navegación y DI"]
    A6["ADR-006 Acceso Dogfooding y PH-7"]
    A7["ADR-007 BDD/TDD y Linter"]
    A8["ADR-008 Entorno, Seed y APK"]
    A9["ADR-009 Errores y Diagnóstico"]
    A10["ADR-010 Estructura Repo Flutter"]

    BASE -->|"Exige SDK oficial Dart/Flutter"| A3
    BASE -->|"Exige Streams Dart + vía SQLite local en Slice 2"| A4
    BASE -->|"Exige estado reactivo idiomático sin codegen pesado"| A5
    BASE -->|"Usa --dart-define y prepara App Links Android/iOS"| A6
    BASE -->|"Usa dart test / flutter test + dart analyze"| A7
    BASE -->|"Usa toolchain Flutter/Android en Linux + APK directo"| A8
    BASE -->|"Usa sealed class de Dart 3 para fallos tipados"| A9
    BASE -->|"Mapea módulos a lib/src/ y tests a test/"| A10
```

- **Filtro obligatorio para el proveedor/motor de datos y sync (`ADR-003` y `ADR-004`):** cualquier proveedor gestionado candidato (p. ej. Supabase, Firebase/Firestore, PowerSync, etc.) **debe disponer de SDK oficial y estable en Dart/Flutter para Android**, exponer suscripciones en tiempo real como `Stream` nativos de Dart y contar con una estrategia probada de almacenamiento local / *offline-first* en Flutter para abordar `PH-9` en el Slice 2 sin cambiar de arquitectura.
- **Límites explícitos (qué NO se decide aún aquí):**
  - No se elige todavía el proveedor BaaS ni el motor de base de datos (`ADR-003`) ni el protocolo de sincronización (`ADR-004`).
  - No se elige todavía el paquete concreto de gestión de estado ni de navegación (`ADR-005`, p. ej. Riverpod manual, Bloc/Cubit o `ValueNotifier`/`ChangeNotifier` + `go_router`/Navigator).
  - No se elige todavía la librería o convención exacta de escenarios BDD ejecutables (`ADR-007`).

## 4. Consecuencias

- **Positivas:**
  - Arranque inmediato sobre una tecnología ya dominada, con ciclo rápido de desarrollo (*hot reload* en móvil/emulador y `dart test` sub-segundo para el dominio en Linux).
  - El compilador de Dart 3 actúa como primer guardrail automático frente a errores de código generado por IA (tipos nulos, IDs intercambiados, estados no contemplados en `switch`).
  - La prohibición de `build_runner` en el núcleo elimina tiempos muertos de regeneración y conflictos de archivos autogenerados durante el trabajo en paralelo con *git worktrees*.
  - Deja despejado el terreno técnico para las interacciones táctiles del Slice 1 (`PH-3`) y la persistencia local del Slice 2 (`PH-9`).
- **Negativas / riesgos asumidos:**
  - Requiere configurar el SDK de Flutter y el toolchain de compilación Android en el entorno local/CI (`ADR-008`, `T0.12`) y distribuir un `.apk` a los dos teléfonos frente a abrir una simple web.
  - Al no usar `freezed` en el dominio, las entidades inmutables requieren escribir constructores, `copyWith` (cuando aplique) e igualdad de forma explícita o apoyada en utilidades ligeras sin *codegen* (como `equatable` o `records`).
- **Mitigación:**
  - En Android la instalación directa de `.apk` firmados (por cable, red local o canal ligero de distribución en `ADR-008`) toma segundos y no requiere cuenta ni revisión de tienda.
  - Escribir clases de dominio explícitas en Dart 3 es trivial y rápido tanto para humanos como para IA, y resulta más legible y depurable que depender de *mixins* autogenerados.

## 5. Impacto en Slices 1–4

| Slice | Reto técnico del Slice | Cómo responde la elección Flutter + Dart 3 |
| --- | --- | --- |
| **Slice 1** | *Bottom Drawer* anclado + *scroll* de 14 días + *drag-and-drop* táctil (`PH-3`), acción "Repetir en días" (`PH-4`) y primeros 2 hogares externos. | Primitivas nativas de Flutter (`DraggableScrollableSheet`, `LongPressDraggable`, `DragTarget`) a 60/120 fps; si alguno de los 2 hogares externos usa iPhone, basta habilitar el target `ios/` sobre el mismo código Dart. |
| **Slice 2** | *Offline-First* integral (`PH-9`), recálculo diferencial (`PH-5`) y diagnósticos accionables. | Acceso nativo a almacenamiento persistente en dispositivo (SQLite/Drift o caché local del motor de sync) sin riesgo de borrado automático del navegador; `PH-5` corre sobre el mismo motor Dart 3 ya validado. |
| **Slice 3** | Invitación por *Magic Link* vía menú nativo (`PH-7`), notificaciones `PH-8` e instrumentación de activación. | Integración directa con *Share Sheet* del sistema, *Android App Links* / *iOS Universal Links* y notificaciones push nativas (FCM/APNs), más SDK Dart en el adaptador del puerto de analítica. |
| **Slice 4** | *Drop-off analytics* fino y operación estable en 10–100 hogares (Android + iOS). | Un único código base compilado nativamente para ambas plataformas móviles con instrumentación declarativa en navegación y formularios. |

## 6. Criterios de verificación

El cumplimiento de este ADR se comprobará en `docs/slice-0/tech-spec.md` (`T0.11`) y desde el *scaffolding* inicial (`T0.12`):

1. **Compilación Android y tests *headless* en verde:** el proyecto compila un `.apk` instalable en los dos móviles Android de casa (`minSdk >= 26`) y ejecuta toda la suite de dominio/aplicación y widgets con `flutter test` en Linux sin emulador activo.
2. **Análisis estático estricto sin *warnings*:** `dart analyze` / `flutter analyze` pasa con cero errores ni advertencias con reglas estrictas de tipos habilitadas (`strict-casts`, `strict-inference`, `strict-raw-types`).
3. **Ausencia de `build_runner` y de `package:flutter` en el núcleo:** ningún archivo en `**/domain/**` ni `**/application/**` contiene directivas `part '*.g.dart'` / `part '*.freezed.dart'` ni importa `package:flutter/**`.
4. **Aritmética decimal sin errores de coma flotante:** la suite BDD/TDD de `Quantity` y `ConsolidationEngine` incluye casos límite de punto flotante (`0,1 + 0,2`, `1,2 - 0,4`, `0,5x` sobre impares, umbral exacto `1000`) verificando exactitud determinista.
5. **Ergonomía base Material 3 en vertical:** la aplicación fija orientación *portrait*, activa `useMaterial3: true` y respeta objetivos interactivos mínimos de `48x48 dp` en las acciones frecuentes de las 4 vistas.
