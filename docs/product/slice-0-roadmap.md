# Roadmap del Slice 0 (Walking Skeleton): Mise and Batch

*Plan de ejecución paso a paso para validar el bucle central de valor en casa (dogfooding) antes de escalar complejidad.*

## 1. Estrategia y Propósito del Slice 0: ¿Por qué este enfoque?

El Slice 0 (*Walking Skeleton*) tiene como único objetivo poner en manos reales, en cuestión de días, el bucle central de valor de **Mise and Batch** (Receta → Menú → Lista Consolidada con ítems libres → Compra) para validarlo en uso propio en casa antes de invertir esfuerzo en autenticación, invitaciones, mejoras avanzadas de usabilidad móvil, arquitectura offline-first completa o telemetría automatizada.

La ejecución de este primer corte vertical responde a tres definiciones operativas de validación:

* **Audiencia y entorno:** Uso propio en casa (*dogfooding*) durante dos ciclos reales y consecutivos de planificación y compra semanal.
* **Configuración de acceso:** Dos perfiles fijos preconfigurados sobre un modelo de hogar preparado para cardinalidad 1:N (dos o más adultos), eliminando pantallas de registro o inicio de sesión.
* **Estrategia de aprendizaje:** Observación directa y *Friction Log* manual en tiempo real, posponiendo la telemetría automatizada hasta la apertura a hogares externos (Slice 3).

## 2. Mapa General de Hitos del Slice 0

La entrega se divide en cinco hitos secuenciales: tres micro-slices técnicos de extremo a extremo para levantar el núcleo, una fase de puesta a punto y dos ciclos reales de *dogfooding*.

| Hito | Foco y Entregable Verificable | Riesgo que Reduce |
| :---- | :---- | :---- |
| **Hito 0.1: Cimientos 1:N y Catálogo Mínimo** | Despliegue funcional accesible desde móvil con modelo de hogar 1:N inicializado con 2 perfiles fijos (sin login ni registro) y CRUD mínimo de recetas: nombre e ingredientes estructurados con unidad canónica y cantidad numérica obligatoria salvo en "al gusto". | Factibilidad del modelo base y fricción mínima para estructurar recetas caseras. |
| **Hito 0.2: Tablero Semanal y Apilado (PH-10)** | Parrilla semanal fija (7 días x 4 huecos: desayuno, almuerzo, merienda y cena), asignación y desasignación por toque, apilado de varias recetas en un mismo hueco, multiplicador sobre la receta base (0,5x, 1x, 2x) y etiquetado opcional de miembro. | Factibilidad del apilado con multiplicadores y viabilidad básica de planificar la semana sin gestos complejos. |
| **Hito 0.3: Consolidación, Lista Única e Ítems Libres (PH-6)** | Generación de lista consolidada sumando ingredientes por nombre exacto con conversión métrica automática (g ↔ kg, ml ↔ l) sin operar sobre "al gusto"; ajuste manual de cantidad en ítems pendientes procedentes del menú (gestión mínima de despensa); alta de ítems libres manuales (básicos del hogar) convivientes en la misma lista; marcado y desmarcado sincronizado en tiempo real entre dispositivos; limpieza automática de los ítems ya comprados al crear un nuevo menú (conservando los pendientes). | Factibilidad del motor de consolidación y capacidad real de sustituir por completo listas en papel o mensajería. |
| **Hito 0.4: Preparación de Dogfooding** | Prueba de extremo a extremo con los dos dispositivos reales de casa, carga de las primeras recetas habituales y puesta en marcha de un *Friction Log* manual ligero para anotar roces en caliente. | Errores bloqueantes de flujo antes de depender de la aplicación en una compra real. |
| **Hito 0.5: Validación en Casa (Ciclos 1 y 2)** | Dos ciclos semanales reales y consecutivos de planificación y compra utilizando exclusivamente la aplicación (incluyendo ítems libres) y revisión final de evidencias frente al *Stage Gate*. | Deseabilidad del núcleo: comprobar que ahorra tiempo y errores reales frente al proceso manual habitual. |

## 3. Desglose Detallado por Hito

### 3.1. Hito 0.1: Cimientos 1:N y Catálogo Mínimo

