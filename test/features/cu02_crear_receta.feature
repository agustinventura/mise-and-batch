# language: es
@hito-0.1 @CU-02
Característica: Alta de recetas en el catálogo compartido del hogar

  Antecedentes:
    Dado un catálogo de recetas vacío para el hogar

  Escenario: 2.1 Alta válida con franjas, ingredientes numéricos, al gusto e instrucciones
    Cuando el usuario crea la receta "Tortilla de patatas" para las franjas "almuerzo,cena" con instrucciones "Freír las patatas, batir los huevos, mezclar y cuajar en sartén" y los ingredientes:
      | nombre | unidad   | cantidad |
      | Patata | gramos   | 500      |
      | Huevo  | unidades | 4        |
      | Sal    | al_gusto |          |
    Entonces la receta "Tortilla de patatas" queda guardada en el catálogo compartido
    Y la receta guardada "Tortilla de patatas" tiene las franjas "almuerzo,cena"
    Y la receta guardada "Tortilla de patatas" tiene 3 ingredientes

  Escenario: 2.2 Rechazo por datos obligatorios incompletos
    Cuando el usuario intenta crear la receta "" con los ingredientes:
      | nombre | unidad | cantidad |
      | Patata | gramos | 500      |
    Entonces el guardado es rechazado por título vacío
    Cuando el usuario intenta crear la receta "Sin franjas" sin franjas con los ingredientes:
      | nombre | unidad | cantidad |
      | Patata | gramos | 500      |
    Entonces el guardado es rechazado por lista de franjas vacía
    Cuando el usuario intenta crear la receta "Sin ingredientes" sin ingredientes
    Entonces el guardado es rechazado por lista de ingredientes vacía
    Cuando el usuario intenta crear la receta "Con fila vacía" con los ingredientes:
      | nombre | unidad | cantidad |
      |        | gramos | 100      |
    Entonces el guardado es rechazado por nombre de ingrediente vacío en el índice 0

  Escenario: 2.3 Validación de cantidad numérica
    Cuando el usuario intenta crear la receta "Prueba vacía" con los ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | gramos |          |
    Entonces el guardado es rechazado por formato de cantidad inválido en el índice 0
    Cuando el usuario intenta crear la receta "Prueba cero" con los ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | gramos | 0        |
    Entonces el guardado es rechazado por cantidad no positiva en el índice 0
    Cuando el usuario intenta crear la receta "Prueba negativa" con los ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | gramos | -250     |
    Entonces el guardado es rechazado por cantidad no positiva en el índice 0

  Escenario: 2.4 Restricción estricta de al gusto
    Cuando el usuario intenta crear la receta "Sal inválida" con los ingredientes:
      | nombre | unidad   | cantidad |
      | Sal    | al_gusto | 10       |
    Entonces el guardado es rechazado por cantidad no permitida en al gusto en el índice 0
    Cuando el usuario crea la receta "Agua con sal" sin instrucciones y con los ingredientes:
      | nombre | unidad   | cantidad |
      | Sal    | al_gusto |          |
    Entonces el ingrediente "Sal" de la receta "Agua con sal" no tiene cantidad numérica
