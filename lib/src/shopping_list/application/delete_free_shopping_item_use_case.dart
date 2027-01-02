import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

final class DeleteFreeShoppingItemUseCase {
  DeleteFreeShoppingItemUseCase({
    required ShoppingListRepositoryPort shoppingListRepository,
  }) : _shoppingListRepository = shoppingListRepository;

  final ShoppingListRepositoryPort _shoppingListRepository;

  Future<Result<Unit, AppFailure<ShoppingListFailure>>> execute({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
  }) async {
    final listResult = await _shoppingListRepository.getShoppingList(
      householdId,
    );
    switch (listResult) {
      case Failure<ShoppingList, InfrastructureFailure>(error: final failure):
        return Failure(InfraFailure(failure));
      case Success<ShoppingList, InfrastructureFailure>(value: final list):
        final item = list.findById(itemId);
        if (item == null) {
          return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
        }
        if (item is MenuShoppingItem) {
          return const Failure(BusinessFailure(CannotDeleteMenuItemAsFree()));
        }
    }

    return _shoppingListRepository.deleteFreeItem(
      householdId: householdId,
      itemId: itemId,
    );
  }
}
