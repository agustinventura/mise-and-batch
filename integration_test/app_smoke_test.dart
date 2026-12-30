import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mise_and_batch/app/app.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/app/bootstrap.dart';
import 'package:mise_and_batch/app/di_overrides.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/infrastructure/shared_preferences_active_profile_store.dart';
import 'package:mise_and_batch/src/household/infrastructure/supabase_household_repository.dart';
import 'package:mise_and_batch/src/recipes/infrastructure/supabase_recipe_repository.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/developer_diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/shared/infrastructure/uuid_id_generator.dart';
import 'package:mise_and_batch/src/weekly_menu/infrastructure/supabase_weekly_menu_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
  expect(finder, findsWidgets);
}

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
    final householdId = HouseholdId(config.bootstrapHouseholdId);
    final household =
        await client
            .from('households')
            .select('id, name')
            .eq('id', householdId.value)
            .single();
    expect(household['name'], 'Casa Local');

    final members = await client
        .from('members')
        .select('id, display_name')
        .eq('household_id', householdId.value);
    expect((members as List).length, greaterThanOrEqualTo(2));

    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(
      SharedPreferencesActiveProfileStore.activeMemberIdKey,
    );

    final syncController = SupabaseSyncStatusController();
    addTearDown(syncController.dispose);
    final weeklyMenuRepository = SupabaseWeeklyMenuRepository(
      client: client,
      syncStatusController: syncController,
      logger: logger,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildProductionOverrides(
          householdId: householdId,
          syncStatusPort: syncController,
          logger: logger,
          idGenerator: const UuidIdGenerator(),
          householdRepository: SupabaseHouseholdRepository(
            client: client,
            syncStatusController: syncController,
            logger: logger,
          ),
          activeProfileStore: SharedPreferencesActiveProfileStore(
            preferences: preferences,
            logger: logger,
          ),
          recipeRepository: SupabaseRecipeRepository(
            client: client,
            syncStatusController: syncController,
            logger: logger,
          ),
          recipeUsageQuery: weeklyMenuRepository,
          weeklyMenuRepository: weeklyMenuRepository,
        ),
        child: const MiseAndBatchApp(),
      ),
    );

    await _pumpUntilFound(
      tester,
      find.text('¿Quién está usando este teléfono?'),
    );
    expect(find.text('Agustín'), findsOneWidget);
    expect(find.text('María'), findsOneWidget);
  });
}
