import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

final class FakeWeeklyMenuRepository
    implements WeeklyMenuRepositoryPort, RecipeUsageQueryPort {
  FakeWeeklyMenuRepository({
    List<DishAssignment> initialAssignments = const [],
  }) {
    for (final assignment in initialAssignments) {
      _assignmentsByHousehold.putIfAbsent(
            assignment.householdId.value,
            () => {},
          )[assignment.id.value] =
          assignment;
    }
  }

  final Map<String, Map<String, DishAssignment>> _assignmentsByHousehold = {};
  final StreamController<(HouseholdId, ActiveWeeklyMenu)> _updates =
      StreamController<(HouseholdId, ActiveWeeklyMenu)>.broadcast();

  InfrastructureFailure? nextReadFailure;
  InfrastructureFailure? nextWriteFailure;
  InfrastructureFailure? nextUsageQueryFailure;

  ActiveWeeklyMenu _snapshot(HouseholdId householdId) {
    final map = _assignmentsByHousehold[householdId.value];
    if (map == null || map.isEmpty) {
      return ActiveWeeklyMenu(householdId: householdId);
    }
    final list =
        map.values.toList()..sort((a, b) {
          final bySlot = a.slot.compareTo(b.slot);
          if (bySlot != 0) return bySlot;
          final byCreatedAt = a.createdAt.compareTo(b.createdAt);
          if (byCreatedAt != 0) return byCreatedAt;
          return a.id.value.compareTo(b.id.value);
        });
    return ActiveWeeklyMenu(householdId: householdId, assignments: list);
  }

  void _emit(HouseholdId householdId) {
    if (!_updates.isClosed) {
      _updates.add((householdId, _snapshot(householdId)));
    }
  }

  void clearHouseholdMenu(HouseholdId householdId) {
    _assignmentsByHousehold.remove(householdId.value);
    _emit(householdId);
  }

  @override
  Stream<ActiveWeeklyMenu> watchActiveMenu(HouseholdId householdId) async* {
    yield _snapshot(householdId);
    yield* _updates.stream
        .where((event) => event.$1 == householdId)
        .map((event) => event.$2);
  }

  @override
  Future<Result<ActiveWeeklyMenu, InfrastructureFailure>> getActiveMenu(
    HouseholdId householdId,
  ) async {
    final failure = nextReadFailure;
    if (failure != null) {
      return Failure(failure);
    }
    return Success(_snapshot(householdId));
  }

  @override
  Future<Result<DishAssignment, AppFailure<WeeklyMenuFailure>>>
  addDishAssignment(DishAssignment assignment) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(InfraFailure(failure));
    }
    _assignmentsByHousehold.putIfAbsent(
          assignment.householdId.value,
          () => {},
        )[assignment.id.value] =
        assignment;
    _emit(assignment.householdId);
    return Success(assignment);
  }

  @override
  Future<Result<Unit, AppFailure<WeeklyMenuFailure>>> removeDishAssignment({
    required HouseholdId householdId,
    required AssignmentId assignmentId,
  }) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(InfraFailure(failure));
    }
    final map = _assignmentsByHousehold[householdId.value];
    if (map == null || map.remove(assignmentId.value) == null) {
      return Failure(BusinessFailure(AssignmentNotFound(assignmentId)));
    }
    _emit(householdId);
    return const Success(Unit.value);
  }

  @override
  Stream<bool> watchIsRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) =>
      watchActiveMenu(
        householdId,
      ).map((menu) => menu.isRecipeInUse(recipeId)).distinct();

  @override
  Future<Result<bool, InfrastructureFailure>> isRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async {
    final failure = nextUsageQueryFailure ?? nextReadFailure;
    if (failure != null) {
      return Failure(failure);
    }
    return Success(_snapshot(householdId).isRecipeInUse(recipeId));
  }

  Future<void> dispose() => _updates.close();
}
