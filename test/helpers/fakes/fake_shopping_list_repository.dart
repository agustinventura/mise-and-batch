import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

final class FakeShoppingListRepository implements ShoppingListRepositoryPort {
  FakeShoppingListRepository({
    List<ShoppingListItem> initialItems = const [],
    void Function(HouseholdId householdId)? onResetActiveMenu,
  }) : _onResetActiveMenu = onResetActiveMenu {
    for (final item in initialItems) {
      _itemsByHousehold.putIfAbsent(item.householdId.value, () => {})[item
              .id
              .value] =
          item;
    }
  }

  final Map<String, Map<String, ShoppingListItem>> _itemsByHousehold = {};
  final StreamController<(HouseholdId, ShoppingList)> _updates =
      StreamController<(HouseholdId, ShoppingList)>.broadcast();
  final void Function(HouseholdId householdId)? _onResetActiveMenu;

  InfrastructureFailure? nextReadFailure;
  InfrastructureFailure? nextWriteFailure;

  ShoppingList _snapshot(HouseholdId householdId) {
    final map = _itemsByHousehold[householdId.value];
    if (map == null || map.isEmpty) {
      return ShoppingList(householdId: householdId);
    }
    final list = map.values.toList()..sort(ShoppingList.compareItems);
    return ShoppingList(householdId: householdId, items: list);
  }

  void _emit(HouseholdId householdId) {
    if (!_updates.isClosed) {
      _updates.add((householdId, _snapshot(householdId)));
    }
  }

  @override
  Stream<ShoppingList> watchShoppingList(HouseholdId householdId) async* {
    yield _snapshot(householdId);
    yield* _updates.stream
        .where((event) => event.$1 == householdId)
        .map((event) => event.$2);
  }

  @override
  Future<Result<ShoppingList, InfrastructureFailure>> getShoppingList(
    HouseholdId householdId,
  ) async {
    final failure = nextReadFailure;
    if (failure != null) {
      return Failure(failure);
    }
    return Success(_snapshot(householdId));
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> replacePendingMenuItems({
    required HouseholdId householdId,
    required List<MenuShoppingItem> newPendingItems,
  }) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(failure);
    }
    final map = _itemsByHousehold.putIfAbsent(householdId.value, () => {});
    final incomingKeys = <(String, Object)>{
      for (final item in newPendingItems)
        (item.displayName.trim().toLowerCase(), item.unit.family),
    };

    // 1. Eliminar todos los ítems pendientes de origen 'menu'
    map.removeWhere((_, item) => item is MenuShoppingItem && !item.isPurchased);

    // 2. Depurar ítems comprados de origen 'menu' que ya no estén en el nuevo menú
    map.removeWhere(
      (_, item) =>
          item is MenuShoppingItem &&
          item.isPurchased &&
          !incomingKeys.contains((
            item.displayName.trim().toLowerCase(),
            item.unit.family,
          )),
    );

    // 3. Insertar nuevos ítems pendientes omitiendo claves ya presentes en comprados
    final survivingPurchasedKeys = <(String, Object)>{
      for (final item in map.values.whereType<MenuShoppingItem>())
        if (item.isPurchased)
          (item.displayName.trim().toLowerCase(), item.unit.family),
    };
    for (final item in newPendingItems) {
      final key = (item.displayName.trim().toLowerCase(), item.unit.family);
      if (!survivingPurchasedKeys.contains(key)) {
        map[item.id.value] = item;
      }
    }

    _emit(householdId);
    return const Success(Unit.value);
  }

  @override
  Future<Result<FreeShoppingItem, InfrastructureFailure>> addFreeItem(
    FreeShoppingItem item,
  ) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(failure);
    }
    _itemsByHousehold.putIfAbsent(item.householdId.value, () => {})[item
            .id
            .value] =
        item;
    _emit(item.householdId);
    return Success(item);
  }

  @override
  Future<Result<Unit, AppFailure<ShoppingListFailure>>> deleteFreeItem({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
  }) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(InfraFailure(failure));
    }
    final map = _itemsByHousehold[householdId.value];
    final existing = map?[itemId.value];
    if (existing == null) {
      return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
    }
    if (existing is MenuShoppingItem) {
      return const Failure(BusinessFailure(CannotDeleteMenuItemAsFree()));
    }
    map!.remove(itemId.value);
    _emit(householdId);
    return const Success(Unit.value);
  }

  @override
  Future<Result<Unit, AppFailure<ShoppingListFailure>>> setItemPurchased({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required bool isPurchased,
  }) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(InfraFailure(failure));
    }
    final map = _itemsByHousehold[householdId.value];
    final existing = map?[itemId.value];
    if (existing == null) {
      return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
    }
    map![itemId.value] = existing.withPurchased(isPurchased);
    _emit(householdId);
    return const Success(Unit.value);
  }

  @override
  Future<Result<Unit, AppFailure<ShoppingListFailure>>>
  adjustPendingMenuItemQuantity({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required Quantity newQuantity,
    required CanonicalUnit newUnit,
  }) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(InfraFailure(failure));
    }
    final map = _itemsByHousehold[householdId.value];
    final existing = map?[itemId.value];
    if (existing == null) {
      return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
    }
    if (existing is FreeShoppingItem) {
      return const Failure(BusinessFailure(CannotAdjustFreeItem()));
    }
    final menuItem = existing as MenuShoppingItem;
    if (menuItem.isPurchased) {
      return const Failure(BusinessFailure(CannotAdjustPurchasedItem()));
    }
    if (!menuItem.unit.isNumeric || !newUnit.isNumeric) {
      return const Failure(
        BusinessFailure(
          InvalidQuantityAdjustment(QuantityNotAllowedForToTaste()),
        ),
      );
    }
    if (menuItem.unit.family != newUnit.family) {
      return Failure(
        BusinessFailure(
          InvalidQuantityAdjustment(
            IncompatibleUnitAdjustment(
              currentUnit: menuItem.unit,
              requestedUnit: newUnit,
            ),
          ),
        ),
      );
    }
    map![itemId.value] = menuItem.withAdjustedQuantity(
      quantity: newQuantity,
      unit: newUnit,
    );
    _emit(householdId);
    return const Success(Unit.value);
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> resetActiveMenuAndClearPurchased(
    HouseholdId householdId,
  ) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(failure);
    }
    _onResetActiveMenu?.call(householdId);
    final map = _itemsByHousehold[householdId.value];
    map?.removeWhere((_, item) => item.isPurchased);
    _emit(householdId);
    return const Success(Unit.value);
  }

  Future<void> dispose() => _updates.close();
}
