# Plan de Entrega por Vertical Slices: Mise and Batch

*Secuenciación orientada a reducción de riesgo, aprendizaje temprano y validación de negocio hacia el Minimum Lovable Product (MLP)*

## 1. Estrategia de Secuenciación: ¿Por qué este orden y no otro?

En lugar de construir Mise and Batch por capas técnicas horizontales (primero base de datos, después API completa y por último interfaz) o empezar por funcionalidades genéricas de infraestructura (registro, autenticación, gestión de perfiles), cada entrega se organiza como un **Vertical Slice** de extremo a extremo. Cada slice atraviesa interfaz, lógica de dominio y persistencia para entregar valor real y comprobable desde la primera iteración.

El orden elegido responde a cuatro principios de ingeniería orientada a producto:

* **Validar el bucle central de valor (Core Value Loop) antes que la adquisición (Onboarding):** El mayor riesgo de Mise and Batch no es si los usuarios saben crear una cuenta o aceptar una invitación, sino si el ciclo completo (Receta -> Menú -> Lista Consolidada con ítems libres -> Compra) realmente reduce la carga mental frente a WhatsApp y el papel. Construir invitaciones por enlace mágico o menús de ejemplo antes de comprobar en uso propio (dogfooding) que el núcleo funciona sería optimizar la entrada a un producto cuya propuesta central aún no ha sido probada.
* **Atacar las suposiciones más arriesgadas (Riskiest Assumptions) por orden de dependencia:** La comodidad de asignar platos en una pantalla móvil vertical y la tolerancia a introducir recetas propias condicionan la recurrencia semanal. Sin embargo, esas mejoras de usabilidad solo tienen sentido una vez que existe el flujo básico de consolidación de ingredientes y básicos del hogar (Slice 0 -> Slice 1).
* **Blindar la confianza con una arquitectura offline-first antes de abrir el producto a terceros:** En una aplicación doméstica usada en movimiento y dentro del supermercado, perder productos tachados o ediciones del menú por falta de cobertura o por un cambio de última hora destruye la retención de inmediato. Por eso, el enfoque offline-first integral y el recálculo diferencial (Slice 2) preceden a la apertura del producto a hogares externos (Slice 3).
* **Instrumentar justo a tiempo antes de abrir a terceros y cerrar el bucle de medición en la cohorte piloto:** Durante el dogfooding (Slice 0) y las pruebas guiadas (Slices 1 y 2) se pospone la telemetría automatizada y el aprendizaje se realiza mediante observación directa y Friction Logging manual. La instrumentación base del embudo de activación y la captura integrada de fricciones se incorporan en el Slice 3, justo antes de abrir la app a hogares externos sin asistencia directa, mientras que el Slice 4 consolida la analítica detallada de abandono (drop-off) y la medición longitudinal de retención para escalar a 10–100 hogares.

## 2. Mapa General de los Vertical Slices

| Slice | Nombre | Eje Principal | Audiencia y Entorno de Validación |
| :---- | :---- | :---- | :---- |
| **Slice 0** | **Walking Skeleton** | Bucle central de extremo a extremo (incluyendo ítems libres PH-6) sin fricción de entrada | Uso propio en casa (dogfooding con 2 perfiles fijos sobre modelo de hogar 1:N) |
| **Slice 1** | **Planificación Móvil sin Fricción** | Usabilidad en pantalla vertical, revelación gradual y reducción de fatiga de entrada | Uso propio + al menos 2 hogares externos en prueba guiada (3 hogares piloto) |
| **Slice 2** | **Operación Offline-First y Compra Resiliente** | Arquitectura offline-first integral, CRUD completo con propagación y recálculo diferencial | Uso propio en compras reales con cambios a mitad de semana |
| **Slice 3** | **Multijugador Doméstico, Descubrimiento e Instrumentación Base** | Adquisición sin fricción (modelo 1:N), descubrimiento inicial, coordinación asíncrona y telemetría de activación | Primeros hogares externos invitados (cohorte inicial de 3 a 5 hogares) |
| **Slice 4** | **Analítica de Abandono, Retención y Escala Significativa** | Drop-off analytics, medición longitudinal del Outcome Principal y bucle operativo piloto | Escala significativa (10 a 100 hogares activos recurrentes) |

## 3. Desglose Detallado por Vertical Slice

### 3.1. Slice 0: Walking Skeleton (Dogfooding en Casa)

#### Por qué va primero

Permite poner el producto en manos reales en cuestión de días eliminando todo el coste de autenticación, invitaciones y telemetría automatizada, pero incluyendo desde el inicio los ítems libres manuales (PH-6) para que la app pueda sustituir por completo a listas externas durante el dogfooding. Si en casa no aporta valor real en compras semanales reales, ninguna mejora estética o de onboarding salvará el producto.

