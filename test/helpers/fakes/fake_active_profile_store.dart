import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class FakeActiveProfileStore implements ActiveProfileStorePort {
  FakeActiveProfileStore({MemberId? initialMemberId})
    : _activeMemberId = initialMemberId;

  MemberId? _activeMemberId;
  InfrastructureFailure? nextReadFailure;
  InfrastructureFailure? nextWriteFailure;
  InfrastructureFailure? nextClearFailure;

  @override
  Future<Result<MemberId?, InfrastructureFailure>> readActiveMemberId() async {
    final failure = nextReadFailure;
    if (failure != null) {
      return Failure(failure);
    }
    return Success(_activeMemberId);
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> writeActiveMemberId(
    MemberId memberId,
  ) async {
    final failure = nextWriteFailure;
    if (failure != null) {
      return Failure(failure);
    }
    _activeMemberId = memberId;
    return const Success(Unit.value);
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> clearActiveMemberId() async {
    final failure = nextClearFailure;
    if (failure != null) {
      return Failure(failure);
    }
    _activeMemberId = null;
    return const Success(Unit.value);
  }
}
