# language: es
@hito-0.2 @CU-05
Característica: Desasignación de recetas del tablero semanal

  Antecedentes:
    Dado un hogar con los miembros "Miembro A" y "Miembro B" y menú semanal vacío

  Escenario: 5.1 Retirada selectiva en un hueco apilado
    Dado que en el catálogo del menú existe la receta "Tostada" con los ingredientes:
      | nombre | unidad   | cantidad |
      | Pan    | unidades | 2        |
    Y que en el catálogo del menú existe la receta "Cereales" con los ingredientes:
      | nombre   | unidad | cantidad |
      | Cereales | gramos | 50       |
    Y el usuario asigna "Tostada" al hueco "martes" "desayuno" con multiplicador "1" para todos los miembros
    Y el usuario asigna "Cereales" al hueco "martes" "desayuno" con multiplicador "1" para todos los miembros
    Cuando el usuario retira el plato "Cereales" del hueco "martes" "desayuno"
    Entonces el hueco "martes" "desayuno" contiene 1 plato
    Y el plato "Tostada" permanece en el hueco "martes" "desayuno"
    Y la receta "Cereales" sigue disponible en el catálogo del menú

  Escenario: 5.2 Liberación de receta para editar o borrar
    Dado que en el catálogo del menú existe la receta "Lentejas" con los ingredientes:
      | nombre   | unidad | cantidad |
      | Lentejas | gramos | 400      |
    Y el usuario asigna "Lentejas" al hueco "lunes" "almuerzo" con multiplicador "1" para todos los miembros
    Cuando el usuario retira el plato "Lentejas" del hueco "lunes" "almuerzo"
    Entonces la receta "Lentejas" ya no está en uso en el menú activo
    Y la receta "Lentejas" vuelve a poder editarse y eliminarse