#### Alcance funcional (UI + Lógica + Datos)

* **Hogar con modelo 1:N y perfiles preconfigurados:** Modelo de datos preparado para cardinalidad 1:N (dos o más miembros por hogar), inicializado con dos perfiles fijos vinculados al hogar de dogfooding sin pantalla de registro ni login.
* **CRUD mínimo de recetas y modelo de ingredientes:** Crear, ver, editar y eliminar recetas con nombre e ingredientes estructurados con nombre, unidad canónica (unidades, gramos, kilos, mililitros, litros, cucharadas, al gusto) y cantidad numérica obligatoria excepto para al gusto (sin cantidad numérica).
* **Tablero semanal básico (7 días x 4 huecos) y apilado (PH-10):** Asignación y desasignación de recetas mediante toque en el hueco, soporte para apilar varias recetas en un mismo hueco, selector de multiplicador sobre la receta base (0,5x media receta, 1x ración base, 2x lote doble) y etiquetado opcional del miembro al que corresponde cada plato.
* **Consolidación, conversión métrica automática e ítems libres (PH-6):** Suma automática de ingredientes con el mismo nombre y conversión automática entre unidades métricas compatibles (gramos <-> kilos y mililitros <-> litros), alta de ítems libres manuales (PH-6) (papel higiénico, detergente, básicos) convivientes en la misma lista única, marcado/desmarcado sincronizado en tiempo real entre dispositivos, y limpieza automática de los ítems ya marcados como comprados al crear un nuevo menú (manteniendo los pendientes).
* **Exclusiones deliberadas:** Sin invitaciones, sin menú de ejemplo inicial, sin arquitectura offline-first completa, sin recálculo diferencial y sin telemetría automatizada (el aprendizaje en este slice se realiza con dogfooding y Friction Log manual).

#### Objetivos de negocio y product outcomes a validar

* **Validación de Deseabilidad y Herramienta Única del Hogar:** Comprobar si consolidar automáticamente los ingredientes de un menú de 7 días junto con los ítems libres (PH-6) ahorra tiempo y errores reales frente al proceso manual habitual, sin necesidad de una segunda app o lista en papel.
* **Validación de Factibilidad Técnica del Núcleo:** Verificar que el modelo de hogar 1:N, el apilado de recetas con multiplicadores (PH-10), la conversión métrica automática (g/kg, ml/l) y los ingredientes al gusto funcionan sin ambigüedades en un ciclo completo.
* **Métrica de éxito:** Completar al menos 2 ciclos reales consecutivos de planificación y compra en casa utilizando exclusivamente la aplicación.

### 3.2. Slice 1: Planificación Móvil sin Fricción

#### Por qué va en segundo lugar

Una vez comprobado que el bucle aporta valor, el principal enemigo de la retención es la pereza de introducir recetas nuevas y la incomodidad de rellenar entre 28 y 56 huecos desde el móvil. Este slice ataca directamente las dos suposiciones más arriesgadas de usabilidad y deseabilidad detectadas en el descubrimiento continuo (Piezas 1 y 2).

#### Alcance funcional (UI + Lógica + Datos)

* **Horizonte temporal flexible:** Creación de menús semanales (7 días), quincenales (14 días) o por rango de fechas personalizado.
* **Revelación gradual en recetas (Gracefully Reveal Complexity):** Mantener el formulario inicial ultraligero (nombre e ingredientes), revelando de forma opcional campos avanzados (notas, pasos de preparación y etiquetas).
* **Interacción móvil híbrida (PH-3):** Bandeja inferior anclada (Bottom Drawer) con el catálogo de recetas combinando arrastrar y soltar (drag-and-drop) con asignación rápida por toque.
* **Acción rápida "Repetir en días" (PH-4):** Opción inmediata al asignar un desayuno o merienda para replicarlo en el resto de días del periodo en un solo toque.
* **Diccionario de ingredientes del hogar (PH-2):** Autocompletado inteligente que sugiere en primer lugar los ingredientes ya usados por el hogar con su unidad habitual, evitando duplicados como "Tomate" y "tomates".
* **Paso rápido de "Revisión de Despensa":** Pantalla intermedia al generar la lista que permite desmarcar con un toque lo que ya hay en casa antes de consolidar la lista final.

#### Objetivos de negocio y product outcomes a validar

* **Validación de Usabilidad Móvil:** Confirmar en 3 hogares piloto (el propio y al menos 2 hogares externos) que planificar un menú de 7 a 14 días desde el teléfono resulta ágil y no genera errores de asignación ni fatiga visual.
* **Reducción de Fricción de Entrada (Time-to-Value):** Reducir por debajo de 45 segundos el tiempo necesario para dar de alta una receta habitual, por debajo de 10 minutos la planificación de una semana (7 días) y por debajo de 15 minutos la planificación de un menú de 10 a 14 días.
* **Aumento de Calidad de Datos:** Lograr que más del 85 % de los ingredientes introducidos reutilicen nombres canónicos del diccionario del hogar, garantizando listas limpias sin duplicados.

