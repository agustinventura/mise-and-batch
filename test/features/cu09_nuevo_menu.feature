# language: es
@hito-0.3 @CU-09
Característica: Iniciar nuevo menú semanal con limpieza selectiva de comprados

  Antecedentes:
    Dado un hogar de compras con menú semanal y lista vacía

  Escenario: 9.1 Cancelación ante confirmación no altera menú ni lista
    Dado que en el catálogo existe la receta "Lentejas" con ingredientes:
      | nombre   | unidad | cantidad |
      | Lentejas | gramos | 400      |
    Y se asigna "Lentejas" a "lunes" "almuerzo" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Cuando el usuario cancela la acción de nuevo menú
    Entonces el menú semanal tiene 1 plato asignado
    Y la lista contiene exactamente 1 ítem

  Escenario: 9.2 Confirmación vacía el menú y limpia solo comprados
    Dado que en el catálogo existe la receta "Estofado" con ingredientes:
      | nombre  | unidad   | cantidad |
      | Patata  | kilos    | 1        |
      | Cebolla | unidades | 2        |
      | Ajo     | unidades | 1        |
    Y se asigna "Estofado" a "lunes" "almuerzo" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Y el usuario añade el ítem libre "Jabón"
    Y el usuario añade el ítem libre "Papel higiénico"
    Y el usuario marca el ítem "Patata" como comprado
    Y el usuario marca el ítem "Cebolla" como comprado
    Y el usuario marca el ítem "Jabón" como comprado
    Cuando el usuario confirma iniciar un nuevo menú
    Entonces el menú semanal tiene 0 platos asignados
    Y la lista comprada está vacía
    Y la lista pendiente contiene el ítem de menú "Ajo" con cantidad "1" y unidad "unidades"
    Y la lista pendiente contiene el ítem libre "Papel higiénico"
    Y la lista contiene exactamente 2 ítems
