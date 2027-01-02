# Definición del Vertical Slice 0 (Walking Skeleton): Mise and Batch

*Especificación funcional y de dominio en lenguaje de negocio para validar el bucle central de valor en casa antes de tomar decisiones técnicas.*

## 1. Propósito, Contexto y Alcance del Slice 0

Este documento actúa como fuente única de verdad funcional para construir el **Slice 0 (Walking Skeleton)** de **Mise and Batch**. Su objetivo es traducir el Roadmap del Slice 0 (v2) en una exploración clara del dominio, sus reglas de negocio, sus casos de uso con criterios de aceptación verificables y el mapa de decisiones técnicas (ADRs) necesarias antes de redactar la especificación técnica.

### 1.1. Objetivo del corte

Poner en uso real en casa (*dogfooding*) el bucle completo **Receta → Menú Semanal → Lista de la Compra Única (con ítems libres) → Compra Compartida**, eliminando cualquier complejidad que no sea imprescindible para completar dos semanas reales de compra sin papel ni mensajería.

### 1.2. Frontera funcional (Incluido vs. Excluido)

| Área | Incluido en este Slice | Fuera de alcance (Slice destino) |
| :---- | :---- | :---- |
| **Acceso y hogar** | **Un hogar con capacidad para múltiples adultos (relación 1:N) inicializado con dos perfiles fijos preconfigurados y un selector rápido de perfil.** | **Registro, inicio de sesión e invitaciones por enlace mágico PH-7 (Slice 3).** |
| **Catálogo de recetas** | **Crear, consultar, editar y eliminar recetas con título, clasificación obligatoria en una o más franjas canónicas (`Desayuno`, `Almuerzo`, `Merienda`, `Cena`), ingredientes estructurados en 7 unidades canónicas e instrucciones en texto libre; filtrado del catálogo por franja de comida; bloqueo de edición y borrado mientras la receta esté en uso en el menú activo.** | **Otros campos opcionales avanzados como notas o etiquetas libres (Slice 1); buscador por texto libre (Slice 1); diccionario y autocompletado PH-2 (Slice 1); diálogo de propagación al editar o borrar recetas PH-1 (Slice 2).** |
| **Planificación semanal** | **Menú único activo de 7 días (lunes a domingo) con 4 franjas diarias, asignación por toque con selector rápido pre-filtrado por la franja del hueco (con opción de ver todas las recetas), apilado de múltiples recetas por hueco (PH-10), multiplicadores (0,5x, 1x, 2x) y asignación explícita N:M a uno o más miembros (por defecto todos los miembros del hogar).** | **Horizontes flexibles de 14 días o personalizados, bandeja inferior con arrastrar y soltar PH-3 y repetición rápida PH-4 (Slice 1); menú de ejemplo inicial (Slice 3).** |
| **Lista y compra** | **Lista única y continua, consolidación con conversión métrica automática (g ↔ kg, ml ↔ l), convivencia sin error de magnitudes incompatibles, ajuste manual de cantidad en ítems pendientes del menú (gestión mínima de despensa), ítems libres manuales (PH-6), tachado compartido en tiempo real, regeneración parcial y limpieza de comprados al abrir un nuevo menú.** | **Pantalla intermedia de Revisión de Despensa (Slice 1); operación completa sin conexión PH-9, recálculo diferencial PH-5 y diagnósticos accionables de unidades (Slice 2).** |
| **Aprendizaje y avisos** | **Observación directa en dos compras semanales reales y registro manual en Friction Log.** | **Notificaciones asíncronas PH-8, telemetría de activación y reporte integrado (Slice 3); analítica de abandono y retención longitudinal (Slice 4).** |

## 2. Exploración del Dominio (Lenguaje Ubicuo)

Para que el producto y el código hablen exactamente el mismo idioma desde el primer día, a continuación se definen los conceptos fundamentales del dominio del Slice 0 y sus relaciones.

### 2.1. Conceptos clave

* **Hogar:** Espacio compartido al que pertenecen los adultos que planifican y compran juntos, su catálogo de recetas, su menú activo y su lista de la compra única. Está concebido para albergar a dos o más miembros (cardinalidad 1:N), aunque en este slice nazca con dos perfiles fijos.

* **Miembro:** Cada uno de los adultos que pertenecen a un hogar, identificado por su nombre visible. Permite indicar quién está operando en el dispositivo y etiquetar opcionalmente platos individuales en el menú.

* **Franja de Comida:** Cada una de las 4 franjas canónicas diarias admitidas por la aplicación (**Desayuno**, **Almuerzo**, **Merienda** y **Cena**). Se utiliza tanto para estructurar los huecos del menú semanal como para clasificar y filtrar el catálogo de recetas.

* **Receta:** Preparación culinaria reutilizable perteneciente al catálogo del hogar. Se compone de un **título** identificativo en texto, un conjunto no vacío (`1..4`) de **franjas de comida** a las que pertenece, una lista de uno o más **ingredientes** estructurados y un bloque de texto con las **instrucciones** de preparación.

* **Ingrediente de Receta:** Cada componente necesario para preparar una receta base (equivalente a 1x). Se define por un nombre, una unidad elegida dentro del conjunto canónico y una cantidad positiva obligatoria, salvo cuando la unidad es "al gusto".

* **Unidad Canónica:** Conjunto cerrado de 7 medidas admitidas para los ingredientes de recetas: **unidades**, **gramos**, **kilos**, **mililitros**, **litros**, **cucharadas** y **al gusto**.

