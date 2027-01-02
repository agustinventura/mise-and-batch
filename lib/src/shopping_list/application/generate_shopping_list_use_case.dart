import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/consolidation_engine.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';

final class GenerateShoppingListUseCase {
  GenerateShoppingListUseCase({
    required WeeklyMenuRepositoryPort weeklyMenuRepository,
    required RecipeRepositoryPort recipeRepository,
    required ShoppingListRepositoryPort shoppingListRepository,
    required IdGeneratorPort idGenerator,
    ConsolidationEngine consolidationEngine = const ConsolidationEngine(),
    DateTime Function()? now,
  }) : _weeklyMenuRepository = weeklyMenuRepository,
       _recipeRepository = recipeRepository,
       _shoppingListRepository = shoppingListRepository,
       _idGenerator = idGenerator,
       _consolidationEngine = consolidationEngine,
       _now = now ?? _defaultNow;

  final WeeklyMenuRepositoryPort _weeklyMenuRepository;
  final RecipeRepositoryPort _recipeRepository;
  final ShoppingListRepositoryPort _shoppingListRepository;
  final IdGeneratorPort _idGenerator;
  final ConsolidationEngine _consolidationEngine;
  final DateTime Function() _now;

  static DateTime _defaultNow() => DateTime.now().toUtc();

  Future<Result<Unit, InfrastructureFailure>> execute(
    HouseholdId householdId,
  ) async {
    final menuResult = await _weeklyMenuRepository.getActiveMenu(householdId);
    final menu = switch (menuResult) {
      Failure<ActiveWeeklyMenu, InfrastructureFailure>(error: final failure) =>
        failure,
      Success<ActiveWeeklyMenu, InfrastructureFailure>(value: final value) =>
        value,
    };
    if (menu is InfrastructureFailure) {
      return Failure(menu);
    }

    final recipesResult = await _recipeRepository.getRecipes(householdId);
    final recipes = switch (recipesResult) {
      Failure<List<Recipe>, InfrastructureFailure>(error: final failure) =>
        failure,
      Success<List<Recipe>, InfrastructureFailure>(value: final value) => value,
    };
    if (recipes is InfrastructureFailure) {
      return Failure(recipes);
    }

    final consolidated = _consolidationEngine.consolidate(
      menu: menu as ActiveWeeklyMenu,
      recipes: recipes as List<Recipe>,
    );
    final timestamp = _now().toUtc();

    final newPendingItems = <MenuShoppingItem>[];
    for (final entry in consolidated) {
      final itemResult = MenuShoppingItem.create(
        id: ShoppingItemId(_idGenerator.generateUuid()),
        householdId: householdId,
        displayName: entry.displayName,
        unit: entry.unit,
        quantity: entry.quantity,
        isPurchased: false,
        createdAt: timestamp,
      );
      switch (itemResult) {
        case Success<MenuShoppingItem, ShoppingListFailure>(value: final item):
          newPendingItems.add(item);
        case Failure<MenuShoppingItem, ShoppingListFailure>(error: final error):
          throw StateError(
            'ConsolidationEngine produjo un ítem inválido: $error',
          );
      }
    }

    return _shoppingListRepository.replacePendingMenuItems(
      householdId: householdId,
      newPendingItems: newPendingItems,
    );
  }
}
