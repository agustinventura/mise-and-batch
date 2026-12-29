import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';

import '../../helpers/contracts/active_profile_store_contract.dart';
import '../../helpers/contracts/household_repository_contract.dart';
import '../../helpers/fakes/fake_active_profile_store.dart';
import '../../helpers/fakes/fake_household_repository.dart';

void main() {
  const householdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const memberA = MemberId('22222222-2222-4222-8222-222222222221');
  const memberB = MemberId('22222222-2222-4222-8222-222222222222');

  runHouseholdRepositoryContractTests(
    description: 'FakeHouseholdRepository',
    setUpHarness: () async {
      final repo = FakeHouseholdRepository(
        initialHouseholds: [
          Household(
            id: householdId,
            name: 'Casa Local',
            members: [
              Member(
                id: memberA,
                householdId: householdId,
                displayName: 'Agustín',
              ),
              Member(
                id: memberB,
                householdId: householdId,
                displayName: 'María',
              ),
            ],
          ),
        ],
      );
      return (
        repository: repo,
        householdId: householdId,
        expectedMemberIds: const [memberA, memberB],
        dispose: repo.dispose,
      );
    },
    emitHouseholdUpdate: (repo, updated) {
      (repo as FakeHouseholdRepository).upsertHousehold(updated);
    },
  );

  runActiveProfileStoreContractTests(
    description: 'FakeActiveProfileStore',
    setUpHarness: () async {
      return (store: FakeActiveProfileStore(), dispose: () async {});
    },
  );
}
