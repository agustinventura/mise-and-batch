import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/generate_shopping_list_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/application/start_new_weekly_menu_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_cycle_port.dart';

final class ShoppingListWeeklyMenuCycleAdapter implements WeeklyMenuCyclePort {
  ShoppingListWeeklyMenuCycleAdapter({
    required ShoppingListRepositoryPort shoppingListRepository,
    required GenerateShoppingListUseCase generateShoppingListUseCase,
    required StartNewWeeklyMenuUseCase startNewWeeklyMenuUseCase,
  }) : _shoppingListRepository = shoppingListRepository,
       _generateShoppingListUseCase = generateShoppingListUseCase,
       _startNewWeeklyMenuUseCase = startNewWeeklyMenuUseCase;

  final ShoppingListRepositoryPort _shoppingListRepository;
  final GenerateShoppingListUseCase _generateShoppingListUseCase;
  final StartNewWeeklyMenuUseCase _startNewWeeklyMenuUseCase;

  @override
  Stream<bool> watchHasGeneratedMenuItems(HouseholdId householdId) =>
      _shoppingListRepository
          .watchShoppingList(householdId)
          .map((list) => list.hasGeneratedMenuItems)
          .distinct();

  @override
  Future<Result<Unit, InfrastructureFailure>> generateShoppingList(
    HouseholdId householdId,
  ) {
    return _generateShoppingListUseCase.execute(householdId);
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> startNewWeeklyMenu(
    HouseholdId householdId,
  ) {
    return _startNewWeeklyMenuUseCase.execute(householdId);
  }
}
