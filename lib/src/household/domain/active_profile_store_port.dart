import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

abstract interface class ActiveProfileStorePort {
  Future<Result<MemberId?, InfrastructureFailure>> readActiveMemberId();
  Future<Result<Unit, InfrastructureFailure>> writeActiveMemberId(
    MemberId memberId,
  );
  Future<Result<Unit, InfrastructureFailure>> clearActiveMemberId();
}
