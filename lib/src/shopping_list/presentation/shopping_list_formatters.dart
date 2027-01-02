import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

String shoppingUnitLongLabel(CanonicalUnit unit, {Quantity? quantity}) {
  final isSingular = quantity?.scaledTenThousandths == Quantity.scale;
  return switch (unit) {
    CanonicalUnit.units => isSingular ? 'unidad' : 'unidades',
    CanonicalUnit.grams => isSingular ? 'gramo' : 'gramos',
    CanonicalUnit.kilograms => isSingular ? 'kilo' : 'kilos',
    CanonicalUnit.milliliters => isSingular ? 'mililitro' : 'mililitros',
    CanonicalUnit.liters => isSingular ? 'litro' : 'litros',
    CanonicalUnit.tablespoons => isSingular ? 'cucharada' : 'cucharadas',
    CanonicalUnit.toTaste => 'al gusto',
  };
}

String shoppingUnitShortLabel(CanonicalUnit unit) {
  return switch (unit) {
    CanonicalUnit.grams => 'g',
    CanonicalUnit.kilograms => 'kg',
    CanonicalUnit.milliliters => 'ml',
    CanonicalUnit.liters => 'l',
    CanonicalUnit.units => 'ud',
    CanonicalUnit.tablespoons => 'cdas',
    CanonicalUnit.toTaste => 'al gusto',
  };
}

String formatMenuShoppingItemQuantity(MenuShoppingItem item) {
  final quantity = item.quantity;
  if (item.unit == CanonicalUnit.toTaste || quantity == null) {
    return 'al gusto';
  }
  final clean = quantity.formatClean();
  final unitLabel = shoppingUnitLongLabel(item.unit, quantity: quantity);
  return '$clean $unitLabel';
}

String formatQuantityFailureMessage(QuantityFailure failure) {
  return switch (failure) {
    InvalidQuantityFormat _ ||
    NonPositiveQuantity _ => 'Introduce una cantidad mayor que cero.',
    QuantityNotAllowedForToTaste _ =>
      'Los ingredientes «al gusto» no llevan cantidad numérica.',
    IncompatibleUnitAdjustment _ =>
      'Solo puedes cambiar entre unidades compatibles.',
  };
}

String formatShoppingListDomainFailureMessage(ShoppingListFailure failure) {
  return switch (failure) {
    EmptyFreeItemText _ => 'Escribe el nombre del producto antes de añadirlo.',
    CannotAdjustPurchasedItem _ =>
      'Desmarca el producto antes de ajustar su cantidad.',
    CannotAdjustFreeItem _ =>
      'Los productos libres no tienen cantidad numérica.',
    InvalidQuantityAdjustment(cause: final cause) =>
      formatQuantityFailureMessage(cause),
    CannotDeleteMenuItemAsFree _ =>
      'Los productos del menú se gestionan desde el tablero semanal.',
    ShoppingItemNotFound _ => 'Este producto ya no está en la lista.',
  };
}

String formatShoppingListFailureMessage(
  AppFailure<ShoppingListFailure> failure,
) {
  return switch (failure) {
    BusinessFailure<ShoppingListFailure>(failure: final domainFailure) =>
      formatShoppingListDomainFailureMessage(domainFailure),
    InfraFailure<ShoppingListFailure>(failure: final infraFailure) =>
      formatInfrastructureFailureMessage(infraFailure),
  };
}
