import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';

/// Adaptador DIP que implementa [RecipeUsageQueryPort] sobre el menú activo.
final class WeeklyMenuRecipeUsageQuery implements RecipeUsageQueryPort {
  const WeeklyMenuRecipeUsageQuery({
    required WeeklyMenuRepositoryPort weeklyMenuRepository,
  }) : _weeklyMenuRepository = weeklyMenuRepository;

  final WeeklyMenuRepositoryPort _weeklyMenuRepository;

  @override
  Stream<bool> watchIsRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) =>
      _weeklyMenuRepository
          .watchActiveMenu(householdId)
          .map((menu) => menu.isRecipeInUse(recipeId))
          .distinct();

  @override
  Future<Result<bool, InfrastructureFailure>> isRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async {
    final result = await _weeklyMenuRepository.getActiveMenu(householdId);
    return switch (result) {
      Failure<ActiveWeeklyMenu, InfrastructureFailure>(error: final failure) =>
        Failure(failure),
      Success<ActiveWeeklyMenu, InfrastructureFailure>(value: final menu) =>
        Success(menu.isRecipeInUse(recipeId)),
    };
  }
}