* **Menú Semanal Activo:** Planificación vigente del hogar para una semana fija de 7 días (de lunes a domingo). En el Slice 0 solo existe un menú activo a la vez.

* **Hueco de Comida:** Cada una de las 28 celdas del menú semanal, resultado de combinar un día de la semana (lunes a domingo) con una de las 4 franjas diarias (**Desayuno**, **Almuerzo**, **Merienda** y **Cena**). Un hueco puede estar vacío o contener varias recetas apiladas.

* **Asignación de Plato:** Presencia concreta de una receta dentro de un hueco del menú. Incluye la referencia a la receta, el **multiplicador** elegido sobre la receta base (**0,5x** media receta, **1x** ración base o **2x** lote doble) y la relación explícita **N:M** con el conjunto no vacío (`1..N`) de **miembros** del hogar a los que corresponde ese plato (cuando el plato es compartido por toda la casa, se asocia a todos los miembros del hogar).

* **Lista de la Compra Única:** Lista continua del hogar donde conviven los productos pendientes de comprar y los ya tachados durante el ciclo en curso. No se crea una lista nueva por cada semana; evoluciona de forma continua entre ciclos.

* **Ítem de Menú:** Línea de la lista de la compra generada automáticamente a partir de la consolidación de los ingredientes del menú semanal activo. Conserva su naturaleza diferenciada de los ítems añadidos manualmente y, cuando tiene cantidad numérica y está pendiente, permite ajustar su cantidad manualmente para descontar lo que ya hay en la despensa.

* **Ítem Libre (Manual):** Línea añadida directamente por cualquier miembro del hogar como texto libre para cubrir necesidades fuera del menú (papel higiénico, detergente, básicos domésticos). Convive visualmente en la misma lista, pero mantiene un origen distinto al de los ítems de menú.

### 2.2. Relaciones e invariantes del dominio

* Un **Hogar** tiene uno o más **Miembros**, un catálogo de **Recetas**, un único **Menú Semanal Activo** y una única **Lista de la Compra**.

* Una **Receta** debe tener un **título** no vacío, al menos una **franja de comida** (`1..4` de las 4 franjas canónicas) y al menos un ingrediente válido; no puede existir una receta sin franjas ni sin ingredientes. Las **instrucciones** son un texto libre opcional para no frenar el alta de preparaciones sencillas. La clasificación por franja orienta y filtra el catálogo y el selector del tablero semanal, pero no prohíbe asignar una receta a una franja distinta si el hogar lo desea.

* Un **Ingrediente** con unidad distinta de "al gusto" exige siempre una cantidad estrictamente mayor que cero; un ingrediente con unidad "al gusto" nunca tiene cantidad numérica.

* Una **Receta** asignada a uno o más huecos del menú activo queda protegida frente a edición y eliminación hasta que se retire de todos esos huecos.

* Un **Hueco** puede contener cero, una o varias **Asignaciones de Plato**, pudiendo incluso repetirse una misma receta en el mismo hueco (por ejemplo, una ración para un miembro y media para otro). Toda **Asignación de Plato** debe estar asociada al menos a un **Miembro** del hogar (`1..N`).

* En la **Lista de la Compra Única**, cada línea tiene exactamente un estado (**pendiente** o **comprado**) y exactamente un origen (**procedente del menú** o **ítem libre manual**).

## 3. Reglas de Negocio y Consolidación

Las siguientes reglas gobiernan el comportamiento del núcleo y deben mantenerse invariables ante cualquier interacción.

### 3.1. Escalado por multiplicadores y semántica de "al gusto"

* Al asignar una receta a un hueco, sus ingredientes numéricos se multiplican por **0,5** (media receta), **1** (receta base) o **2** (lote doble).

* Los valores resultantes con decimales (por ejemplo, al aplicar 0,5x sobre 1 unidad o sobre 3 cucharadas) se conservan y muestran con hasta dos decimales limpios, sin redondear al alza (p. ej., **0,5 unidades**, **1,5 cucharadas**; si es exacto, **2 unidades** sin ceros sobrantes).

* Los ingredientes marcados como **"al gusto"** ignoran cualquier multiplicador: tanto en 0,5x como en 2x siguen representándose simplemente como "al gusto", sin cantidad numérica.

### 3.2. Agrupación y coincidencia de nombres

* Al consolidar el menú, dos ingredientes se consideran el mismo si su nombre coincide tras ignorar mayúsculas, minúsculas y espacios en blanco al principio o al final (por ejemplo, "Tomate", "tomate" y " tomate " se agrupan en una sola entrada).

* Las variantes por singular/plural, acentos distintos o matices (como "Tomate" y "Tomates", o "Tomate" y "Tomate pera") se mantienen separadas en este slice y se registrarán en el *Friction Log* como evidencia para el diccionario del Slice 1.

* El nombre visible en la lista consolidada conserva una presentación limpia del nombre introducido por el hogar.

### 3.3. Conversión métrica automática y convivencia de magnitudes incompatibles

* **Peso (gramos y kilos):** Todas las apariciones de un mismo ingrediente en gramos y kilos se convierten a una base común y se suman. Si el total acumulado es inferior a 1000 gramos, se muestra en **gramos** (p. ej., 750 g); a partir de 1000 gramos inclusive, se muestra en **kilos** con hasta dos decimales limpios (p. ej., 1000 g → 1 kg; 1250 g → 1,25 kg).

