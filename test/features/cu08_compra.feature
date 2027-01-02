# language: es
@hito-0.3 @CU-08
Característica: Marcado y desmarcado de productos en compra compartida

  Antecedentes:
    Dado un hogar de compras con menú semanal y lista vacía

  Escenario: 8.1 Tachado y desmarcado básico
    Dado que el usuario añade el ítem libre "Tomates"
    Cuando el usuario marca el ítem "Tomates" como comprado
    Entonces la lista comprada contiene el ítem libre "Tomates"
    Cuando el usuario desmarca el ítem "Tomates" como pendiente
    Entonces la lista pendiente contiene el ítem libre "Tomates"

  Escenario: 8.2 Compra simultánea en dos dispositivos sin sobrescritura
    Dado que el usuario añade el ítem libre "Tomates"
    Y que el usuario añade el ítem libre "Papel higiénico"
    Cuando se marcan simultáneamente "Tomates" y "Papel higiénico" como comprados
    Entonces la lista comprada contiene el ítem libre "Tomates"
    Y la lista comprada contiene el ítem libre "Papel higiénico"
