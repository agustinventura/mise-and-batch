import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

void runHouseholdRepositoryContractTests({
  required String description,
  required Future<
    ({
      HouseholdRepositoryPort repository,
      HouseholdId householdId,
      List<MemberId> expectedMemberIds,
      Future<void> Function() dispose,
    })
  >
  Function()
  setUpHarness,
  void Function(HouseholdRepositoryPort repository, Household updated)?
  emitHouseholdUpdate,
}) {
  group('Contrato HouseholdRepositoryPort ($description)', () {
    test('getHousehold devuelve el hogar con todos sus miembros 1:N', () async {
      final harness = await setUpHarness();
      addTearDown(harness.dispose);

      final result = await harness.repository.getHousehold(harness.householdId);
      expect(result, isA<Success<Household, InfrastructureFailure>>());
      final household =
          (result as Success<Household, InfrastructureFailure>).value;
      expect(household.id, harness.householdId);
      expect(
        household.members.map((m) => m.id).toList(),
        harness.expectedMemberIds,
      );
    });

    test('watchHousehold emite instantánea inicial válida', () async {
      final harness = await setUpHarness();
      addTearDown(harness.dispose);

      final firstSnapshot =
          await harness.repository.watchHousehold(harness.householdId).first;
      expect(firstSnapshot.id, harness.householdId);
      expect(firstSnapshot.members, isNotEmpty);
    });

    if (emitHouseholdUpdate != null) {
      test('watchHousehold emite actualizaciones de miembros 1:N', () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final current =
            (await harness.repository.getHousehold(harness.householdId)
                    as Success<Household, InfrastructureFailure>)
                .value;
        final streamFuture =
            harness.repository
                .watchHousehold(harness.householdId)
                .take(2)
                .toList();

        // Permite que el stream suscriba y emita la instantánea inicial.
        await Future<void>.delayed(Duration.zero);
        final updated = Household(
          id: current.id,
          name: '${current.name} Actualizado',
          members: current.members,
        );
        emitHouseholdUpdate(harness.repository, updated);

        final snapshots = await streamFuture;
        expect(snapshots.length, 2);
        expect(snapshots.last.name, updated.name);
      });
    }
  });
}
