# language: es
@hito-0.3 @CU-06
Característica: Generación y regeneración de la lista de la compra consolidada

  Antecedentes:
    Dado un hogar de compras con menú semanal y lista vacía

  Escenario: 6.1 Consolidación con multiplicadores y conversión métrica
    Dado que en el catálogo existe la receta "Arroz A" con ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | gramos | 600      |
    Y que en el catálogo existe la receta "Arroz B" con ingredientes:
      | nombre   | unidad | cantidad |
      |  arroz   | kilos  | 0,5      |
    Y que en el catálogo existe la receta "Arroz C" con ingredientes:
      | nombre | unidad | cantidad |
      | Arroz  | gramos | 200      |
    Y se asigna "Arroz A" a "lunes" "almuerzo" con multiplicador "1"
    Y se asigna "Arroz B" a "martes" "almuerzo" con multiplicador "1"
    Y se asigna "Arroz C" a "miércoles" "cena" con multiplicador "2"
    Cuando el usuario genera la lista de la compra
    Entonces la lista pendiente contiene el ítem de menú "Arroz" con cantidad "1,5" y unidad "kilos"
    Y la lista contiene exactamente 1 ítem

  Escenario: 6.2 Consolidación por debajo del umbral métrico y decimales limpios
    Dado que en el catálogo existe la receta "Desayuno A" con ingredientes:
      | nombre   | unidad     | cantidad |
      | Leche    | mililitros | 500      |
      | Aguacate | unidades   | 1        |
    Y que en el catálogo existe la receta "Desayuno B" con ingredientes:
      | nombre | unidad     | cantidad |
      | Leche  | mililitros | 500      |
    Y se asigna "Desayuno A" a "lunes" "desayuno" con multiplicador "0.5"
    Y se asigna "Desayuno B" a "martes" "desayuno" con multiplicador "1"
    Cuando el usuario genera la lista de la compra
    Entonces la lista pendiente contiene el ítem de menú "Leche" con cantidad "750" y unidad "mililitros"
    Y la lista pendiente contiene el ítem de menú "Aguacate" con cantidad "0,5" y unidad "unidades"

  Escenario: 6.3 Consolidación de ingredientes al gusto sin aritmética
    Dado que en el catálogo existe la receta "Plato A" con ingredientes:
      | nombre | unidad   | cantidad |
      | Sal    | al_gusto |          |
    Y que en el catálogo existe la receta "Plato B" con ingredientes:
      | nombre | unidad   | cantidad |
      | sal    | al_gusto |          |
    Y se asigna "Plato A" a "lunes" "almuerzo" con multiplicador "0.5"
    Y se asigna "Plato B" a "martes" "cena" con multiplicador "2"
    Cuando el usuario genera la lista de la compra
    Entonces la lista pendiente contiene el ítem de menú "Sal" al gusto sin cantidad
    Y la lista contiene exactamente 1 ítem

  Escenario: 6.4 Convivencia de unidades incompatibles sin error
    Dado que en el catálogo existe la receta "Pasta" con ingredientes:
      | nombre | unidad | cantidad |
      | Queso  | gramos | 200      |
    Y que en el catálogo existe la receta "Bocadillo" con ingredientes:
      | nombre | unidad   | cantidad |
      | Queso  | unidades | 2        |
    Y se asigna "Pasta" a "lunes" "almuerzo" con multiplicador "1"
    Y se asigna "Bocadillo" a "martes" "merienda" con multiplicador "1"
    Cuando el usuario genera la lista de la compra
    Entonces la lista pendiente contiene el ítem de menú "Queso" con cantidad "200" y unidad "gramos"
    Y la lista pendiente contiene el ítem de menú "Queso" con cantidad "2" y unidad "unidades"
    Y la lista contiene exactamente 2 ítems

  Escenario: 6.5 Regeneración limpiando menú obsoletos y respetando comprados vigentes y libres
    Dado que en el catálogo existe la receta "Ensalada" con ingredientes:
      | nombre | unidad | cantidad |
      | Tomate | kilos  | 1        |
    Y que en el catálogo existe la receta "Sofrito" con ingredientes:
      | nombre   | unidad   | cantidad |
      | Cebolla  | unidades | 2        |
      | Pimiento | unidades | 1        |
    Y que en el catálogo existe la receta "Salteado" con ingredientes:
      | nombre | unidad   | cantidad |
      | Ajo    | unidades | 3        |
    Y se asigna "Ensalada" a "lunes" "cena" con multiplicador "1"
    Y se asigna "Sofrito" a "lunes" "almuerzo" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Y el usuario marca el ítem "Tomate" como comprado
    Y el usuario marca el ítem "Pimiento" como comprado
    Y el usuario añade el ítem libre "Papel higiénico"
    Y el usuario añade el ítem libre "Jabón"
    Y el usuario marca el ítem "Jabón" como comprado
    Cuando se retira "Sofrito" del hueco "lunes" "almuerzo"
    Y se asigna "Salteado" a "lunes" "almuerzo" con multiplicador "1"
    Y el usuario genera la lista de la compra
    Entonces la lista no contiene el ítem "Cebolla"
    Y la lista no contiene el ítem "Pimiento"
    Y la lista pendiente no contiene el ítem "Tomate"
    Y la lista pendiente contiene el ítem de menú "Ajo" con cantidad "3" y unidad "unidades"
    Y la lista comprada contiene el ítem de menú "Tomate" con cantidad "1" y unidad "kilos"
    Y la lista pendiente contiene el ítem libre "Papel higiénico"
    Y la lista comprada contiene el ítem libre "Jabón"
