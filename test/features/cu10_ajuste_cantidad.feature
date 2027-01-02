# language: es
@hito-0.3 @CU-10
Característica: Ajuste manual de cantidad en ítems pendientes del menú

  Antecedentes:
    Dado un hogar de compras con menú semanal y lista vacía

  Escenario: 10.1 Ajuste de cantidad con conversión métrica sin alterar receta ni menú
    Dado que en el catálogo existe la receta "Paella" con ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | kilos  | 1,2      |
    Y se asigna "Paella" a "domingo" "almuerzo" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Cuando el usuario ajusta el ítem "Arroz" a cantidad "0,8" y unidad "kilos"
    Entonces la lista pendiente contiene el ítem de menú "Arroz" con cantidad "800" y unidad "gramos"
    Y la receta "Paella" conserva el ingrediente "Arroz" con cantidad "1,2" y unidad "kilos"

  Escenario: 10.2 Rechazo de cantidad vacía, cero o negativa en ajuste
    Dado que en el catálogo existe la receta "Paella" con ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | kilos  | 1,2      |
    Y se asigna "Paella" a "domingo" "almuerzo" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Cuando el usuario intenta ajustar el ítem "Arroz" a cantidad "0" y unidad "gramos"
    Entonces el ajuste es rechazado por cantidad no positiva
    Cuando el usuario intenta ajustar el ítem "Arroz" a cantidad "-50" y unidad "gramos"
    Entonces el ajuste es rechazado por cantidad no positiva
    Cuando el usuario intenta ajustar el ítem "Arroz" a cantidad "" y unidad "gramos"
    Entonces el ajuste es rechazado por formato de cantidad inválido

  Escenario: 10.3 Restricción en ítems al gusto y comprados
    Dado que en el catálogo existe la receta "Ensalada" con ingredientes:
      | nombre | unidad   | cantidad |
      | Sal    | al_gusto |          |
      | Tomate | kilos    | 1        |
    Y se asigna "Ensalada" a "lunes" "cena" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Y el usuario marca el ítem "Tomate" como comprado
    Cuando el usuario intenta ajustar el ítem "Sal" a cantidad "5" y unidad "gramos"
    Entonces el ajuste es rechazado porque el ítem es al gusto
    Cuando el usuario intenta ajustar el ítem "Tomate" a cantidad "500" y unidad "gramos"
    Entonces el ajuste es rechazado porque el ítem está comprado

  Escenario: 10.4 Regeneración sobrescribe ajuste manual previo en ítem pendiente
    Dado que en el catálogo existe la receta "Paella" con ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | kilos  | 1,2      |
    Y se asigna "Paella" a "domingo" "almuerzo" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Y el usuario ajusta el ítem "Arroz" a cantidad "800" y unidad "gramos"
    Cuando el usuario genera la lista de la compra
    Entonces la lista pendiente contiene el ítem de menú "Arroz" con cantidad "1,2" y unidad "kilos"
