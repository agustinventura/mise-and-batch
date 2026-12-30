import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class GetActiveProfileUseCase {
  const GetActiveProfileUseCase({
    required HouseholdRepositoryPort householdRepository,
    required ActiveProfileStorePort activeProfileStore,
  }) : _householdRepository = householdRepository,
       _activeProfileStore = activeProfileStore;

  final HouseholdRepositoryPort _householdRepository;
  final ActiveProfileStorePort _activeProfileStore;

  Future<Result<Member?, InfrastructureFailure>> execute(
    HouseholdId householdId,
  ) async {
    final storedResult = await _activeProfileStore.readActiveMemberId();
    switch (storedResult) {
      case Failure<MemberId?, InfrastructureFailure>(error: final failure):
        return Failure(failure);
      case Success<MemberId?, InfrastructureFailure>(value: final memberId):
        if (memberId == null) {
          return const Success(null);
        }
        final householdResult = await _householdRepository.getHousehold(
          householdId,
        );
        return switch (householdResult) {
          Failure<Household, InfrastructureFailure>(error: final failure) =>
            Failure(failure),
          Success<Household, InfrastructureFailure>(value: final household) =>
            Success(household.findMember(memberId)),
        };
    }
  }
}
