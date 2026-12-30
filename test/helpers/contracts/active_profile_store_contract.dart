import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

void runActiveProfileStoreContractTests({
  required String description,
  required Future<
    ({ActiveProfileStorePort store, Future<void> Function() dispose})
  >
  Function()
  setUpHarness,
}) {
  group('Contrato ActiveProfileStorePort ($description)', () {
    test('lee null cuando no hay perfil seleccionado', () async {
      final harness = await setUpHarness();
      addTearDown(harness.dispose);

      final result = await harness.store.readActiveMemberId();
      expect(result, isA<Success<MemberId?, InfrastructureFailure>>());
      expect(
        (result as Success<MemberId?, InfrastructureFailure>).value,
        isNull,
      );
    });

    test('escribe, sobrescribe y limpia el MemberId activo', () async {
      final harness = await setUpHarness();
      addTearDown(harness.dispose);

      const memberA = MemberId('22222222-2222-4222-8222-222222222221');
      const memberB = MemberId('22222222-2222-4222-8222-222222222222');

      expect(
        await harness.store.writeActiveMemberId(memberA),
        isA<Success<Unit, InfrastructureFailure>>(),
      );
      expect(
        ((await harness.store.readActiveMemberId())
                as Success<MemberId?, InfrastructureFailure>)
            .value,
        memberA,
      );

      expect(
        await harness.store.writeActiveMemberId(memberB),
        isA<Success<Unit, InfrastructureFailure>>(),
      );
      expect(
        ((await harness.store.readActiveMemberId())
                as Success<MemberId?, InfrastructureFailure>)
            .value,
        memberB,
      );

      expect(
        await harness.store.clearActiveMemberId(),
        isA<Success<Unit, InfrastructureFailure>>(),
      );
      expect(
        ((await harness.store.readActiveMemberId())
                as Success<MemberId?, InfrastructureFailure>)
            .value,
        isNull,
      );
    });
  });
}
