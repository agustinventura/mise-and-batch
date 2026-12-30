# language: es
@CU-03
Característica: Gestión de recetas del catálogo

  Antecedentes:
    Dado un catálogo de recetas vacío para el hogar

  @hito-0.1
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

  @hito-0.1
  Escenario: 3.2 Eliminación de una receta libre
    Dado que existe la receta libre "Sopa rápida" en el catálogo
    Cuando el usuario elimina la receta "Sopa rápida"
    Entonces la receta "Sopa rápida" ya no existe en el catálogo

  @hito-0.2
  Escenario: 3.3 Bloqueo de edición y borrado de receta en uso
    Dado que existe la receta libre "Lentejas" en el catálogo
    Y la receta "Lentejas" está asignada al hueco "lunes" "almuerzo"
    Cuando el usuario intenta editar la receta "Lentejas"
    Entonces la edición es rechazada porque la receta está en uso en el menú activo
    Cuando el usuario intenta eliminar la receta "Lentejas"
    Entonces el borrado es rechazado porque la receta está en uso en el menú activo

  @hito-0.1
  Escenario: 3.4 Filtrado del catálogo por franja de comida
    Dado que existe la receta libre "Tostadas" para las franjas "desayuno"
    Y que existe la receta libre "Lentejas" para las franjas "almuerzo"
    Y que existe la receta libre "Tortilla" para las franjas "almuerzo,cena"
    Cuando el usuario filtra el catálogo por la franja "almuerzo"
    Entonces el catálogo filtrado muestra las recetas "Lentejas,Tortilla"
    Cuando el usuario filtra el catálogo por la franja "merienda"
    Entonces el catálogo filtrado está vacío
