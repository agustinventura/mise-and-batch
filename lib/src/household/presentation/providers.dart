import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/household/application/get_active_profile_use_case.dart';
import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/application/select_active_profile_use_case.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_failure.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final activeHouseholdIdProvider = Provider<HouseholdId>(
  (ref) =>
      throw UnimplementedError('Override activeHouseholdIdProvider in root'),
);

final householdRepositoryPortProvider = Provider<HouseholdRepositoryPort>(
  (ref) =>
      throw UnimplementedError(
        'Override householdRepositoryPortProvider in root',
      ),
);

final activeProfileStorePortProvider = Provider<ActiveProfileStorePort>(
  (ref) =>
      throw UnimplementedError(
        'Override activeProfileStorePortProvider in root',
      ),
);

final getActiveProfileUseCaseProvider = Provider<GetActiveProfileUseCase>((
  ref,
) {
  return GetActiveProfileUseCase(
    householdRepository: ref.watch(householdRepositoryPortProvider),
    activeProfileStore: ref.watch(activeProfileStorePortProvider),
  );
});

final selectActiveProfileUseCaseProvider = Provider<SelectActiveProfileUseCase>(
  (ref) {
    return SelectActiveProfileUseCase(
      householdRepository: ref.watch(householdRepositoryPortProvider),
      activeProfileStore: ref.watch(activeProfileStorePortProvider),
    );
  },
);

final householdStreamProvider = StreamProvider<Household>((ref) {
  final householdId = ref.watch(activeHouseholdIdProvider);
  final repository = ref.watch(householdRepositoryPortProvider);
  return repository.watchHousehold(householdId);
});

final class ActiveProfileController extends AsyncNotifier<Member?> {
  @override
  Future<Member?> build() async {
    final householdId = ref.watch(activeHouseholdIdProvider);
    final useCase = ref.watch(getActiveProfileUseCaseProvider);
    final result = await useCase.execute(householdId);
    return switch (result) {
      Success<Member?, InfrastructureFailure>(value: final member) => member,
      Failure<Member?, InfrastructureFailure>(error: final failure) =>
        throw failure,
    };
  }

  Future<Result<Member, AppFailure<HouseholdFailure>>> selectProfile(
    MemberId memberId,
  ) async {
    final householdId = ref.read(activeHouseholdIdProvider);
    final useCase = ref.read(selectActiveProfileUseCaseProvider);
    final result = await useCase.execute(
      householdId: householdId,
      memberId: memberId,
    );
    if (result case Success<Member, AppFailure<HouseholdFailure>>(
      value: final member,
    )) {
      state = AsyncData(member);
    }
    return result;
  }
}

final activeProfileProvider =
    AsyncNotifierProvider<ActiveProfileController, Member?>(
      ActiveProfileController.new,
    );