* **UI:** Formulario simple para alta, edición y eliminación de recetas junto con un listado básico accesible desde el móvil, más un selector rápido entre los dos perfiles fijos preconfigurados.
* **Lógica de dominio:** Validación estricta de ingredientes (nombre no vacío, unidad perteneciente al conjunto canónico de 7 unidades y cantidad numérica mayor que cero obligatoria salvo para "al gusto", que no admite cantidad numérica).
* **Datos y persistencia:** Esquema de datos con entidades de Hogar, Miembros en cardinalidad 1:N, Recetas e Ingredientes estructurados con sus unidades canónicas.
* **Criterio de cierre:** Ambos perfiles pueden crear, consultar, editar y eliminar recetas reales desde el móvil sin errores de validación.

### 3.2. Hito 0.2: Tablero Semanal y Apilado (PH-10)

* **UI:** Vista de parrilla semanal fija de 7 días por 4 huecos (desayuno, almuerzo, merienda y cena) con asignación y desasignación directa por toque, selector de multiplicador (0,5x media receta, 1x ración base, 2x lote doble) y etiqueta opcional de miembro.
* **Lógica de dominio:** Soporte nativo para apilar múltiples recetas coexistentes en una misma celda del tablero sin sobrescribirse y escalado de cantidades según el multiplicador (dejando intactos los ingredientes "al gusto").
* **Datos y persistencia:** Modelo de Menú Semanal y entradas asignadas por día y franja horaria con referencia a la receta, multiplicador y miembro opcional del hogar 1:N.
* **Criterio de cierre:** Es posible componer una semana completa de comidas con platos compartidos, lotes dobles (2x) y platos distintos por persona en el mismo hueco.

### 3.3. Hito 0.3: Consolidación, Lista Única e Ítems Libres (PH-6)

* **UI:** Vista de lista de la compra única y continua con casillas de tachado, edición directa de la cantidad en ítems pendientes procedentes del menú con cantidad numérica (para descontar lo que ya hay en la despensa) y formulario rápido para añadir ítems libres manuales (papel higiénico, detergente, básicos del hogar).
* **Lógica de dominio:** Motor de consolidación que agrupa ingredientes por nombre exacto, convierte y suma automáticamente unidades métricas compatibles (gramos ↔ kilos y mililitros ↔ litros), preserva "al gusto" sin aritmética, mantiene separadas las unidades de magnitudes incompatibles sin fallar, valida el ajuste manual de cantidad en ítems pendientes del menú (cantidad positiva, conversión métrica automática dentro de la misma magnitud y sin alterar recetas ni menú) y elimina los ítems ya comprados al crear un nuevo menú manteniendo los pendientes.
* **Datos y persistencia:** Persistencia de la lista continua con sincronización en tiempo real del estado de tachado entre dispositivos y distinción interna entre ítems procedentes de recetas del menú e ítems libres manuales (PH-6).
* **Criterio de cierre:** Generar la lista desde un menú semanal y añadir básicos manuales permite realizar el flujo completo de tachado simultáneo entre dos móviles sin perder ítems pendientes al abrir un nuevo ciclo.

### 3.4. Hito 0.4: Preparación de Dogfooding

* **UI:** Ajustes puntuales de legibilidad y controles táctiles en pantallas móviles reales para reducir fricciones evitables antes de ir al supermercado.
* **Lógica de dominio:** Verificación de extremo a extremo de concurrencia básica cuando los dos dispositivos interactúan simultáneamente sobre el mismo menú o lista.
* **Datos y preparación:** Carga inicial de las recetas habituales del hogar y creación de un *Friction Log* manual accesible para registrar incidencias al instante.
* **Criterio de cierre:** Un ciclo simulado completo (receta → menú → lista con ítems libres → tachado en dos móviles → nuevo menú con limpieza de comprados) se ejecuta sin intervención manual en base de datos.

### 3.5. Hito 0.5: Validación en Casa (Ciclos 1 y 2)

* **Ejecución real:** Planificar dos semanas reales consecutivas y hacer ambas compras en el supermercado utilizando exclusivamente **Mise and Batch**, sin apoyo de listas paralelas en papel o mensajería.
* **Captura de aprendizaje:** Anotar cada fricción en el *Friction Log* manual (tiempos de alta, incomodidad en móvil, duplicados de ingredientes por nombres distintos) como insumo directo para el diseño del Slice 1.
* **Revisión de salida:** Evaluar la evidencia recogida frente al *Stage Gate* antes de abrir desarrollo del Slice 1.

