import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';

final class StartNewWeeklyMenuUseCase {
  StartNewWeeklyMenuUseCase({
    required ShoppingListRepositoryPort shoppingListRepository,
  }) : _shoppingListRepository = shoppingListRepository;

  final ShoppingListRepositoryPort _shoppingListRepository;

  Future<Result<Unit, InfrastructureFailure>> execute(HouseholdId householdId) {
    return _shoppingListRepository.resetActiveMenuAndClearPurchased(
      householdId,
    );
  }
}
