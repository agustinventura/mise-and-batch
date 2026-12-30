import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_cycle_port.dart';

final class FakeWeeklyMenuCyclePort implements WeeklyMenuCyclePort {
  final Map<String, bool> _hasGeneratedByHousehold = {};
  final StreamController<(HouseholdId, bool)> _updates =
      StreamController<(HouseholdId, bool)>.broadcast();

  final List<HouseholdId> generateCalls = [];
  final List<HouseholdId> startNewMenuCalls = [];
  InfrastructureFailure? nextFailure;

  void setHasGeneratedMenuItems(HouseholdId householdId, bool value) {
    _hasGeneratedByHousehold[householdId.value] = value;
    if (!_updates.isClosed) {
      _updates.add((householdId, value));
    }
  }

  @override
  Stream<bool> watchHasGeneratedMenuItems(HouseholdId householdId) async* {
    yield _hasGeneratedByHousehold[householdId.value] ?? false;
    yield* _updates.stream
        .where((event) => event.$1 == householdId)
        .map((event) => event.$2);
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> generateShoppingList(
    HouseholdId householdId,
  ) async {
    generateCalls.add(householdId);
    final failure = nextFailure;
    if (failure != null) {
      return Failure(failure);
    }
    setHasGeneratedMenuItems(householdId, true);
    return const Success(Unit.value);
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> startNewWeeklyMenu(
    HouseholdId householdId,
  ) async {
    startNewMenuCalls.add(householdId);
    final failure = nextFailure;
    if (failure != null) {
      return Failure(failure);
    }
    return const Success(Unit.value);
  }

  Future<void> dispose() => _updates.close();
}