* **Volumen (mililitros y litros):** Sigue exactamente la misma regla: inferior a 1000 mililitros se muestra en **mililitros** (p. ej., 500 ml); desde 1000 mililitros inclusive se muestra en **litros** (p. ej., 1,5 l).

* **Resto de unidades homogéneas:** Las cantidades en **unidades** se suman entre sí y las **cucharadas** se suman entre sí.

* **Unidades "al gusto":** Si un ingrediente aparece varias veces como "al gusto", se consolida en una única línea "al gusto" sin ninguna operación aritmética.

* **Magnitudes incompatibles:** Si un mismo ingrediente aparece en el menú con unidades que no pertenecen a la misma magnitud convertible (por ejemplo, "200 gramos de queso" y "2 unidades de queso", o "100 mililitros de aceite" y "2 cucharadas de aceite", o "500 gramos de sal" y "sal al gusto"), el sistema nunca falla ni inventa equivalencias: mantiene una línea separada por cada magnitud o tipo incompatible.

### 3.4. Regeneración de la lista en un menú en curso

* El hogar puede ajustar el menú después de haber generado la lista y volver a pulsar "Generar lista".

* Al regenerar sobre el menú activo:

  * Se recalculan desde cero y se sustituyen los **ítems pendientes procedentes del menú** (sobrescribiendo también cualquier ajuste manual previo de cantidad sobre esos ítems pendientes, al no existir aún recálculo diferencial PH-5).

  * Se eliminan también los **ítems de menú ya marcados como comprados** cuya clave (`nombre normalizado + familia de unidad`) ya no esté presente en el menú activo (por ejemplo, al retirar el único plato que aportaba ese ingrediente o al cambiar a una magnitud incompatible).

  * Los **ítems de menú ya marcados como comprados** cuya clave sí siga presente en el menú activo se conservan intactos en comprados y **no se duplican** en pendientes (sin recálculo diferencial de cantidades ni avisos de sobrante, diferidos a PH-5 en el Slice 2).

  * Los **ítems libres manuales** (pendientes o comprados) nunca se modifican ni se eliminan al regenerar.

  * Los ítems libres manuales jamás se fusionan con ingredientes procedentes de recetas aunque compartan texto similar.

### 3.5. Protección de recetas en uso

* Si una receta figura asignada en al menos un hueco del menú activo, ni su título, ni sus ingredientes ni sus instrucciones pueden editarse y la receta no puede eliminarse.

* El sistema informa al usuario de forma clara que debe retirarla primero del menú activo para poder editarla o borrarla.

### 3.6. Ciclo de vida del menú único y limpieza entre ciclos

* Al iniciar un **"Nuevo menú"**, el sistema solicita confirmación explícita para evitar vaciados accidentales.

* Al confirmar:

  * Se vacían las 28 celdas del menú semanal activo.

  * Se eliminan automáticamente de la lista única todos los ítems marcados como **comprados** (tanto de origen menú como ítems libres manuales).

  * Todos los ítems que seguían **pendientes** permanecen en la lista para la siguiente compra.

### 3.7. Ajuste manual de cantidad en ítems de menú (gestión mínima de despensa)

* Cualquier miembro del hogar puede editar directamente en la lista la cantidad de un **ítem de menú pendiente** que tenga cantidad numérica, con el fin de descontar lo que ya tiene en la despensa (por ejemplo, reducir "Arroz — 1,2 kilos" a "800 gramos" si ya dispone de 400 gramos en casa).

* La nueva cantidad introducida debe ser estrictamente mayor que cero. Si el hogar ya dispone del total necesario en casa, simplemente marca el ítem como comprado.

* En magnitudes métricas convertibles (gramos ↔ kilos y mililitros ↔ litros), el usuario puede indicar la cantidad ajustada en cualquiera de las dos unidades compatibles de esa magnitud, aplicando automáticamente la regla de presentación métrica (menos de 1000 en gramos/mililitros; 1000 o más en kilos/litros, con hasta dos decimales limpios). No se permite cambiar un ítem a una magnitud incompatible.

* Los ítems con unidad **"al gusto"** no admiten edición numérica, y los ítems ya marcados como **comprados** deben desmarcarse antes de poder ajustar su cantidad.

* Este ajuste afecta exclusivamente a la línea de la lista de la compra en curso: nunca modifica las recetas del catálogo ni las asignaciones del menú semanal.

## 4. Casos de Uso y Criterios de Aceptación

Cada caso de uso describe una acción completa del usuario en lenguaje de negocio junto con sus escenarios verificables (*Dado / Cuando / Entonces*) que servirán como base directa para la especificación de pruebas.

### CU-01: Seleccionar el perfil activo del hogar

**Descripción:** Permite a cada miembro elegir con cuál de los dos perfiles preconfigurados del hogar está operando en su dispositivo, sin necesidad de contraseña ni registro. El perfil elegido queda recordado en ese dispositivo y puede cambiarse en cualquier momento.

* **Escenario 1.1 — Selección inicial de perfil:** *Dado* que el hogar tiene dos perfiles fijos configurados (por ejemplo, Miembro A y Miembro B) y el dispositivo aún no tiene un perfil seleccionado, *cuando* el usuario abre la aplicación y elige Miembro A, *entonces* accede al flujo principal operando como Miembro A y esa elección se mantiene al reabrir la aplicación.

