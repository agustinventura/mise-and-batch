import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class FakeRecipeRepository implements RecipeRepositoryPort {
  FakeRecipeRepository({List<Recipe> initialRecipes = const []}) {
    for (final recipe in initialRecipes) {
      _recipesByHousehold.putIfAbsent(recipe.householdId.value, () => {})[recipe
              .id
              .value] =
          recipe;
    }
  }

  final Map<String, Map<String, Recipe>> _recipesByHousehold = {};
  final Set<String> _forcedInUseRecipeKeys = {};
  final StreamController<(HouseholdId, List<Recipe>)> _updates =
      StreamController<(HouseholdId, List<Recipe>)>.broadcast();

  InfrastructureFailure? nextReadFailure;
  InfrastructureFailure? nextWriteFailure;

  String _key(HouseholdId householdId, RecipeId recipeId) =>
      '${householdId.value}::${recipeId.value}';

  void simulateConcurrentInUse(HouseholdId householdId, RecipeId recipeId) {
    _forcedInUseRecipeKeys.add(_key(householdId, recipeId));
  }

  void clearConcurrentInUse(HouseholdId householdId, RecipeId recipeId) {
    _forcedInUseRecipeKeys.remove(_key(householdId, recipeId));
  }

  List<Recipe> _sortedSnapshot(HouseholdId householdId) {
    final map = _recipesByHousehold[householdId.value];
    if (map == null || map.isEmpty) {
      return const [];
    }
    final list =
        map.values.toList()..sort((a, b) {
          final byTitle = a.title.toLowerCase().compareTo(
            b.title.toLowerCase(),
          );
          if (byTitle != 0) return byTitle;
          return a.id.value.compareTo(b.id.value);
        });
    return List<Recipe>.unmodifiable(list);
  }

  void _emit(HouseholdId householdId) {
    if (!_updates.isClosed) {
      _updates.add((householdId, _sortedSnapshot(householdId)));
    }
  }

  @override
  Stream<List<Recipe>> watchRecipes(HouseholdId householdId) async* {
    yield _sortedSnapshot(householdId);
    yield* _updates.stream
        .where((event) => event.$1 == householdId)
        .map((event) => event.$2);
  }

  @override
  Future<Result<List<Recipe>, InfrastructureFailure>> getRecipes(
    HouseholdId householdId,
  ) async {
    final failure = nextReadFailure;
    if (failure != null) {
      return Failure(failure);
    }
    return Success(_sortedSnapshot(householdId));
  }

  @override
  Future<Result<Recipe, AppFailure<RecipeFailure>>> saveRecipe(
    Recipe recipe,
  ) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(InfraFailure(failure));
    }
    if (_forcedInUseRecipeKeys.contains(_key(recipe.householdId, recipe.id))) {
      return Failure(BusinessFailure(RecipeInUseInActiveMenu(recipe.id)));
    }
    _recipesByHousehold.putIfAbsent(recipe.householdId.value, () => {})[recipe
            .id
            .value] =
        recipe;
    _emit(recipe.householdId);
    return Success(recipe);
  }

  @override
  Future<Result<Unit, AppFailure<RecipeFailure>>> deleteRecipe({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(InfraFailure(failure));
    }
    if (_forcedInUseRecipeKeys.contains(_key(householdId, recipeId))) {
      return Failure(BusinessFailure(RecipeInUseInActiveMenu(recipeId)));
    }
    final map = _recipesByHousehold[householdId.value];
    if (map == null || map.remove(recipeId.value) == null) {
      return Failure(BusinessFailure(RecipeNotFound(recipeId)));
    }
    _emit(householdId);
    return const Success(Unit.value);
  }

  Future<void> dispose() => _updates.close();
}
