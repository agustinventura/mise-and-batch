# language: es
@hito-0.3 @CU-07
Característica: Alta y gestión de ítems libres manuales (PH-6)

  Antecedentes:
    Dado un hogar de compras con menú semanal y lista vacía

  Escenario: 7.1 Alta rápida de ítem libre
    Cuando el usuario añade el ítem libre "Papel higiénico"
    Entonces la lista pendiente contiene el ítem libre "Papel higiénico"

  Escenario: 7.2 No fusión de ítem libre con ingrediente del menú
    Dado que en el catálogo existe la receta "Batido" con ingredientes:
      | nombre | unidad | cantidad |
      | Leche  | litros | 1        |
    Y se asigna "Batido" a "lunes" "desayuno" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Cuando el usuario añade el ítem libre "Leche"
    Entonces la lista pendiente contiene el ítem de menú "Leche" con cantidad "1" y unidad "litros"
    Y la lista pendiente contiene el ítem libre "Leche"
    Y la lista contiene exactamente 2 ítems

  Escenario: 7.3 Eliminación de ítem libre
    Dado que el usuario añade el ítem libre "Detergente"
    Cuando el usuario elimina el ítem libre "Detergente"
    Entonces la lista no contiene el ítem "Detergente"
