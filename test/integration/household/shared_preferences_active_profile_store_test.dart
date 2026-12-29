@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/infrastructure/shared_preferences_active_profile_store.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/contracts/active_profile_store_contract.dart';
import '../../helpers/fakes/fake_diagnostic_logger.dart';

void main() {
  runActiveProfileStoreContractTests(
    description: 'SharedPreferencesActiveProfileStore',
    setUpHarness: () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final logger = FakeDiagnosticLogger();
      final store = SharedPreferencesActiveProfileStore(
        preferences: preferences,
        logger: logger,
      );
      return (store: store, dispose: () async {});
    },
  );

  group('SharedPreferencesActiveProfileStore casos específicos', () {
    test(
      'devuelve null si el valor persistido está vacío o con espacios',
      () async {
        SharedPreferences.setMockInitialValues({
          SharedPreferencesActiveProfileStore.activeMemberIdKey: '   ',
        });
        final preferences = await SharedPreferences.getInstance();
        final logger = FakeDiagnosticLogger();
        final store = SharedPreferencesActiveProfileStore(
          preferences: preferences,
          logger: logger,
        );

        final result = await store.readActiveMemberId();
        expect(result, isA<Success<MemberId?, InfrastructureFailure>>());
        expect(
          (result as Success<MemberId?, InfrastructureFailure>).value,
          isNull,
        );
      },
    );

    test(
      'persiste bajo la clave esperada mise_and_batch.active_member_id',
      () async {
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();
        final logger = FakeDiagnosticLogger();
        final store = SharedPreferencesActiveProfileStore(
          preferences: preferences,
          logger: logger,
        );
        const memberId = MemberId('22222222-2222-4222-8222-222222222221');

        await store.writeActiveMemberId(memberId);
        expect(
          preferences.getString('mise_and_batch.active_member_id'),
          memberId.value,
        );
      },
    );
  });
}
