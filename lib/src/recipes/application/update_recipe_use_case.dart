import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class UpdateRecipeUseCase {
  const UpdateRecipeUseCase({
    required RecipeRepositoryPort recipeRepository,
    required RecipeUsageQueryPort recipeUsageQuery,
    required IdGeneratorPort idGenerator,
  }) : _recipeRepository = recipeRepository,
       _recipeUsageQuery = recipeUsageQuery,
       _idGenerator = idGenerator;

  final RecipeRepositoryPort _recipeRepository;
  final RecipeUsageQueryPort _recipeUsageQuery;
  final IdGeneratorPort _idGenerator;

  Future<Result<Recipe, AppFailure<RecipeFailure>>> execute({
    required HouseholdId householdId,
    required RecipeId recipeId,
    required String title,
    required Set<MealSlotType> mealSlots,
    required List<RecipeIngredientInput> ingredients,
    String instructions = '',
  }) async {
    final inUseResult = await _recipeUsageQuery.isRecipeInActiveMenu(
      householdId: householdId,
      recipeId: recipeId,
    );
    switch (inUseResult) {
      case Failure<bool, InfrastructureFailure>(error: final failure):
        return Failure(InfraFailure(failure));
      case Success<bool, InfrastructureFailure>(value: final isInUse):
        if (isInUse) {
          return Failure(BusinessFailure(RecipeInUseInActiveMenu(recipeId)));
        }
    }

    final recipesResult = await _recipeRepository.getRecipes(householdId);
    final Recipe existing;
    switch (recipesResult) {
      case Failure<List<Recipe>, InfrastructureFailure>(error: final failure):
        return Failure(InfraFailure(failure));
      case Success<List<Recipe>, InfrastructureFailure>(value: final recipes):
        Recipe? found;
        for (final recipe in recipes) {
          if (recipe.id == recipeId) {
            found = recipe;
            break;
          }
        }
        if (found == null) {
          return Failure(BusinessFailure(RecipeNotFound(recipeId)));
        }
        existing = found;
    }

    final updatedResult = Recipe.create(
      id: existing.id,
      householdId: householdId,
      title: title,
      mealSlots: mealSlots,
      ingredients: ingredients,
      ingredientIdBuilder:
          (_) => RecipeIngredientId(_idGenerator.generateUuid()),
      instructions: instructions,
      createdAt: existing.createdAt,
    );

    return switch (updatedResult) {
      Failure<Recipe, RecipeFailure>(error: final failure) => Failure(
        BusinessFailure(failure),
      ),
      Success<Recipe, RecipeFailure>(value: final recipe) =>
        await _recipeRepository.saveRecipe(recipe),
    };
  }
}
