import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mise_and_batch/app/app.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/app/bootstrap.dart';
import 'package:mise_and_batch/app/di_overrides.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/developer_diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/shared/infrastructure/uuid_id_generator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Smoke E2E: bootstrap silencioso conecta con el hogar semilla', (
    tester,
  ) async {
    final configResult = AppConfig.fromEnvironment();
    expect(configResult, isA<Success<AppConfig, String>>());
    final config = (configResult as Success<AppConfig, String>).value;

    const logger = DeveloperDiagnosticLogger();
    final bootstrap = SupabaseSessionBootstrap(config: config, logger: logger);
    final sessionResult = await bootstrap.ensureAuthenticatedSession();
    expect(sessionResult, isA<Success<Unit, Object>>());

    final client = Supabase.instance.client;
    final household =
        await client
            .from('households')
            .select('id, name')
            .eq('id', config.bootstrapHouseholdId)
            .single();
    expect(household['name'], 'Casa Local');

    final members = await client
        .from('members')
        .select('id, display_name')
        .eq('household_id', config.bootstrapHouseholdId);
    expect((members as List).length, greaterThanOrEqualTo(2));

    final syncController = SupabaseSyncStatusController();
    addTearDown(syncController.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildProductionOverrides(
          syncStatusPort: syncController,
          logger: logger,
          idGenerator: const UuidIdGenerator(),
        ),
        child: const MiseAndBatchApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mise and Batch — Slice 0 listo'), findsOneWidget);
  });
}