## 4. Guardrails de Alcance y Reglas Críticas de Dominio

### 4.1. Frontera de Alcance (Incluido vs. Excluido Deliberadamente)

Al desarrollar con apoyo de IA es sencillo introducir complejidad prematura. La siguiente matriz fija el alcance exacto del Slice 0 y el slice destino de cada exclusión deliberada:

| Dimensión | Incluido en Slice 0 | Excluido Deliberadamente (Slice Destino) |
| :---- | :---- | :---- |
| **Hogar y acceso** | Modelo 1:N en datos con 2 perfiles fijos preconfigurados. | Registro, login e invitaciones por *Magic Link* PH-7 (Slice 3). |
| **Recetas e ingredientes** | CRUD básico (nombre + ingredientes), 7 unidades canónicas (unidades, gramos, kilos, mililitros, litros, cucharadas, al gusto) y cantidad obligatoria excepto en "al gusto". | Campos avanzados y revelación gradual (Slice 1); diccionario y autocompletado del hogar PH-2 (Slice 1); diálogo de propagación al editar o borrar recetas PH-1 (Slice 2). |
| **Planificación** | Horizonte fijo de 7 días x 4 huecos, asignación por toque, apilado PH-10, multiplicadores (0,5x, 1x, 2x) y etiqueta opcional de miembro. | Horizonte flexible de 14 días o personalizado, *Bottom Drawer* con *drag-and-drop* PH-3 y acción "Repetir en días" PH-4 (Slice 1); menú de ejemplo con 10 recetas (Slice 3). |
| **Lista y compra** | Lista única continua, conversión métrica automática g ↔ kg y ml ↔ l, ajuste manual de cantidad en ítems pendientes del menú (gestión mínima de despensa), ítems libres PH-6, tachado sincronizado en tiempo real y limpieza de comprados al crear un nuevo menú. | Pantalla intermedia de Revisión de Despensa (Slice 1); arquitectura *offline-first* integral PH-9, recálculo diferencial PH-5 y diagnósticos accionables de unidades incompatibles (Slice 2). |
| **Medición y avisos** | *Dogfooding* y *Friction Log* manual. | Notificaciones asíncronas PH-8, embudo de activación y botón de reporte integrado (Slice 3); *drop-off analytics* y seguimiento longitudinal de retención (Slice 4). |

### 4.2. Reglas Críticas de Dominio a Blindar desde el Día 1

Aunque la interfaz inicial sea austera, cinco decisiones de dominio deben nacer limpias para evitar refactorizaciones costosas en los siguientes slices:

* **Cardinalidad 1:N real en el modelo:** Aunque se inicialicen dos perfiles fijos, el hogar, los miembros y las etiquetas opcionales de platos deben modelarse para N adultos desde el primer día.
* **Semántica estricta de "al gusto":** No admite cantidad numérica, no se ve afectada por los multiplicadores (0,5x, 1x, 2x) y se consolida como una única entrada sin aritmética.
* **Diferenciación interna en la lista única:** Los ítems generados desde recetas del menú y los ítems libres manuales (PH-6) conviven en la misma vista, pero deben distinguirse internamente en persistencia para habilitar el recálculo diferencial del Slice 2 sin afectar a los añadidos manuales.
* **Conversión métrica determinista y convivencia de unidades incompatibles:** Sumar automáticamente unidades compatibles (gramos ↔ kilos y mililitros ↔ litros). Si dos recetas coinciden en nombre pero utilizan magnitudes no convertibles (por ejemplo, "200 g de queso" y "1 paquete de queso"), el motor las mantiene separadas sin fallar ni forzar equivalencias inventadas.
* **Limpieza por ciclo en lista continua:** Al crear un nuevo menú, se eliminan automáticamente los ítems marcados como comprados del ciclo anterior, manteniendo intactos los ítems que sigan pendientes.

### 4.3. Comportamientos Acordados y Casos Límite del Slice 0

Para evitar ambigüedades durante la construcción del *Walking Skeleton* sin adelantar complejidad de los siguientes slices, se establecen las siguientes reglas de comportamiento:

