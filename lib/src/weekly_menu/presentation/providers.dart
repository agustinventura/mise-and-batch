import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';
import 'package:mise_and_batch/src/weekly_menu/application/assign_dish_to_slot_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_cycle_port.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/application/remove_dish_assignment_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';

final weeklyMenuHouseholdIdProvider = Provider<HouseholdId>(
  (ref) =>
      throw UnimplementedError(
        'Override weeklyMenuHouseholdIdProvider in root',
      ),
);

final weeklyMenuRepositoryPortProvider = Provider<WeeklyMenuRepositoryPort>(
  (ref) =>
      throw UnimplementedError(
        'Override weeklyMenuRepositoryPortProvider in root',
      ),
);

final weeklyMenuCyclePortProvider = Provider<WeeklyMenuCyclePort>(
  (ref) =>
      throw UnimplementedError('Override weeklyMenuCyclePortProvider in root'),
);

final hasGeneratedMenuItemsStreamProvider = StreamProvider<bool>((ref) {
  final householdId = ref.watch(weeklyMenuHouseholdIdProvider);
  final cyclePort = ref.watch(weeklyMenuCyclePortProvider);
  return cyclePort.watchHasGeneratedMenuItems(householdId);
});

final weeklyMenuHouseholdRepositoryPortProvider =
    Provider<HouseholdRepositoryPort>(
      (ref) =>
          throw UnimplementedError(
            'Override weeklyMenuHouseholdRepositoryPortProvider in root',
          ),
    );

final weeklyMenuRecipeRepositoryPortProvider = Provider<RecipeRepositoryPort>(
  (ref) =>
      throw UnimplementedError(
        'Override weeklyMenuRecipeRepositoryPortProvider in root',
      ),
);

final activeWeeklyMenuStreamProvider = StreamProvider<ActiveWeeklyMenu>((ref) {
  final householdId = ref.watch(weeklyMenuHouseholdIdProvider);
  final repository = ref.watch(weeklyMenuRepositoryPortProvider);
  return repository.watchActiveMenu(householdId);
});

final weeklyMenuHouseholdStreamProvider = StreamProvider<Household>((ref) {
  final householdId = ref.watch(weeklyMenuHouseholdIdProvider);
  final repository = ref.watch(weeklyMenuHouseholdRepositoryPortProvider);
  return repository.watchHousehold(householdId);
});

final weeklyMenuRecipesStreamProvider = StreamProvider<List<Recipe>>((ref) {
  final householdId = ref.watch(weeklyMenuHouseholdIdProvider);
  final repository = ref.watch(weeklyMenuRecipeRepositoryPortProvider);
  return repository.watchRecipes(householdId);
});

final assignDishToSlotUseCaseProvider = Provider<AssignDishToSlotUseCase>((
  ref,
) {
  return AssignDishToSlotUseCase(
    weeklyMenuRepository: ref.watch(weeklyMenuRepositoryPortProvider),
    householdRepository: ref.watch(weeklyMenuHouseholdRepositoryPortProvider),
    recipeRepository: ref.watch(weeklyMenuRecipeRepositoryPortProvider),
    idGenerator: ref.watch(idGeneratorPortProvider),
  );
});

final removeDishAssignmentUseCaseProvider =
    Provider<RemoveDishAssignmentUseCase>((ref) {
      return RemoveDishAssignmentUseCase(
        weeklyMenuRepository: ref.watch(weeklyMenuRepositoryPortProvider),
      );
    });
