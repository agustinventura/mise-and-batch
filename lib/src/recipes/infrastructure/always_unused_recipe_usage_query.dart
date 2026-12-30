import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

/// Adaptador nulo del Hito 0.1 hasta que exista el módulo `weekly_menu`.
final class AlwaysUnusedRecipeUsageQuery implements RecipeUsageQueryPort {
  const AlwaysUnusedRecipeUsageQuery();

  @override
  Future<Result<bool, InfrastructureFailure>> isRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async {
    return const Success(false);
  }

  @override
  Stream<bool> watchIsRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) {
    return Stream<bool>.value(false);
  }
}
