@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/infrastructure/supabase_household_repository.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/contracts/household_repository_contract.dart';
import '../../helpers/fakes/fake_diagnostic_logger.dart';

void main() {
  const localHouseholdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const otherHouseholdId = HouseholdId('99999999-9999-4999-8999-999999999999');
  const memberAgustinId = MemberId('22222222-2222-4222-8222-222222222221');
  const memberMariaId = MemberId('22222222-2222-4222-8222-222222222222');
  const otherEmail = 'rls-other@miseandbatch.local';
  const otherPassword = 'local-rls-other-pass-2026';

  late AppConfig config;

  setUpAll(() {
    final configResult = AppConfig.fromEnvironment();
    expect(
      configResult,
      isA<Success<AppConfig, String>>(),
      reason:
          'Ejecuta con --dart-define-from-file=config/supabase-credentials.local.json '
          'y --dart-define-from-file=config/bootstrap.local.json',
    );
    config = (configResult as Success<AppConfig, String>).value;
  });

  Future<
    ({
      SupabaseClient client,
      SupabaseSyncStatusController syncController,
      FakeDiagnosticLogger logger,
      SupabaseHouseholdRepository repository,
      Future<void> Function() dispose,
    })
  >
  createAuthenticatedHarness({
    required String email,
    required String password,
    SyncConnectionState initialSyncState = SyncConnectionState.offline,
  }) async {
    final client = SupabaseClient(
      config.supabaseUrl,
      config.supabaseAnonKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.signInWithPassword(email: email, password: password);
    final syncController = SupabaseSyncStatusController(
      initialState: initialSyncState,
    );
    final logger = FakeDiagnosticLogger();
    final repository = SupabaseHouseholdRepository(
      client: client,
      syncStatusController: syncController,
      logger: logger,
    );

    return (
      client: client,
      syncController: syncController,
      logger: logger,
      repository: repository,
      dispose: () async {
        await syncController.dispose();
        await client.dispose();
      },
    );
  }

  runHouseholdRepositoryContractTests(
    description: 'SupabaseHouseholdRepository',
    setUpHarness: () async {
      final h = await createAuthenticatedHarness(
        email: config.bootstrapTechEmail,
        password: config.bootstrapTechPassword,
      );
      return (
        repository: h.repository,
        householdId: localHouseholdId,
        expectedMemberIds: const [memberAgustinId, memberMariaId],
        dispose: h.dispose,
      );
    },
  );

  group('SupabaseHouseholdRepository integración RLS y Realtime (Nivel 3)', () {
    test(
      'watchHousehold transiciona SyncConnectionState a connected',
      () async {
        final h = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
          initialSyncState: SyncConnectionState.reconnecting,
        );
        addTearDown(h.dispose);

        final connectedFuture = h.syncController
            .watchConnectionState()
            .firstWhere((state) => state == SyncConnectionState.connected)
            .timeout(const Duration(seconds: 6));

        final sub = h.repository
            .watchHousehold(localHouseholdId)
            .listen((_) {});
        addTearDown(sub.cancel);

        final state = await connectedFuture;
        expect(state, SyncConnectionState.connected);
        expect(h.syncController.currentState, SyncConnectionState.connected);
      },
    );

    test(
      'aislamiento RLS impide leer el hogar ajeno en ambos sentidos',
      () async {
        final primary = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        addTearDown(primary.dispose);

        final secondary = await createAuthenticatedHarness(
          email: otherEmail,
          password: otherPassword,
        );
        addTearDown(secondary.dispose);

        final primaryReadsOther = await primary.repository.getHousehold(
          otherHouseholdId,
        );
        expect(
          primaryReadsOther,
          isA<Failure<Household, InfrastructureFailure>>(),
        );
        expect(
          (primaryReadsOther as Failure<Household, InfrastructureFailure>)
              .error,
          isA<SyncOperationFailed>().having(
            (f) => f.code,
            'code',
            'household_not_found',
          ),
        );

        final secondaryReadsLocal = await secondary.repository.getHousehold(
          localHouseholdId,
        );
        expect(
          secondaryReadsLocal,
          isA<Failure<Household, InfrastructureFailure>>(),
        );
        expect(
          (secondaryReadsLocal as Failure<Household, InfrastructureFailure>)
              .error,
          isA<SyncOperationFailed>().having(
            (f) => f.code,
            'code',
            'household_not_found',
          ),
        );
      },
    );
  });
}
