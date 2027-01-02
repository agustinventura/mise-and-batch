import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/providers.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_cycle_port.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/providers.dart';

List<Override> buildProductionOverrides({
  required HouseholdId householdId,
  required SyncStatusPort syncStatusPort,
  required DiagnosticLogger logger,
  required IdGeneratorPort idGenerator,
  required HouseholdRepositoryPort householdRepository,
  required ActiveProfileStorePort activeProfileStore,
  required RecipeRepositoryPort recipeRepository,
  required RecipeUsageQueryPort recipeUsageQuery,
  required WeeklyMenuRepositoryPort weeklyMenuRepository,
  required ShoppingListRepositoryPort shoppingListRepository,
  required WeeklyMenuCyclePort weeklyMenuCyclePort,
}) {
  return [
    syncStatusPortProvider.overrideWithValue(syncStatusPort),
    diagnosticLoggerProvider.overrideWithValue(logger),
    idGeneratorPortProvider.overrideWithValue(idGenerator),
    activeHouseholdIdProvider.overrideWithValue(householdId),
    householdRepositoryPortProvider.overrideWithValue(householdRepository),
    activeProfileStorePortProvider.overrideWithValue(activeProfileStore),
    recipesHouseholdIdProvider.overrideWithValue(householdId),
    recipeRepositoryPortProvider.overrideWithValue(recipeRepository),
    recipeUsageQueryPortProvider.overrideWithValue(recipeUsageQuery),
    weeklyMenuHouseholdIdProvider.overrideWithValue(householdId),
    weeklyMenuRepositoryPortProvider.overrideWithValue(weeklyMenuRepository),
    weeklyMenuCyclePortProvider.overrideWithValue(weeklyMenuCyclePort),
    weeklyMenuHouseholdRepositoryPortProvider.overrideWithValue(
      householdRepository,
    ),
    weeklyMenuRecipeRepositoryPortProvider.overrideWithValue(recipeRepository),
    shoppingListHouseholdIdProvider.overrideWithValue(householdId),
    shoppingListRepositoryPortProvider.overrideWithValue(
      shoppingListRepository,
    ),
  ];
}
