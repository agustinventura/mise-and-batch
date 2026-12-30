import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

abstract interface class RecipeRepositoryPort {
  Stream<List<Recipe>> watchRecipes(HouseholdId householdId);
  Future<Result<List<Recipe>, InfrastructureFailure>> getRecipes(
    HouseholdId householdId,
  );
  Future<Result<Recipe, AppFailure<RecipeFailure>>> saveRecipe(Recipe recipe);
  Future<Result<Unit, AppFailure<RecipeFailure>>> deleteRecipe({
    required HouseholdId householdId,
    required RecipeId recipeId,
  });
}
