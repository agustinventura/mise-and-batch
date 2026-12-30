import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_failure.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class SelectActiveProfileUseCase {
  const SelectActiveProfileUseCase({
    required HouseholdRepositoryPort householdRepository,
    required ActiveProfileStorePort activeProfileStore,
  }) : _householdRepository = householdRepository,
       _activeProfileStore = activeProfileStore;

  final HouseholdRepositoryPort _householdRepository;
  final ActiveProfileStorePort _activeProfileStore;

  Future<Result<Member, AppFailure<HouseholdFailure>>> execute({
    required HouseholdId householdId,
    required MemberId memberId,
  }) async {
    final householdResult = await _householdRepository.getHousehold(
      householdId,
    );
    final Household household;
    switch (householdResult) {
      case Failure<Household, InfrastructureFailure>(error: final failure):
        return Failure(InfraFailure(failure));
      case Success<Household, InfrastructureFailure>(value: final value):
        household = value;
    }

    final member = household.findMember(memberId);
    if (member == null) {
      return Failure(BusinessFailure(MemberNotInHousehold(memberId)));
    }

    final writeResult = await _activeProfileStore.writeActiveMemberId(memberId);
    return switch (writeResult) {
      Failure<Unit, InfrastructureFailure>(error: final failure) => Failure(
        InfraFailure(failure),
      ),
      Success<Unit, InfrastructureFailure>() => Success(member),
    };
  }
}