* **Escenario 1.2 — Cambio rápido de perfil:** *Dado* que el dispositivo está operando como Miembro A, *cuando* el usuario cambia de perfil a Miembro B desde el selector rápido, *entonces* la sesión local pasa a operar como Miembro B sin perder ningún dato del catálogo, el menú ni la lista.

### CU-02: Crear una receta en el catálogo del hogar

**Descripción:** Permite dar de alta una nueva receta con su título, una o más franjas de comida canónicas (`1..4`), su lista de ingredientes estructurados usando las 7 unidades canónicas y sus instrucciones en texto libre.

* **Escenario 2.1 — Alta válida con franjas, ingredientes numéricos, "al gusto" e instrucciones:** *Dado* que el usuario está en el formulario de nueva receta, *cuando* introduce el título "Tortilla de patatas", selecciona las franjas "Almuerzo" y "Cena", los ingredientes "Patata — 500 gramos", "Huevo — 4 unidades" y "Sal — al gusto" y las instrucciones "Freír las patatas, batir los huevos, mezclar y cuajar en sartén" y guarda, *entonces* la receta queda disponible en el catálogo compartido del hogar para todos sus miembros con ambas franjas asignadas.

* **Escenario 2.2 — Rechazo por datos obligatorios incompletos:** *Dado* que el usuario intenta guardar una receta sin título, sin ninguna franja de comida seleccionada o sin ningún ingrediente, *cuando* confirma el guardado, *entonces* el sistema impide guardar e indica qué campo obligatorio falta.

* **Escenario 2.3 — Validación de cantidad numérica:** *Dado* que el usuario añade un ingrediente con una unidad distinta de "al gusto" (por ejemplo, gramos) y deja la cantidad vacía, en cero o negativa, *cuando* intenta guardar la receta, *entonces* el sistema rechaza el ingrediente exigiendo una cantidad positiva.

* **Escenario 2.4 — Restricción estricta de "al gusto":** *Dado* que el usuario selecciona la unidad "al gusto" para un ingrediente, *cuando* completa ese ingrediente, *entonces* no se solicita ni permite introducir cantidad numérica y el ingrediente se guarda solo con nombre y la unidad "al gusto".

### CU-03: Consultar, editar y eliminar recetas del catálogo

**Descripción:** Permite revisar las recetas existentes del hogar, modificarlas o eliminarlas, protegiendo la integridad del menú activo cuando la receta está asignada.

* **Escenario 3.1 — Edición de una receta libre:** *Dado* que la receta "Ensalada mixta" existe en el catálogo y no está asignada a ningún hueco del menú activo, *cuando* el usuario cambia su título, actualiza sus franjas de comida, modifica sus ingredientes o actualiza sus instrucciones y guarda, *entonces* el catálogo refleja inmediatamente la versión actualizada para todo el hogar.

* **Escenario 3.2 — Eliminación de una receta libre:** *Dado* que la receta "Sopa rápida" no está asignada a ningún hueco del menú activo, *cuando* el usuario solicita eliminarla y confirma, *entonces* desaparece del catálogo del hogar.

* **Escenario 3.3 — Bloqueo de edición y borrado de receta en uso:** *Dado* que la receta "Lentejas" está asignada al menos a un hueco del menú activo, *cuando* el usuario intenta editarla o eliminarla desde el catálogo, *entonces* el sistema bloquea la acción y muestra un aviso indicando que primero debe retirarla del menú activo.

* **Escenario 3.4 — Filtrado del catálogo por franja de comida:** *Dado* un catálogo con recetas asignadas a distintas franjas (por ejemplo, "Tostadas" en Desayuno, "Lentejas" en Almuerzo y "Tortilla" en Almuerzo y Cena), *cuando* el usuario selecciona el filtro "Almuerzo", *entonces* solo se muestran "Lentejas" y "Tortilla"; si selecciona una franja sin recetas (por ejemplo, "Merienda"), el sistema informa que no hay recetas para esa franja y ofrece volver a ver todas.

### CU-04: Asignar y apilar recetas en el tablero semanal (PH-10)

**Descripción:** Permite planificar cualquiera de los 28 huecos de la semana asignando una o varias recetas coexistentes, abriendo el selector rápido pre-filtrado por la franja del hueco (con opción a un toque de ver todas las recetas), eligiendo su multiplicador y el conjunto no vacío (`1..N`) de miembros al que va dirigido ese plato (por defecto todos los miembros del hogar = plato compartido).

* **Escenario 4.1 — Asignación básica compartida con multiplicador por defecto:** *Dado* que el hueco "Lunes — Almuerzo" está vacío, *cuando* el usuario pulsa añadir y selecciona "Lentejas" con multiplicador 1x manteniendo seleccionados todos los miembros del hogar, *entonces* la receta aparece asignada en "Lunes — Almuerzo" como plato compartido de ración base vinculado a todos los miembros del hogar.

* **Escenario 4.2 — Apilado de platos distintos en un mismo hueco:** *Dado* que "Martes — Desayuno" ya contiene "Tostada de aguacate (1x)" etiquetada para Miembro A, *cuando* se añade "Cereales con leche (0,5x)" etiquetada para Miembro B en ese mismo hueco, *entonces* ambas recetas coexisten apiladas en "Martes — Desayuno" con su multiplicador y etiqueta correspondientes sin sobrescribirse.