### 3.3. Slice 2: Operación Offline-First y Compra Resiliente

#### Por qué va en tercer lugar

Con la planificación resuelta, el punto de mayor vulnerabilidad operativa es la falta de conectividad (en supermercados o desplazamientos) y los cambios improvisados en el menú o en las recetas cuando la compra ya ha empezado. Resolver esto con una arquitectura offline-first integral antes de abrir el producto a terceros evita abandonar la app tras la primera mala experiencia real.

#### Alcance funcional (UI + Lógica + Datos)

* **Arquitectura Offline-First integral (PH-9):** Toda la aplicación (gestión de recetas, planificación del menú, marcado de productos y alta de ítems libres) opera en local sin conexión y sincroniza automáticamente al recuperar cobertura, con resolución optimista y prevalencia de los productos marcados como comprados.
* **Recálculo diferencial con memoria de estado y Revisión de Despensa (PH-5):** Si se modifica o elimina una receta del menú con la lista ya en curso, se ajustan únicamente las cantidades pendientes sin borrar los checks ya marcados como comprados, mostrando un aviso sutil si sobra algún producto ya cogido. Si el cambio afecta o añade un ingrediente previamente desmarcado en la Revisión de Despensa (ej. huevos), el sistema lo vuelve a añadir a la lista pendiente para que el hogar revise de nuevo la despensa.
* **CRUD completo de recetas con política de propagación y borrado (PH-1):** Diálogo explícito al editar una receta para decidir si propagar los cambios al menú activo y a la lista de la compra; al eliminar una receta asignada al menú activo, aviso con opción de sustituirla o vaciar esos huecos limpiando sus ingredientes pendientes de la lista.
* **Diagnósticos accionables de unidades (Actionable Diagnostics):** Cuando dos recetas aportan el mismo ingrediente con unidades de magnitudes incompatibles (ej. "200 g de queso" y "1 paquete de queso", ya que g/kg y ml/l se convierten automáticamente desde el Slice 0), la lista los muestra agrupados con acceso directo ("toca aquí para unificarlas") que permite editar la receta origen y propagar automáticamente los cambios a la lista de la compra.

#### Objetivos de negocio y product outcomes a validar

* **Validación de Fiabilidad y Confianza (Retención):** Garantizar cero pérdida de estado durante sesiones de planificación y compra en modo offline-first con baja o nula conectividad.
* **Integridad ante Cambios a Mitad de Ciclo:** Confirmar que ediciones/borrados de recetas (PH-1) y cambios de menú con re-revisión de despensa (PH-5) mantienen coherencia total sin confundir al comprador.
* **Resolución Autónoma de Conflictos:** Comprobar que los usuarios entienden y resuelven las diferencias de unidades incompatibles editando la receta desde el diagnóstico accionable y viendo la propagación inmediata en la lista.

### 3.4. Slice 3: Multijugador Doméstico, Descubrimiento e Instrumentación Base

#### Por qué va en cuarto lugar

El producto ya es robusto, cómodo en móvil y offline-first. Al abrir la aplicación por primera vez a hogares externos sin asistencia directa, se incorpora en este mismo slice la instrumentación base del embudo de activación y la captura directa de fricciones para medir la adopción real desde el primer día y validar el Stage Gate con datos empíricos.

#### Alcance funcional (UI + Lógica + Datos)

* **Alta de hogar (modelo 1:N) e invitación por Magic Link (PH-7):** Creación del primer perfil y del hogar (soportando dos o más miembros en cardinalidad 1:N) con generación inmediata de un enlace mágico con caducidad y revocable, compartible mediante el menú nativo del dispositivo (Share Sheet) para vincular a cada nuevo miembro en un toque.
* **Escenario de descubrimiento inicial (Discovery Scenario):** Menú de ejemplo editable con 10 recetas cotidianas precargadas para que un hogar nuevo experimente el valor de asignar platos y generar la lista en sus primeros 60 segundos.
* **Notificación asíncrona inteligente (PH-8) y cierre de ciclo en lista continua:** Envío de un único aviso al resto del hogar tras 15 minutos de inactividad en la edición del menú o al salir guardando cambios, evitando ruido por cada plato añadido; al crear un nuevo menú y notificar al hogar su disponibilidad, se eliminan automáticamente los ítems marcados como comprados del ciclo anterior.
* **Avisos optimistas de colaboración:** Indicadores sutiles en tiempo real cuando ambos miembros editan el menú o tachan productos simultáneamente.
* **Instrumentación base del embudo de activación y Friction Logging integrado:** Emisión estructurada de los eventos del embudo alineado con el Briefing (Hogar Creado -> Primera Receta Añadida/Seleccionada -> Primer Menú con >= 5 Huecos -> Primera Lista Generada -> Primer Ítem Marcado por Otro Miembro del Hogar) y botón accesible en la interfaz para reportar fricciones en caliente conectado directamente al Friction Log (User Support Flywheel).

