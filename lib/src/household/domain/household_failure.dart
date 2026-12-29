import 'package:mise_and_batch/src/household/domain/household_ids.dart';

sealed class HouseholdFailure {
  const HouseholdFailure();
}

final class MemberNotInHousehold extends HouseholdFailure {
  const MemberNotInHousehold(this.memberId);

  final MemberId memberId;
}

final class HouseholdNotFound extends HouseholdFailure {
  const HouseholdNotFound(this.householdId);

  final HouseholdId householdId;
}
