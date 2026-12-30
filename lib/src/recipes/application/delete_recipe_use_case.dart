import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class DeleteRecipeUseCase {
  const DeleteRecipeUseCase({
    required RecipeRepositoryPort recipeRepository,
    required RecipeUsageQueryPort recipeUsageQuery,
  }) : _recipeRepository = recipeRepository,
       _recipeUsageQuery = recipeUsageQuery;

  final RecipeRepositoryPort _recipeRepository;
  final RecipeUsageQueryPort _recipeUsageQuery;

  Future<Result<Unit, AppFailure<RecipeFailure>>> execute({
    required HouseholdId householdId,
    required RecipeId recipeId,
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

    return _recipeRepository.deleteRecipe(
      householdId: householdId,
      recipeId: recipeId,
    );
  }
}