* **Escenario 4.3 — Lote doble para batch cooking:** *Dado* que el usuario asigna "Pollo al horno" al hueco "Miércoles — Cena" seleccionando multiplicador 2x, *cuando* guarda la asignación, *entonces* el plato queda visible en el tablero indicando 2x y sus cantidades numéricas se duplicarán al generar la lista.

### CU-05: Desasignar recetas del tablero semanal

**Descripción:** Permite retirar una asignación concreta de un hueco del menú sin eliminar la receta del catálogo ni tocar otras recetas apiladas en el mismo hueco.

* **Escenario 5.1 — Retirada selectiva en un hueco apilado:** *Dado* que "Martes — Desayuno" contiene dos platos apilados ("Tostada" y "Cereales"), *cuando* el usuario elimina la asignación de "Cereales", *entonces* "Tostada" permanece intacta en el hueco y "Cereales" sigue disponible en el catálogo.

* **Escenario 5.2 — Liberación de receta para editar o borrar:** *Dado* que "Lentejas" solo estaba asignada en "Lunes — Almuerzo", *cuando* se retira de ese hueco, *entonces* la receta vuelve a estar habilitada para editarse o eliminarse desde el catálogo.

### CU-06: Generar y regenerar la lista de la compra consolidada

**Descripción:** Traduce todas las asignaciones del menú semanal activo en líneas consolidadas dentro de la lista única del hogar, aplicando escalado, normalización básica y conversión métrica.

* **Escenario 6.1 — Consolidación con multiplicadores y conversión métrica:** *Dado* un menú que incluye "Arroz — 600 gramos" (1x), "arroz — 0,5 kilos" (1x) y "Arroz — 200 gramos" (2x), *cuando* el usuario genera la lista de la compra, *entonces* aparece una sola línea pendiente de "Arroz" con cantidad "1,5 kilos".

* **Escenario 6.2 — Consolidación por debajo del umbral métrico y decimales limpios:** *Dado* un menú con "Leche — 500 mililitros" (0,5x) y "Leche — 500 mililitros" (1x), más "Aguacate — 1 unidad" (0,5x), *cuando* se genera la lista, *entonces* aparece "Leche — 750 mililitros" y "Aguacate — 0,5 unidades".

* **Escenario 6.3 — Consolidación de "al gusto":** *Dado* un menú con dos recetas que incluyen "Sal — al gusto" (una en 0,5x y otra en 2x), *cuando* se genera la lista, *entonces* aparece una única línea "Sal — al gusto" sin cantidad numérica.

* **Escenario 6.4 — Convivencia de unidades incompatibles:** *Dado* un menú con "Queso — 200 gramos" en una receta y "Queso — 2 unidades" en otra, *cuando* se genera la lista, *entonces* la lista se genera sin error mostrando dos líneas separadas ("Queso — 200 gramos" y "Queso — 2 unidades").

* **Escenario 6.5 — Regeneración limpiando ítems de menú obsoletos (pendientes y comprados) y respetando comprados vigentes y libres:** *Dado* un menú con "Ensalada" ("Tomate — 1 kilo", ya marcado como comprado) y "Sofrito" ("Cebolla — 2 unidades" pendiente y "Pimiento — 1 unidad" ya marcado como comprado), más los ítems libres "Papel higiénico" (pendiente) y "Jabón" (comprado), *cuando* se retira "Sofrito" del menú, se añade "Salteado" ("Ajo — 3 unidades") y se pulsa regenerar lista, *entonces* tanto "Cebolla" (pendiente obsoleto) como "Pimiento" (comprado obsoleto) desaparecen, aparece "Ajo — 3 unidades" pendiente, "Tomate" (comprado aún presente en el menú) se conserva como comprado sin duplicarse en pendientes, y ambos ítems libres ("Papel higiénico" y "Jabón") permanecen intactos.

### CU-07: Añadir y gestionar ítems libres manuales (PH-6)

**Descripción:** Permite incorporar a la lista única cualquier básico doméstico o producto suelto mediante texto libre, sin pasar por una receta ni exigir unidades canónicas.

* **Escenario 7.1 — Alta rápida de ítem libre:** *Dado* que el usuario está en la lista de la compra, *cuando* escribe "Papel higiénico" y pulsa añadir, *entonces* aparece inmediatamente en la lista de pendientes como ítem libre sin pedir unidad ni cantidad.

* **Escenario 7.2 — No fusión con ingredientes del menú:** *Dado* que la lista contiene "Leche — 1 litro" procedente del menú, *cuando* el usuario añade manualmente el ítem libre "Leche desnatada" o "Leche", *entonces* el ítem libre se mantiene como una línea independiente y nunca se suma al ítem del menú.

* **Escenario 7.3 — Eliminación de ítem libre:** *Dado* que existe un ítem libre añadido por error, *cuando* el usuario lo elimina, *entonces* desaparece de la lista para todos los miembros del hogar.

### CU-08: Marcar y desmarcar productos en compra compartida

**Descripción:** Permite a uno o varios miembros tachar productos conforme los meten en la cesta o desmarcarlos si se equivocaron, manteniendo la vista sincronizada entre dispositivos.

* **Escenario 8.1 — Tachado y desmarcado básico:** *Dado* un producto pendiente en la lista única, *cuando* Miembro A lo marca como comprado, *entonces* pasa a mostrarse como comprado; si vuelve a tocarlo, regresa al estado pendiente.

