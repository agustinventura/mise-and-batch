import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

final class AdjustPendingMenuItemQuantityUseCase {
  AdjustPendingMenuItemQuantityUseCase({
    required ShoppingListRepositoryPort shoppingListRepository,
  }) : _shoppingListRepository = shoppingListRepository;

  final ShoppingListRepositoryPort _shoppingListRepository;

  Future<Result<MenuShoppingItem, AppFailure<ShoppingListFailure>>> execute({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required String rawQuantity,
    required CanonicalUnit requestedUnit,
  }) async {
    final listResult = await _shoppingListRepository.getShoppingList(
      householdId,
    );
    switch (listResult) {
      case Failure<ShoppingList, InfrastructureFailure>(error: final failure):
        return Failure(InfraFailure(failure));
      case Success<ShoppingList, InfrastructureFailure>(value: final list):
        final adjustedResult = list.adjustMenuItemQuantity(
          itemId: itemId,
          rawQuantity: rawQuantity,
          requestedUnit: requestedUnit,
        );
        switch (adjustedResult) {
          case Failure<MenuShoppingItem, ShoppingListFailure>(
            error: final failure,
          ):
            return Failure(BusinessFailure(failure));
          case Success<MenuShoppingItem, ShoppingListFailure>(
            value: final adjustedItem,
          ):
            final persistResult = await _shoppingListRepository
                .adjustPendingMenuItemQuantity(
                  householdId: householdId,
                  itemId: itemId,
                  newQuantity: adjustedItem.quantity!,
                  newUnit: adjustedItem.unit,
                );
            return switch (persistResult) {
              Success<Unit, AppFailure<ShoppingListFailure>>() => Success(
                adjustedItem,
              ),
              Failure<Unit, AppFailure<ShoppingListFailure>>(
                error: final failure,
              ) =>
                Failure(failure),
            };
        }
    }
  }
}