#### Objetivos de negocio y product outcomes a validar

* **Validación de Activación Multiusuario (1:N):** Medir con telemetría real qué porcentaje de hogares que crean cuenta logran vincular al menos a otro miembro y registrar una acción suya en los primeros 7 días.
* **Validación del Descubrimiento sin Documentación:** Confirmar que los nuevos usuarios comprenden la mecánica de arrastrar recetas y consolidar la lista en menos de 60 segundos sin tutoriales previos.
* **Engagement Asíncrono:** Verificar que las notificaciones agrupadas impulsan al colaborador a revisar o completar el menú sin generar desactivación de avisos por exceso de ruido.

### 3.5. Slice 4: Analítica de Abandono, Retención y Escala Significativa (Meaningful Scale)

#### Por qué va al final de la secuencia inicial

Con el embudo de activación y la captura de fricciones ya validados en los primeros 3 a 5 hogares del Slice 3, este slice profundiza en el diagnóstico de abandono paso a paso y en el seguimiento longitudinal de retención entre ciclos para operar y optimizar el producto con una cohorte de 10 a 100 hogares reales.

#### Alcance funcional (UI + Lógica + Datos)

* **Analítica de abandono detallada (Drop-off Analytics):** Instrumentación fina para identificar el paso o campo exacto donde se interrumpe el alta de recetas o la planificación del tablero.
* **Seguimiento longitudinal de retención y Outcome Principal:** Cálculo automatizado entre creación y creación de menú del porcentaje de ítems marcados como comprados (y eliminados al iniciar el siguiente menú) sobre el total de ítems generados y añadidos en el ciclo, segmentado por cohortes de hogares activos (hogares que crean al menos un menú en el periodo evaluado).
* **Consolidación del bucle operativo piloto:** Cuadro de mando que cruza el embudo de activación (Slice 3), los puntos de abandono y los reportes del User Support Flywheel para priorizar iteraciones posteriores al MLP.

#### Objetivos de negocio y product outcomes a validar

* **Validación del Outcome Principal del Producto:** Medir de forma objetiva si al menos el 65 % de los hogares activos (hogares que crean al menos un menú en el periodo evaluado) completan el ciclo completo (Planificar Menú -> Generar Lista -> Marcar >= 70 % de la Compra, calculado como los ítems marcados como comprados y eliminados entre creación y creación de menú) durante dos ciclos consecutivos.
* **Identificación de Cuellos de Botella de Retención:** Detectar con evidencia empírica qué fricción impide pasar del primer ciclo al segundo para priorizar el siguiente bloque de iteraciones del producto.
* **Preparación para Escala Significativa:** Alcanzar una base estable de entre **10 y 100 hogares recurrentes** con métricas accionables antes de plantear estrategias de crecimiento o monetización.

## 4. Criterios de Paso entre Slices (Stage Gates)

Para mantener la disciplina de ingeniería orientada a producto y evitar acumular funcionalidad no validada, no se inicia un nuevo slice sin cumplir el criterio de validación del anterior:

| Transición | Criterio Mínimo de Validación (Gate) |
| :---- | :---- |
| **Slice 0 -> Slice 1** | Haber completado 2 compras reales semanales en casa usando el Walking Skeleton (incluyendo ítems libres PH-6) sin recurrir a listas externas en papel o mensajería. |
| **Slice 1 -> Slice 2** | Haber planificado un menú semanal (7 días) en menos de 10 minutos y un menú de 10 a 14 días en menos de 15 minutos desde el móvil, dar de alta una receta habitual en menos de 45 segundos con más del 85 % de reutilización del diccionario canónico de ingredientes del hogar, y haber validado el flujo con 3 hogares piloto (el propio y al menos 2 hogares externos). |
| **Slice 2 -> Slice 3** | Haber completado al menos 2 compras en supermercado con cambios de última hora en el menú (incluyendo reincorporación de ítems de Revisión de Despensa y edición/borrado de recetas) y cortes simulados o reales de cobertura operando offline-first en toda la app sin pérdida de datos ni de productos marcados. |
| **Slice 3 -> Slice 4** | Haber incorporado los primeros 3 a 5 hogares piloto externos mediante Magic Link completando su primer ciclo compartido sin asistencia técnica directa, con la instrumentación del embudo de activación y el reporte de fricciones registrando métricas fiables de extremo a extremo. |