* **Escenario 8.2 — Compra simultánea en dos dispositivos:** *Dado* que Miembro A y Miembro B tienen abierta la lista en sus teléfonos, *cuando* Miembro A tacha "Tomates" y Miembro B tacha "Papel higiénico" en instantes cercanos, *entonces* ambos teléfonos reflejan los dos productos como comprados en cuestión de segundos sin sobrescribir ni perder ninguno de los dos marcados.

### CU-09: Iniciar un nuevo menú semanal con limpieza de comprados

**Descripción:** Cierra el ciclo de planificación anterior, vacía el tablero de los 7 días y limpia únicamente los productos que ya se compraron, arrastrando lo pendiente al siguiente ciclo.

* **Escenario 9.1 — Cancelación ante confirmación:** *Dado* un menú semanal con platos asignados, *cuando* el usuario pulsa "Nuevo menú" y cancela en el aviso de confirmación, *entonces* ni el menú ni la lista sufren cambios.

* **Escenario 9.2 — Confirmación y limpieza selectiva de ciclo:** *Dado* un menú con varios platos y una lista que tiene 3 ítems marcados como comprados (2 de menú y 1 libre) y 2 ítems pendientes (1 de menú y 1 libre), *cuando* el usuario pulsa "Nuevo menú" y confirma, *entonces* los 28 huecos del menú quedan vacíos, los 3 ítems comprados desaparecen de la lista y los 2 ítems pendientes permanecen disponibles en la lista.

### CU-10: Ajustar la cantidad de un ítem de menú en la lista (gestión mínima de despensa)

**Descripción:** Permite modificar manualmente la cantidad de un producto pendiente generado desde el menú para comprar solo lo que falta respecto a lo que ya hay en casa.

* **Escenario 10.1 — Ajuste de cantidad con conversión métrica:** *Dado* que la lista de la compra tiene el ítem de menú pendiente "Arroz — 1,2 kilos" y en casa ya hay 400 gramos, *cuando* el usuario edita el ítem indicando "800 gramos" (o "0,8 kilos") y guarda, *entonces* la lista muestra "Arroz — 800 gramos" para todos los miembros del hogar, sin alterar las recetas del catálogo ni el menú activo.

* **Escenario 10.2 — Rechazo de cantidad inválida:** *Dado* un ítem de menú pendiente con cantidad numérica, *cuando* el usuario intenta guardar una cantidad vacía, cero o negativa, *entonces* el sistema rechaza el cambio exigiendo una cantidad positiva.

* **Escenario 10.3 — Restricción en ítems "al gusto" y comprados:** *Dado* un ítem de menú "Sal — al gusto" o un ítem ya marcado como comprado, *cuando* el usuario interactúa con él en la lista, *entonces* no se permite editar su cantidad numérica (si está comprado, debe desmarcarse primero).

* **Escenario 10.4 — Regeneración tras ajuste manual (límite del Slice 0):** *Dado* que "Arroz" fue ajustado manualmente a "800 gramos" y continúa pendiente, *cuando* el usuario vuelve a pulsar "Generar lista" desde el menú activo, *entonces* el ítem pendiente se recalcula desde el menú volviendo a "1,2 kilos".

## 5. Expectativas de Sincronización y Colaboración

Aunque la arquitectura *offline-first* completa (PH-9) se aborda en el Slice 2, el Slice 0 debe ofrecer una experiencia compartida creíble durante las dos compras reales en casa:

* **Visibilidad compartida casi inmediata:** Cuando un miembro crea una receta, añade un plato al menú, agrega un ítem libre o tacha un producto en el supermercado, el cambio debe aparecer en el teléfono del otro miembro en pocos segundos de forma automática, sin necesidad de cerrar y volver a abrir la aplicación ni recargar manualmente.

* **Independencia en el tachado concurrente:** Si ambos miembros tachan productos distintos de la lista a la vez, ambos cambios deben conservarse sin que una actualización pise la del otro.

* **Persistencia duradera:** Cerrar la aplicación o cambiar de perfil en un dispositivo nunca debe hacer perder recetas, asignaciones del menú, ítems libres ni el estado de compra.

* **Degradación honesta ante falta de conexión (límite conocido del Slice 0):** Dado que la operación completa sin cobertura llega en el Slice 2, si en el Slice 0 un cambio no puede sincronizarse temporalmente por pérdida de señal, el usuario debe percibir claramente que no hay conexión o que el cambio está pendiente, evitando dar una falsa sensación de guardado fallido silencioso. Cualquier incidencia de cobertura real durante la compra se documentará en el *Friction Log*.

## 6. Flujo Funcional y Vistas Mínimas del Slice 0

La experiencia del Slice 0 se articula en **cuatro vistas mínimas**, accesibles desde una navegación directa pensada para usarse cómodamente en móvil con una mano, sin flujos de bienvenida ni pantallas de ajustes innecesarias.

### 6.1. Vista 1: Selector de Perfil del Hogar

* **Propósito:** Identificar qué miembro del hogar está utilizando ese teléfono.

* **Qué ve y hace el usuario:** Al abrir por primera vez en un dispositivo, elige entre los perfiles preconfigurados del hogar (dos inicialmente). Una vez elegido, la aplicación recuerda la selección y ofrece un acceso rápido discreto para cambiar de perfil si fuera necesario.

* **Relación con el dominio:** Conecta con *Hogar* y *Miembro*.

### 6.2. Vista 2: Catálogo y Formulario de Recetas

