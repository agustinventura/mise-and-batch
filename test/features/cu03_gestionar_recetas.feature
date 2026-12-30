# language: es
@hito-0.1 @CU-03
Característica: Edición y eliminación de recetas libres del catálogo

  Antecedentes:
    Dado un catálogo de recetas vacío para el hogar

  Escenario: 3.1 Edición de una receta libre
    Dado que existe la receta libre "Ensalada mixta" en el catálogo
    Cuando el usuario actualiza la receta "Ensalada mixta" con título "Ensalada completa", franjas "almuerzo,cena", instrucciones "Mezclar todo con aceite" y los ingredientes:
      | nombre  | unidad     | cantidad |
      | Lechuga | unidades   | 1        |
      | Aceite  | cucharadas | 2        |
    Entonces la receta "Ensalada completa" queda guardada en el catálogo compartido
    Y la receta guardada "Ensalada completa" tiene las franjas "almuerzo,cena"
    Y la receta "Ensalada completa" tiene instrucciones "Mezclar todo con aceite"
    Y la receta guardada "Ensalada completa" tiene 2 ingredientes

  Escenario: 3.2 Eliminación de una receta libre
    Dado que existe la receta libre "Sopa rápida" en el catálogo
    Cuando el usuario elimina la receta "Sopa rápida"
    Entonces la receta "Sopa rápida" ya no existe en el catálogo

  Escenario: 3.4 Filtrado del catálogo por franja de comida
    Dado que existe la receta libre "Tostadas" para las franjas "desayuno"
    Y que existe la receta libre "Lentejas" para las franjas "almuerzo"
    Y que existe la receta libre "Tortilla" para las franjas "almuerzo,cena"
    Cuando el usuario filtra el catálogo por la franja "almuerzo"
    Entonces el catálogo filtrado muestra las recetas "Lentejas,Tortilla"
    Cuando el usuario filtra el catálogo por la franja "merienda"
    Entonces el catálogo filtrado está vacío
