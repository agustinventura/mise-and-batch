import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/create_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/delete_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/application/update_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';

final recipesHouseholdIdProvider = Provider<HouseholdId>(
  (ref) =>
      throw UnimplementedError('Override recipesHouseholdIdProvider in root'),
);

final recipeRepositoryPortProvider = Provider<RecipeRepositoryPort>(
  (ref) =>
      throw UnimplementedError('Override recipeRepositoryPortProvider in root'),
);

final recipeUsageQueryPortProvider = Provider<RecipeUsageQueryPort>(
  (ref) =>
      throw UnimplementedError('Override recipeUsageQueryPortProvider in root'),
);

final selectedRecipeMealSlotFilterProvider = StateProvider<MealSlotType?>(
  (ref) => null,
);

final recipesStreamProvider = StreamProvider<List<Recipe>>((ref) {
  final householdId = ref.watch(recipesHouseholdIdProvider);
  final repository = ref.watch(recipeRepositoryPortProvider);
  return repository.watchRecipes(householdId);
});

final recipeByIdProvider = Provider.family<AsyncValue<Recipe?>, RecipeId>((
  ref,
  recipeId,
) {
  final recipesAsync = ref.watch(recipesStreamProvider);
  return recipesAsync.whenData((recipes) {
    for (final recipe in recipes) {
      if (recipe.id == recipeId) {
        return recipe;
      }
    }
    return null;
  });
});

final isRecipeInActiveMenuProvider = StreamProvider.family<bool, RecipeId>((
  ref,
  recipeId,
) {
  final householdId = ref.watch(recipesHouseholdIdProvider);
  final usageQuery = ref.watch(recipeUsageQueryPortProvider);
  return usageQuery.watchIsRecipeInActiveMenu(
    householdId: householdId,
    recipeId: recipeId,
  );
});

final createRecipeUseCaseProvider = Provider<CreateRecipeUseCase>((ref) {
  return CreateRecipeUseCase(
    recipeRepository: ref.watch(recipeRepositoryPortProvider),
    idGenerator: ref.watch(idGeneratorPortProvider),
  );
});

final updateRecipeUseCaseProvider = Provider<UpdateRecipeUseCase>((ref) {
  return UpdateRecipeUseCase(
    recipeRepository: ref.watch(recipeRepositoryPortProvider),
    recipeUsageQuery: ref.watch(recipeUsageQueryPortProvider),
    idGenerator: ref.watch(idGeneratorPortProvider),
  );
});

final deleteRecipeUseCaseProvider = Provider<DeleteRecipeUseCase>((ref) {
  return DeleteRecipeUseCase(
    recipeRepository: ref.watch(recipeRepositoryPortProvider),
    recipeUsageQuery: ref.watch(recipeUsageQueryPortProvider),
  );
});