* **Propósito:** Mantener el inventario vivo de recetas caseras con ingredientes estructurados.

* **Qué ve y hace el usuario:** Ve una barra horizontal fija de chips de filtro con contadores (`Todas`, `Desayuno`, `Almuerzo`, `Merienda`, `Cena`), un listado alfabético de las recetas que coinciden con la franja seleccionada (mostrando título, resumen de franjas y número de ingredientes) y un botón claro para añadir una nueva receta (que preselecciona la franja si hay un filtro activo). Si una franja no tiene recetas, se muestra un aviso específico con acción para volver a ver todas. Al abrir una receta puede ver su título, sus franjas de comida, sus ingredientes y sus instrucciones y, si no está asignada al menú activo, editarla o eliminarla; si está en uso, ve el aviso de bloqueo. El formulario solicita el título de la receta, un selector multi-opción de las 4 franjas canónicas, filas de ingredientes (nombre, unidad de las 7 canónicas y cantidad, ocultando o desactivando la cantidad cuando se elige "al gusto") y un campo de texto libre para las instrucciones.

* **Relación con el dominio:** Conecta con *Receta*, *Franja de Comida*, *Ingrediente de Receta* y *Unidad Canónica*.

### 6.3. Vista 3: Tablero Semanal (7 días x 4 huecos)

* **Propósito:** Componer el menú semanal entre los miembros del hogar sin gestos complejos.

* **Qué ve y hace el usuario:** Recorre los 7 días (lunes a domingo) mediante una lista vertical por días o selector superior por día, mostrando las 4 franjas (Desayuno, Almuerzo, Merienda, Cena) apiladas. Cada hueco enseña los platos asignados con su multiplicador (0,5x, 1x, 2x) y los miembros asignados (mostrándose como compartido si incluye a todos los miembros del hogar), una acción directa para retirar cada plato y un botón "+" para añadir otro plato abriendo un selector rápido del catálogo pre-filtrado por la franja del hueco (con opción a un toque para ver todas las recetas). Dispone de dos acciones principales claras: **"Generar lista"** (o regenerar) y **"Nuevo menú"** (con confirmación).

* **Relación con el dominio:** Conecta con *Menú Semanal Activo*, *Hueco de Comida*, *Asignación de Plato*, *Receta* y *Miembro*.

### 6.4. Vista 4: Lista de la Compra Única

* **Propósito:** Ejecutar la compra completa en el supermercado y capturar básicos del hogar desde un único sitio.

* **Qué ve y hace el usuario:** Dispone de un campo rápido en la parte superior para añadir ítems libres en texto plano y un listado único dividido visualmente (o separado de forma clara) entre productos **pendientes** y productos **comprados**. Cada línea muestra el nombre del producto y, cuando procede de recetas, su cantidad consolidada con unidad (o "al gusto"). Un toque marca o desmarca el producto al instante; en los ítems pendientes procedentes del menú con cantidad numérica puede editar directamente su cantidad para descontar lo que ya hay en casa, y los ítems libres permiten además borrarse si se añadieron por error.

* **Relación con el dominio:** Conecta con *Lista de la Compra Única*, *Ítem de Menú* e *Ítem Libre*.

## 7. Secuencia de Entrega, Definition of Done e Índice de ADRs

### 7.1. Secuencia de entrega por micro-hitos

La construcción se ejecuta de forma estrictamente incremental en tres micro-hitos técnicos (del Hito 0.1 al 0.3), validando cada uno de extremo a extremo antes de iniciar el siguiente:

1. **Hito 0.1 — Cimientos 1:N y Catálogo Mínimo:** Cubre CU-01, CU-02 y CU-03 (excepto bloqueo por menú, que se activa al existir el tablero en el Hito 0.2). Entrega funcional en los dos móviles de casa.

2. **Hito 0.2 — Tablero Semanal y Apilado (PH-10):** Cubre CU-04, CU-05 y activa el bloqueo de edición/borrado en uso de CU-03. Permite planificar una semana completa desde el móvil.

3. **Hito 0.3 — Consolidación, Lista Única e Ítems Libres (PH-6):** Cubre CU-06, CU-07, CU-08, CU-09 y CU-10. Cierra el bucle completo de extremo a extremo y habilita el paso a los Hitos 0.4 (preparación) y 0.5 (*dogfooding* real).

### 7.2. Definition of Done (DoD) del Slice 0

El Slice 0 se considera listo para iniciar el *dogfooding* (Hito 0.4) únicamente cuando se cumplen todas las condiciones siguientes:

* **Cobertura completa de casos de uso:** Todos los escenarios de aceptación de CU-01 a CU-10 están verificados mediante pruebas automatizadas en la lógica de negocio y comprobados manualmente en los dos teléfonos reales de casa.

* **Integridad de las reglas de dominio:** Se han validado los 5 blindajes del día 1 (modelo 1:N, "al gusto", diferenciación interna de ítems libres, conversión métrica + magnitudes incompatibles y limpieza selectiva entre ciclos).

* **Respeto estricto del alcance:** No se ha introducido ninguna funcionalidad excluida del Slice 0 (sin pantallas de login, sin campos avanzados de receta, sin Revisión de Despensa, sin notificaciones ni telemetría).

* **Operación real en dos dispositivos:** Ambos teléfonos acceden al mismo hogar preconfigurado, reflejan cambios y tachados en tiempo real y completan un ciclo simulado íntegro sin intervención manual en datos.

