import 'dart:async';

import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class FakeHouseholdRepository implements HouseholdRepositoryPort {
  FakeHouseholdRepository({List<Household> initialHouseholds = const []}) {
    for (final household in initialHouseholds) {
      _households[household.id.value] = household;
    }
  }

  final Map<String, Household> _households = {};
  final StreamController<Household> _updates =
      StreamController<Household>.broadcast();

  InfrastructureFailure? nextReadFailure;

  void upsertHousehold(Household household) {
    _households[household.id.value] = household;
    if (!_updates.isClosed) {
      _updates.add(household);
    }
  }

  @override
  Future<Result<Household, InfrastructureFailure>> getHousehold(
    HouseholdId householdId,
  ) async {
    final failure = nextReadFailure;
    if (failure != null) {
      return Failure(failure);
    }
    final household = _households[householdId.value];
    if (household == null) {
      return const Failure(SyncOperationFailed(code: 'household_not_found'));
    }
    return Success(household);
  }

  @override
  Stream<Household> watchHousehold(HouseholdId householdId) async* {
    final current = _households[householdId.value];
    if (current != null) {
      yield current;
    }
    yield* _updates.stream.where((h) => h.id == householdId);
  }

  Future<void> dispose() => _updates.close();
}
