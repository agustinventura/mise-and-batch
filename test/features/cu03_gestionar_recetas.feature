# language: es
@hito-0.1 @CU-03
Característica: Edición y eliminación de recetas libres del catálogo

  Antecedentes:
    Dado un catálogo de recetas vacío para el hogar

  Escenario: 3.1 Edición de una receta libre
    Dado que existe la receta libre "Ensalada mixta" en el catálogo
    Cuando el usuario actualiza la receta "Ensalada mixta" con título "Ensalada completa", instrucciones "Mezclar todo con aceite" y los ingredientes:
      | nombre  | unidad     | cantidad |
      | Lechuga | unidades   | 1        |
      | Aceite  | cucharadas | 2        |
    Entonces la receta "Ensalada completa" queda guardada en el catálogo compartido
    Y la receta "Ensalada completa" tiene instrucciones "Mezclar todo con aceite"
    Y la receta guardada "Ensalada completa" tiene 2 ingredientes

  Escenario: 3.2 Eliminación de una receta libre
    Dado que existe la receta libre "Sopa rápida" en el catálogo
    Cuando el usuario elimina la receta "Sopa rápida"
    Entonces la receta "Sopa rápida" ya no existe en el catálogo
