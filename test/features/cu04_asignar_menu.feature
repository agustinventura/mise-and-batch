# language: es
@hito-0.2 @CU-04
Característica: Asignación y apilado de recetas en el tablero semanal

  Antecedentes:
    Dado un hogar con los miembros "Miembro A" y "Miembro B" y menú semanal vacío

  Escenario: 4.1 Asignación básica compartida con multiplicador por defecto
    Dado que en el catálogo del menú existe la receta "Lentejas" con los ingredientes:
      | nombre   | unidad | cantidad |
      | Lentejas | gramos | 400      |
    Cuando el usuario asigna "Lentejas" al hueco "lunes" "almuerzo" con multiplicador "1" para todos los miembros
    Entonces el hueco "lunes" "almuerzo" contiene 1 plato
    Y el plato "Lentejas" en "lunes" "almuerzo" tiene multiplicador "1.0" y es compartido por todos los miembros

  Escenario: 4.2 Apilado de platos distintos en un mismo hueco
    Dado que en el catálogo del menú existe la receta "Tostada de aguacate" con los ingredientes:
      | nombre   | unidad   | cantidad |
      | Aguacate | unidades | 1        |
    Y que en el catálogo del menú existe la receta "Cereales con leche" con los ingredientes:
      | nombre   | unidad     | cantidad |
      | Leche    | mililitros | 200      |
    Y el usuario asigna "Tostada de aguacate" al hueco "martes" "desayuno" con multiplicador "1" para los miembros "Miembro A"
    Cuando el usuario asigna "Cereales con leche" al hueco "martes" "desayuno" con multiplicador "0.5" para los miembros "Miembro B"
    Entonces el hueco "martes" "desayuno" contiene 2 platos
    Y el plato "Tostada de aguacate" en "martes" "desayuno" tiene multiplicador "1.0" y los miembros "Miembro A"
    Y el plato "Cereales con leche" en "martes" "desayuno" tiene multiplicador "0.5" y los miembros "Miembro B"

  Escenario: 4.3 Lote doble para batch cooking
    Dado que en el catálogo del menú existe la receta "Pollo al horno" con los ingredientes:
      | nombre | unidad   | cantidad |
      | Pollo  | gramos   | 500      |
      | Sal    | al_gusto |          |
    Cuando el usuario asigna "Pollo al horno" al hueco "miércoles" "cena" con multiplicador "2" para todos los miembros
    Entonces el hueco "miércoles" "cena" contiene 1 plato
    Y el plato "Pollo al horno" en "miércoles" "cena" tiene multiplicador "2.0" y es compartido por todos los miembros
    Y al escalar "Pollo al horno" con el plato de "miércoles" "cena" el ingrediente "Pollo" resulta en "1000" y "Sal" no tiene cantidad numérica
