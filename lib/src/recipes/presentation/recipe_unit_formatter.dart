import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';

String unitDisplayLabel(CanonicalUnit unit) {
  return switch (unit) {
    CanonicalUnit.units => 'Unidades',
    CanonicalUnit.grams => 'Gramos',
    CanonicalUnit.kilograms => 'Kilos',
    CanonicalUnit.milliliters => 'Mililitros',
    CanonicalUnit.liters => 'Litros',
    CanonicalUnit.tablespoons => 'Cucharadas',
    CanonicalUnit.toTaste => 'Al gusto',
  };
}

String unitShortLabel(CanonicalUnit unit, {Quantity? quantity}) {
  final isSingular = quantity?.scaledTenThousandths == Quantity.scale;
  return switch (unit) {
    CanonicalUnit.units => isSingular ? 'unidad' : 'unidades',
    CanonicalUnit.grams => 'g',
    CanonicalUnit.kilograms => 'kg',
    CanonicalUnit.milliliters => 'ml',
    CanonicalUnit.liters => 'l',
    CanonicalUnit.tablespoons => isSingular ? 'cucharada' : 'cucharadas',
    CanonicalUnit.toTaste => 'al gusto',
  };
}

String formatRecipeIngredient(RecipeIngredient ingredient) {
  final quantity = ingredient.quantity;
  if (ingredient.unit == CanonicalUnit.toTaste || quantity == null) {
    return '${ingredient.name} — al gusto';
  }
  final formattedQuantity = quantity.formatClean();
  final unitLabel = unitShortLabel(ingredient.unit, quantity: quantity);
  return '${ingredient.name} — $formattedQuantity $unitLabel';
}
