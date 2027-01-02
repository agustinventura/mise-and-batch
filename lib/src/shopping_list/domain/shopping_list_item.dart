import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';

sealed class ShoppingListItem {
  const ShoppingListItem({
    required this.id,
    required this.householdId,
    required this.displayName,
    required this.isPurchased,
    required this.createdAt,
  });

  final ShoppingItemId id;
  final HouseholdId householdId;
  final String displayName;
  final bool isPurchased;
  final DateTime createdAt;

  ShoppingListItem withPurchased(bool isPurchased);
}

final class MenuShoppingItem extends ShoppingListItem {
  const MenuShoppingItem._({
    required super.id,
    required super.householdId,
    required super.displayName,
    required this.unit,
    required this.quantity,
    required super.isPurchased,
    required super.createdAt,
  });

  final CanonicalUnit unit;

  /// Estrictamente null cuando unit == CanonicalUnit.toTaste; > 0 en el resto.
  final Quantity? quantity;

  bool get canAdjustQuantity => !isPurchased && unit.isNumeric;

  static Result<MenuShoppingItem, ShoppingListFailure> create({
    required ShoppingItemId id,
    required HouseholdId householdId,
    required String displayName,
    required CanonicalUnit unit,
    required Quantity? quantity,
    bool isPurchased = false,
    required DateTime createdAt,
  }) {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty) {
      return const Failure(EmptyFreeItemText());
    }
    if (unit == CanonicalUnit.toTaste && quantity != null) {
      return const Failure(
        InvalidQuantityAdjustment(QuantityNotAllowedForToTaste()),
      );
    }
    if (unit.isNumeric && quantity == null) {
      return const Failure(InvalidQuantityAdjustment(InvalidQuantityFormat()));
    }

    return Success(
      MenuShoppingItem._(
        id: id,
        householdId: householdId,
        displayName: trimmedName,
        unit: unit,
        quantity: quantity,
        isPurchased: isPurchased,
        createdAt: createdAt.toUtc(),
      ),
    );
  }

  @override
  MenuShoppingItem withPurchased(bool isPurchased) {
    return MenuShoppingItem._(
      id: id,
      householdId: householdId,
      displayName: displayName,
      unit: unit,
      quantity: quantity,
      isPurchased: isPurchased,
      createdAt: createdAt,
    );
  }

  MenuShoppingItem withAdjustedQuantity({
    required Quantity quantity,
    required CanonicalUnit unit,
  }) {
    if (!unit.isNumeric) {
      throw ArgumentError.value(
        unit,
        'unit',
        'No se puede ajustar cantidad para al_gusto.',
      );
    }
    return MenuShoppingItem._(
      id: id,
      householdId: householdId,
      displayName: displayName,
      unit: unit,
      quantity: quantity,
      isPurchased: isPurchased,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MenuShoppingItem &&
          other.id == id &&
          other.householdId == householdId &&
          other.displayName == displayName &&
          other.unit == unit &&
          other.quantity == quantity &&
          other.isPurchased == isPurchased &&
          other.createdAt == createdAt);

  @override
  int get hashCode => Object.hash(
    id,
    householdId,
    displayName,
    unit,
    quantity,
    isPurchased,
    createdAt,
  );

  @override
  String toString() =>
      'MenuShoppingItem($id, "$displayName", $unit, $quantity, purchased: $isPurchased)';
}

final class FreeShoppingItem extends ShoppingListItem {
  const FreeShoppingItem._({
    required super.id,
    required super.householdId,
    required super.displayName,
    required super.isPurchased,
    required super.createdAt,
  });

  static Result<FreeShoppingItem, ShoppingListFailure> create({
    required ShoppingItemId id,
    required HouseholdId householdId,
    required String displayName,
    bool isPurchased = false,
    required DateTime createdAt,
  }) {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty) {
      return const Failure(EmptyFreeItemText());
    }

    return Success(
      FreeShoppingItem._(
        id: id,
        householdId: householdId,
        displayName: trimmedName,
        isPurchased: isPurchased,
        createdAt: createdAt.toUtc(),
      ),
    );
  }

  @override
  FreeShoppingItem withPurchased(bool isPurchased) {
    return FreeShoppingItem._(
      id: id,
      householdId: householdId,
      displayName: displayName,
      isPurchased: isPurchased,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FreeShoppingItem &&
          other.id == id &&
          other.householdId == householdId &&
          other.displayName == displayName &&
          other.isPurchased == isPurchased &&
          other.createdAt == createdAt);

  @override
  int get hashCode =>
      Object.hash(id, householdId, displayName, isPurchased, createdAt);

  @override
  String toString() =>
      'FreeShoppingItem($id, "$displayName", purchased: $isPurchased)';
}
