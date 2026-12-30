import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class Recipe {
  Recipe._({
    required this.id,
    required this.householdId,
    required this.title,
    required Set<MealSlotType> mealSlots,
    required List<RecipeIngredient> ingredients,
    required this.instructions,
    required this.createdAt,
  }) : mealSlots = Set<MealSlotType>.unmodifiable(mealSlots),
       ingredients = List<RecipeIngredient>.unmodifiable(ingredients);

  final RecipeId id;
  final HouseholdId householdId;
  final String title;
  final Set<MealSlotType> mealSlots;
  final List<RecipeIngredient> ingredients;
  final String instructions;
  final DateTime createdAt;

  static Result<Recipe, RecipeFailure> create({
    required RecipeId id,
    required HouseholdId householdId,
    required String title,
    required Set<MealSlotType> mealSlots,
    required List<RecipeIngredientInput> ingredients,
    required RecipeIngredientId Function(int index) ingredientIdBuilder,
    String instructions = '',
    required DateTime createdAt,
  }) {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      return const Failure(EmptyRecipeTitle());
    }
    if (mealSlots.isEmpty) {
      return const Failure(EmptyRecipeMealSlots());
    }
    if (ingredients.isEmpty) {
      return const Failure(EmptyRecipeIngredients());
    }

    final sortedMealSlots =
        mealSlots.toList()..sort((a, b) => a.sortIndex.compareTo(b.sortIndex));

    final validatedIngredients = <RecipeIngredient>[];
    for (var i = 0; i < ingredients.length; i++) {
      final input = ingredients[i];
      final result = RecipeIngredient.create(
        id: input.id ?? ingredientIdBuilder(i),
        ingredientIndex: i,
        name: input.name,
        unit: input.unit,
        rawQuantity: input.rawQuantity,
        sortOrder: i,
      );
      switch (result) {
        case Failure<RecipeIngredient, RecipeFailure>(error: final failure):
          return Failure(failure);
        case Success<RecipeIngredient, RecipeFailure>(value: final ingredient):
          validatedIngredients.add(ingredient);
      }
    }

    return Success(
      Recipe._(
        id: id,
        householdId: householdId,
        title: trimmedTitle,
        mealSlots: Set<MealSlotType>.of(sortedMealSlots),
        ingredients: validatedIngredients,
        instructions: instructions.trim(),
        createdAt: createdAt.toUtc(),
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Recipe) return false;
    if (other.id != id ||
        other.householdId != householdId ||
        other.title != title ||
        other.instructions != instructions ||
        other.createdAt != createdAt ||
        other.mealSlots.length != mealSlots.length ||
        other.ingredients.length != ingredients.length) {
      return false;
    }
    if (!other.mealSlots.containsAll(mealSlots)) {
      return false;
    }
    for (var i = 0; i < ingredients.length; i++) {
      if (other.ingredients[i] != ingredients[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    householdId,
    title,
    Object.hashAll(mealSlots),
    instructions,
    createdAt,
    Object.hashAll(ingredients),
  );

  @override
  String toString() =>
      'Recipe($id, $householdId, "$title", mealSlots: ${mealSlots.map((s) => s.dbCode).join(',')}, ingredients: ${ingredients.length})';
}
