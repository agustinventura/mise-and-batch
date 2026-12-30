import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class CreateRecipeUseCase {
  CreateRecipeUseCase({
    required RecipeRepositoryPort recipeRepository,
    required IdGeneratorPort idGenerator,
    DateTime Function()? now,
  }) : _recipeRepository = recipeRepository,
       _idGenerator = idGenerator,
       _now = now ?? _defaultNow;

  final RecipeRepositoryPort _recipeRepository;
  final IdGeneratorPort _idGenerator;
  final DateTime Function() _now;

  static DateTime _defaultNow() => DateTime.now().toUtc();

  Future<Result<Recipe, AppFailure<RecipeFailure>>> execute({
    required HouseholdId householdId,
    required String title,
    required Set<MealSlotType> mealSlots,
    required List<RecipeIngredientInput> ingredients,
    String instructions = '',
  }) async {
    final recipeResult = Recipe.create(
      id: RecipeId(_idGenerator.generateUuid()),
      householdId: householdId,
      title: title,
      mealSlots: mealSlots,
      ingredients: ingredients,
      ingredientIdBuilder:
          (_) => RecipeIngredientId(_idGenerator.generateUuid()),
      instructions: instructions,
      createdAt: _now(),
    );

    return switch (recipeResult) {
      Failure<Recipe, RecipeFailure>(error: final failure) => Failure(
        BusinessFailure(failure),
      ),
      Success<Recipe, RecipeFailure>(value: final recipe) =>
        await _recipeRepository.saveRecipe(recipe),
    };
  }
}
