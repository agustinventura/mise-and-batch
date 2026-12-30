import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class FakeRecipeUsageQuery implements RecipeUsageQueryPort {
  final Set<String> _inUseKeys = {};
  final StreamController<(HouseholdId, RecipeId, bool)> _updates =
      StreamController<(HouseholdId, RecipeId, bool)>.broadcast();

  InfrastructureFailure? nextQueryFailure;

  String _key(HouseholdId householdId, RecipeId recipeId) =>
      '${householdId.value}::${recipeId.value}';

  void markInUse(HouseholdId householdId, RecipeId recipeId) {
    _inUseKeys.add(_key(householdId, recipeId));
    if (!_updates.isClosed) {
      _updates.add((householdId, recipeId, true));
    }
  }

  void markUnused(HouseholdId householdId, RecipeId recipeId) {
    _inUseKeys.remove(_key(householdId, recipeId));
    if (!_updates.isClosed) {
      _updates.add((householdId, recipeId, false));
    }
  }

  @override
  Future<Result<bool, InfrastructureFailure>> isRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async {
    final failure = nextQueryFailure;
    if (failure != null) {
      return Failure(failure);
    }
    return Success(_inUseKeys.contains(_key(householdId, recipeId)));
  }

  @override
  Stream<bool> watchIsRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async* {
    yield _inUseKeys.contains(_key(householdId, recipeId));
    yield* _updates.stream
        .where((event) => event.$1 == householdId && event.$2 == recipeId)
        .map((event) => event.$3);
  }

  Future<void> dispose() => _updates.close();
}
