import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

final class ShoppingList {
  ShoppingList({
    required this.householdId,
    List<ShoppingListItem> items = const [],
  }) : items = List<ShoppingListItem>.unmodifiable(items) {
    for (final item in this.items) {
      if (item.householdId != householdId) {
        throw ArgumentError(
          'El ítem ${item.id} no pertenece al hogar $householdId.',
        );
      }
    }
  }

  final HouseholdId householdId;
  final List<ShoppingListItem> items;

  static int compareItems(ShoppingListItem a, ShoppingListItem b) {
    final byName = a.displayName.toLowerCase().compareTo(
      b.displayName.toLowerCase(),
    );
    if (byName != 0) return byName;
    final aOrigin = a is FreeShoppingItem ? 1 : 0;
    final bOrigin = b is FreeShoppingItem ? 1 : 0;
    final byOrigin = aOrigin.compareTo(bOrigin);
    if (byOrigin != 0) return byOrigin;
    final byCreatedAt = a.createdAt.compareTo(b.createdAt);
    if (byCreatedAt != 0) return byCreatedAt;
    return a.id.value.compareTo(b.id.value);
  }

  List<ShoppingListItem> get pendingItems {
    final list =
        items.where((item) => !item.isPurchased).toList()..sort(compareItems);
    return List<ShoppingListItem>.unmodifiable(list);
  }

  List<ShoppingListItem> get purchasedItems {
    final list =
        items.where((item) => item.isPurchased).toList()..sort(compareItems);
    return List<ShoppingListItem>.unmodifiable(list);
  }

  List<MenuShoppingItem> get menuItems {
    final list =
        items.whereType<MenuShoppingItem>().toList()..sort(compareItems);
    return List<MenuShoppingItem>.unmodifiable(list);
  }

  List<FreeShoppingItem> get freeItems {
    final list =
        items.whereType<FreeShoppingItem>().toList()..sort(compareItems);
    return List<FreeShoppingItem>.unmodifiable(list);
  }

  bool get hasGeneratedMenuItems =>
      items.any((item) => item is MenuShoppingItem);

  ShoppingListItem? findById(ShoppingItemId id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Result<MenuShoppingItem, ShoppingListFailure> adjustMenuItemQuantity({
    required ShoppingItemId itemId,
    required String rawQuantity,
    required CanonicalUnit requestedUnit,
  }) {
    final item = findById(itemId);
    if (item == null) {
      return Failure(ShoppingItemNotFound(itemId));
    }
    if (item is FreeShoppingItem) {
      return const Failure(CannotAdjustFreeItem());
    }
    final menuItem = item as MenuShoppingItem;
    if (menuItem.isPurchased) {
      return const Failure(CannotAdjustPurchasedItem());
    }
    if (!menuItem.unit.isNumeric) {
      return const Failure(
        InvalidQuantityAdjustment(QuantityNotAllowedForToTaste()),
      );
    }
    if (requestedUnit.family != menuItem.unit.family) {
      return Failure(
        InvalidQuantityAdjustment(
          IncompatibleUnitAdjustment(
            currentUnit: menuItem.unit,
            requestedUnit: requestedUnit,
          ),
        ),
      );
    }

    final parseResult = Quantity.parse(rawQuantity);
    switch (parseResult) {
      case Failure<Quantity, QuantityFailure>(error: final cause):
        return Failure(InvalidQuantityAdjustment(cause));
      case Success<Quantity, QuantityFailure>(value: final parsed):
        final normalized = normalizeMetric(parsed, requestedUnit);
        return Success(
          menuItem.withAdjustedQuantity(
            quantity: normalized.quantity,
            unit: normalized.unit,
          ),
        );
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ShoppingList) return false;
    if (other.householdId != householdId ||
        other.items.length != items.length) {
      return false;
    }
    for (var i = 0; i < items.length; i++) {
      if (other.items[i] != items[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(householdId, Object.hashAll(items));

  @override
  String toString() => 'ShoppingList($householdId, items: ${items.length})';
}
