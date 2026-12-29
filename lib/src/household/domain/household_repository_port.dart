import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

abstract interface class HouseholdRepositoryPort {
  Stream<Household> watchHousehold(HouseholdId householdId);
  Future<Result<Household, InfrastructureFailure>> getHousehold(
    HouseholdId householdId,
  );
}
