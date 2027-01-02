import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';

final class ToggleShoppingItemPurchasedUseCase {
  ToggleShoppingItemPurchasedUseCase({
    required ShoppingListRepositoryPort shoppingListRepository,
  }) : _shoppingListRepository = shoppingListRepository;

  final ShoppingListRepositoryPort _shoppingListRepository;

  Future<Result<Unit, AppFailure<ShoppingListFailure>>> execute({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required bool isPurchased,
  }) {
    return _shoppingListRepository.setItemPurchased(
      householdId: householdId,
      itemId: itemId,
      isPurchased: isPurchased,
    );
  }
}
