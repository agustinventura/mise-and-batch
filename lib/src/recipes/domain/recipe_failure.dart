import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';

sealed class RecipeFailure {
  const RecipeFailure();
}

final class EmptyRecipeTitle extends RecipeFailure {
  const EmptyRecipeTitle();
}

final class EmptyRecipeMealSlots extends RecipeFailure {
  const EmptyRecipeMealSlots();
}

final class EmptyRecipeIngredients extends RecipeFailure {
  const EmptyRecipeIngredients();
}

final class EmptyIngredientName extends RecipeFailure {
  const EmptyIngredientName(this.ingredientIndex);

  final int ingredientIndex;
}

final class InvalidIngredientQuantity extends RecipeFailure {
  const InvalidIngredientQuantity({
    required this.ingredientIndex,
    required this.cause,
  });

  final int ingredientIndex;
  final QuantityFailure cause;
}

final class RecipeInUseInActiveMenu extends RecipeFailure {
  const RecipeInUseInActiveMenu(this.recipeId);

  final RecipeId recipeId;
}

final class RecipeNotFound extends RecipeFailure {
  const RecipeNotFound(this.recipeId);

  final RecipeId recipeId;
}
