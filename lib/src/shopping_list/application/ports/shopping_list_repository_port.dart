import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

abstract interface class ShoppingListRepositoryPort {
  Stream<ShoppingList> watchShoppingList(HouseholdId householdId);

  Future<Result<ShoppingList, InfrastructureFailure>> getShoppingList(
    HouseholdId householdId,
  );

  Future<Result<Unit, InfrastructureFailure>> replacePendingMenuItems({
    required HouseholdId householdId,
    required List<MenuShoppingItem> newPendingItems,
  });

  Future<Result<FreeShoppingItem, InfrastructureFailure>> addFreeItem(
    FreeShoppingItem item,
  );

  Future<Result<Unit, AppFailure<ShoppingListFailure>>> deleteFreeItem({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
  });

  Future<Result<Unit, AppFailure<ShoppingListFailure>>> setItemPurchased({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required bool isPurchased,
  });

  Future<Result<Unit, AppFailure<ShoppingListFailure>>>
  adjustPendingMenuItemQuantity({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required Quantity newQuantity,
    required CanonicalUnit newUnit,
  });

  Future<Result<Unit, InfrastructureFailure>> resetActiveMenuAndClearPurchased(
    HouseholdId householdId,
  );
}
