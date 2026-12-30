import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

/// Puerto DIP: declarado en recipes/application/ports e implementado por weekly_menu.
abstract interface class RecipeUsageQueryPort {
  Stream<bool> watchIsRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  });
  Future<Result<bool, InfrastructureFailure>> isRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  });
}