* **Herramienta de aprendizaje lista:** El *Friction Log* manual está creado y accesible para empezar a anotar roces durante la carga de recetas y las dos semanas de compra real.

### 7.3. Índice Exhaustivo de ADRs Requeridos antes de la Especificación Técnica

Antes de bajar este documento a una especificación técnica detallada y comenzar la implementación, se deberán redactar y aprobar en el repositorio los siguientes **Registros de Decisiones de Arquitectura (ADRs)**. El seguimiento de su estado y enlaces vive en [docs/adrs/README.md](../adrs/README.md). Cada ADR analiza alternativas, fija una decisión explícita y documenta sus implicaciones para el Slice 0 y los slices futuros:

| ID | Título del ADR | Qué debe analizar y decidir | Por qué es crítico antes de la Especificación Técnica |
| :---- | :---- | :---- | :---- |
| **ADR-001** | **Arquitectura General y Límites de Capas** | Forma de la aplicación (aplicación única vs. cliente y servidor separados), arquitectura interna por capas (dominio puro desacoplado de interfaz e infraestructura), organización por *vertical slices* y reglas de dependencia. | Define la estructura esqueleto del código y asegura que las reglas de negocio puedan probarse de forma aislada y evolucionar sin deuda hacia los Slices 1–4. |
| **ADR-002** | **Stack Tecnológico y Plataforma de Cliente** | Lenguaje, framework de interfaz y formato de ejecución en móvil (app nativa/multiplataforma vs. web móvil/PWA), evaluando productividad con IA, soporte táctil y futura interacción avanzada (arrastrar y soltar en Slice 1). | Condiciona todo el ecosistema de librerías, herramientas de desarrollo y contratos técnicos de la especificación. |
| **ADR-003** | **Persistencia y Diseño del Almacenamiento** | Motor de base de datos, modelo físico de colecciones o tablas para la cardinalidad 1:N, representación de recetas/ingredientes, diferenciación interna de ítems de menú frente a ítems libres y estrategia de evolución de esquema. | Garantiza que el almacenamiento del Slice 0 no requiera migraciones destructivas al introducir PH-1, PH-2, PH-5 o múltiples hogares en Slice 3. |
| **ADR-004** | **Sincronización en Tiempo Real, Concurrencia y Camino a Offline-First** | Mecanismo de sincronización entre dispositivos para el Slice 0, resolución de escrituras simultáneas en la lista y el tablero, comportamiento ante cortes breves de red y cómo esta base facilita la arquitectura *offline-first* integral (PH-9) en Slice 2. | Evita elegir una tecnología de sincronización que bloquee o encarezca drásticamente el requisito *offline-first* del Slice 2. |
| **ADR-005** | **Arquitectura de Presentación, Navegación y Gestión de Estado** | Patrón de gestión de estado en cliente, reactividad frente a cambios remotos, navegación entre las 4 vistas mínimas, diseño del formulario dinámico de ingredientes y persistencia local del perfil activo seleccionado. | Establece convenciones uniformes para que la IA genere pantallas consistentes y fáciles de probar y mantener. |
| **ADR-006** | **Modelo de Acceso de Dogfooding y Preparación para Autenticación (PH-7)** | Cómo proteger el entorno de uso propio sin pantalla de login (reglas de acceso mínimas, gestión de configuración y secretos) y cómo modelar la identidad del hogar y los miembros para integrar autenticación e invitaciones por enlace mágico en Slice 3. | Evita exponer datos innecesariamente durante el *dogfooding* y previene reescribir el modelo de pertenencia al abrir el producto a terceros. |
| **ADR-007** | **Estrategia de Pruebas (BDD, TDD) y Guardrails de Calidad** | Pirámide de pruebas del proyecto, framework de tests unitarios de dominio, enfoque BDD ejecutable para los casos de uso CU-01 a CU-10, pruebas de integración con persistencia, pruebas de interfaz, linters y verificación automatizada de reglas arquitectónicas. | Fija el flujo TDD/BDD desde el primer commit y proporciona una red de seguridad objetiva para validar el código generado con IA. |
| **ADR-008** | **Entorno Local, Datos Iniciales (Seed) y Distribución a Dispositivos** | Flujo de ejecución local, emuladores o entorno de pruebas, mecanismo idempotente para inicializar el hogar 1:N y los 2 perfiles fijos (*seed*), y canal de despliegue/actualización rápida en los dos teléfonos reales de casa. | Garantiza poder poner el Hito 0.1 en los móviles reales desde el primer día sin fricción operativa ni datos inconsistentes. |
| **ADR-009** | **Manejo de Errores, Validaciones y Diagnóstico Mínimo** | Estrategia uniforme para propagar errores de dominio hacia la interfaz (validaciones de ingredientes, bloqueos de recetas en uso, fallos de red) y registro básico de errores técnicos sin adelantar telemetría de producto. | Evita fallos silenciosos durante la compra real y estandariza cómo cada capa comunica incidencias al usuario. |
| **ADR-010** | **Estructura del Repositorio y Flujo de Trabajo Asistido con IA** | Organización de carpetas y documentación viva en el repositorio, artefactos de contexto y guardrails para agentes de IA (evitando sobre-ingeniería fuera del Slice 0), convención de commits y cadencia de integración por micro-hito. | Maximiza la calidad y previsibilidad del desarrollo asistido por IA manteniendo alineado el repositorio con el plan de vertical slices. |