* **Bloqueo de edición y borrado de recetas en uso (hasta PH-1 en Slice 2):** Mientras una receta esté asignada a algún hueco del menú activo, no se puede editar ni eliminar del catálogo; el sistema muestra un aviso indicando que debe retirarse primero del menú. Para modificarla, se quita del menú activo, se edita en el catálogo, se vuelve a añadir y se regenera la lista de la compra.
* **Regeneración de la lista sobre un menú en curso (hasta PH-5 en Slice 2):** Al volver a generar la lista sobre el mismo menú, se sustituyen únicamente los ítems **pendientes procedentes de recetas** (sobrescribiendo también cualquier ajuste manual previo de cantidad sobre esos ítems pendientes), sin alterar los ítems **ya marcados como comprados** ni los **ítems libres manuales**.
* **Coincidencia de nombres, conversión métrica y decimales (hasta PH-2 en Slice 1):**
  * *Nombres:* La consolidación ignora mayúsculas, minúsculas y espacios al principio o al final (p. ej., "Tomate" y "tomate " se suman), pero singulares y plurales se mantienen separados hasta el Slice 1.
  * *Conversión métrica:* Los gramos pasan a kilos y los mililitros a litros a partir de 1000 (p. ej., 1250 g → 1,25 kg; 750 g se mantiene en gramos).
  * *Decimales:* Los valores generados por el multiplicador 0,5x se muestran con hasta dos decimales limpios sin redondear al alza (p. ej., 0,5 uds).
* **Ciclo de vida del menú único y limpieza de comprados:** Solo existe un menú activo de 7 días (lunes a domingo). Pulsar **"Nuevo menú"** pide confirmación, vacía los 28 huecos y borra automáticamente de la lista única todos los ítems marcados como **comprados** (tanto de recetas como manuales), conservando todos los **pendientes**.
* **Ítems libres manuales (PH-6):** Se introducen como texto libre (p. ej., "Papel higiénico", "2 bricks de leche") sin exigir unidad canónica ni cantidad numérica, y no se fusionan con ingredientes procedentes de recetas.
* **Presentación móvil del tablero semanal (hasta PH-3 en Slice 1):** El tablero de 7 días x 4 huecos se muestra en vista vertical por días (o pestañas de lunes a domingo) con las 4 franjas apiladas; cada hueco enseña sus platos con multiplicador y miembro opcional, más un botón **"+"** para añadir otro plato desde un selector rápido.
* **Ajuste manual de cantidad en ítems de menú (gestión mínima de despensa):** Cualquier miembro puede editar directamente en la lista la cantidad de un ítem pendiente procedente del menú que tenga cantidad numérica para descontar lo que ya tiene en casa (p. ej., reducir "Arroz — 1,2 kg" a "800 g" si ya hay 400 g en casa). La cantidad debe ser estrictamente mayor que cero (si ya hay el total en casa, se tacha como comprado), admite cambio entre unidades métricas compatibles (g ↔ kg y ml ↔ l) aplicando la regla de presentación automática, no aplica a ítems "al gusto" ni comprados (deben desmarcarse antes) y nunca modifica las recetas ni el menú.

## 5. Plan de Validación, Friction Log Manual y Criterio de Paso (Stage Gate)

Durante el Hito 0.5, la observación directa sustituye a la telemetría automatizada para validar deseabilidad y factibilidad técnica antes de avanzar al siguiente vertical slice:

* **Validación de factibilidad técnica del núcleo:** Comprobar en uso real que el modelo 1:N, el apilado con multiplicadores, la conversión métrica automática (g/kg y ml/l), los ingredientes "al gusto", el tachado sincronizado entre dispositivos y la limpieza entre ciclos funcionan sin ambigüedades ni desincronizaciones.
* **Friction Log manual (insumo directo para el Slice 1):** Registrar en el momento cada roce detectado durante el alta de recetas, el rellenado de los 28 huecos semanales desde el móvil o la compra en el supermercado (incluyendo duplicados de ingredientes por nombres distintos como "Tomate" y "tomates"), de forma que la evidencia empírica guíe el diseño exacto del Slice 1.

| Transición | Criterio Mínimo de Validación (Stage Gate) |
| :---- | :---- |
| **Slice 0 → Slice 1** | Haber completado al menos 2 ciclos reales y consecutivos (2 compras semanales completas en casa) utilizando exclusivamente el *Walking Skeleton* —incluyendo los ítems libres (PH-6)— sin recurrir en ningún momento a listas externas en papel o mensajería. |
