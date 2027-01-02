import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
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
import 'package:mise_and_batch/src/shopping_list/application/generate_shopping_list_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/shopping_list_weekly_menu_cycle_adapter.dart';
import 'package:mise_and_batch/src/shopping_list/application/start_new_weekly_menu_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/infrastructure/supabase_shopping_list_repository.dart';
import 'package:mise_and_batch/src/weekly_menu/infrastructure/supabase_weekly_menu_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _e2eRecipePrefix = 'Tortilla E2E Hito 0.1';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  expect(finder, findsWidgets);
}

Future<void> _pumpUntilGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  expect(finder, findsNothing);
}

Future<void> _dismissKeyboard(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _ensureFoundInList(WidgetTester tester, Finder finder) async {
  await _dismissKeyboard(tester);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable:
          find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _ensureFoundInList(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enterVisibleText(
  WidgetTester tester,
  Finder finder,
  String text,
) async {
  await _ensureFoundInList(tester, finder);
  await tester.enterText(finder, text);
  await _dismissKeyboard(tester);
}

Future<void> _tapOverlay(WidgetTester tester, Finder finder) async {
  await _pumpUntilFound(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _cleanupE2eRecipes(
  SupabaseClient client,
  HouseholdId householdId,
) async {
  try {
    await client
        .from('dish_assignments')
        .delete()
        .eq('household_id', householdId.value);
    await client
        .from('recipes')
        .delete()
        .eq('household_id', householdId.value)
        .ilike('title', '$_e2eRecipePrefix%');
  } on Object {
    // Limpieza best-effort en teardown.
  }
}

Widget _buildApp({
  required SupabaseClient client,
  required HouseholdId householdId,
  required SharedPreferences preferences,
  required SupabaseSyncStatusController syncController,
  required DeveloperDiagnosticLogger logger,
}) {
  const idGenerator = UuidIdGenerator();
  final recipeRepository = SupabaseRecipeRepository(
    client: client,
    syncStatusController: syncController,
    logger: logger,
  );
  final weeklyMenuRepository = SupabaseWeeklyMenuRepository(
    client: client,
    syncStatusController: syncController,
    logger: logger,
  );
  final shoppingListRepository = SupabaseShoppingListRepository(
    client: client,
    syncStatusController: syncController,
    logger: logger,
  );
  return ProviderScope(
    overrides: buildProductionOverrides(
      householdId: householdId,
      syncStatusPort: syncController,
      logger: logger,
      idGenerator: idGenerator,
      householdRepository: SupabaseHouseholdRepository(
        client: client,
        syncStatusController: syncController,
        logger: logger,
      ),
      activeProfileStore: SharedPreferencesActiveProfileStore(
        preferences: preferences,
        logger: logger,
      ),
      recipeRepository: recipeRepository,
      recipeUsageQuery: weeklyMenuRepository,
      weeklyMenuRepository: weeklyMenuRepository,
      shoppingListRepository: shoppingListRepository,
      weeklyMenuCyclePort: ShoppingListWeeklyMenuCycleAdapter(
        shoppingListRepository: shoppingListRepository,
        generateShoppingListUseCase: GenerateShoppingListUseCase(
          weeklyMenuRepository: weeklyMenuRepository,
          recipeRepository: recipeRepository,
          shoppingListRepository: shoppingListRepository,
          idGenerator: idGenerator,
        ),
        startNewWeeklyMenuUseCase: StartNewWeeklyMenuUseCase(
          shoppingListRepository: shoppingListRepository,
        ),
      ),
    ),
    child: const MiseAndBatchApp(),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Hito 0.1 E2E: CU-01.1, persistencia, CU-01.2 y CRUD completo de recetas',
    (tester) async {
      final configResult = AppConfig.fromEnvironment();
      expect(configResult, isA<Success<AppConfig, String>>());
      final config = (configResult as Success<AppConfig, String>).value;

      const logger = DeveloperDiagnosticLogger();
      final bootstrap = SupabaseSessionBootstrap(
        config: config,
        logger: logger,
      );
      final sessionResult = await bootstrap.ensureAuthenticatedSession();
      expect(sessionResult, isA<Success<Unit, Object>>());

      final client = Supabase.instance.client;
      final householdId = HouseholdId(config.bootstrapHouseholdId);
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(
        SharedPreferencesActiveProfileStore.activeMemberIdKey,
      );
      await _cleanupE2eRecipes(client, householdId);

      addTearDown(() => _cleanupE2eRecipes(client, householdId));

      final firstSyncController = SupabaseSyncStatusController();
      addTearDown(firstSyncController.dispose);

      // 1. CU-01.1: selección inicial de perfil
      await tester.pumpWidget(
        _buildApp(
          client: client,
          householdId: householdId,
          preferences: preferences,
          syncController: firstSyncController,
          logger: logger,
        ),
      );
      await _pumpUntilFound(
        tester,
        find.text('¿Quién está usando este teléfono?'),
      );
      await _tapVisible(tester, find.text('Agustín'));
      await _pumpUntilFound(tester, find.text('Menú semanal'));
      expect(find.text('Agustín'), findsOneWidget);

      // 2. CU-01.1: persistencia tras reinicio simulado
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final secondSyncController = SupabaseSyncStatusController();
      addTearDown(secondSyncController.dispose);
      final freshPreferences = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        _buildApp(
          client: client,
          householdId: householdId,
          preferences: freshPreferences,
          syncController: secondSyncController,
          logger: logger,
        ),
      );
      await _pumpUntilFound(tester, find.text('Menú semanal'));
      expect(find.text('¿Quién está usando este teléfono?'), findsNothing);
      expect(find.text('Agustín'), findsOneWidget);

      // 3. CU-01.2: cambio rápido de perfil
      await _tapVisible(tester, find.text('Agustín'));
      await _pumpUntilFound(tester, find.text('Cambiar perfil activo'));
      await _tapVisible(tester, find.text('María'));
      await _pumpUntilFound(tester, find.text('María'));
      expect(find.text('Cambiar perfil activo'), findsNothing);

      // 4. CU-02.1 + CU-02.4: alta de receta con numérico y al_gusto
      await tester.tap(find.text('Recetas'));
      await _pumpUntilFound(tester, find.text('Nueva receta'));
      await _tapVisible(tester, find.text('Nueva receta'));
      await _pumpUntilFound(
        tester,
        find.byKey(const ValueKey('recipe_title_field')),
      );

      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('recipe_title_field')),
        _e2eRecipePrefix,
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_almuerzo')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_cena')),
      );

      // Fila 1: Patata — 500 gramos
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('ingredient_row_1_name')),
        'Patata',
      );
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
        '500',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ingredient_row_1_unit_units')),
      );
      await _tapOverlay(tester, find.text('Gramos').last);

      // Fila 2: Huevo — 4 unidades
      await _tapVisible(tester, find.text('+ Añadir ingrediente'));
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('ingredient_row_2_name')),
        'Huevo',
      );
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('ingredient_row_2_quantity')),
        '4',
      );

      // Fila 3: Sal — al gusto
      await _tapVisible(tester, find.text('+ Añadir ingrediente'));
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('ingredient_row_3_name')),
        'Sal',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ingredient_row_3_unit_units')),
      );
      await _tapOverlay(tester, find.text('Al gusto').last);
      expect(find.text('Sin cantidad'), findsOneWidget);

      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('recipe_instructions_field')),
        'Freír patatas y cuajar',
      );

      await _tapVisible(tester, find.text('Guardar receta'));
      await _pumpUntilFound(tester, find.text(_e2eRecipePrefix));
      expect(find.text('Almuerzo · Cena · 3 ingredientes'), findsOneWidget);

      // Filtrado por franja en catálogo (CU-03.4)
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('recipe_filter_almuerzo')),
      );
      expect(find.text(_e2eRecipePrefix), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('recipe_filter_desayuno')),
      );
      await _pumpUntilFound(tester, find.text('No hay recetas para Desayuno'));
      await _tapVisible(tester, find.text('Ver todas'));
      await _pumpUntilFound(tester, find.text(_e2eRecipePrefix));

      // 5. CU-03.1: consultar detalle y editar título y franjas
      await _tapVisible(tester, find.text(_e2eRecipePrefix));
      await _pumpUntilFound(tester, find.text('Patata — 500 g'));
      expect(
        find.byKey(const ValueKey('detail_meal_slot_almuerzo')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('detail_meal_slot_cena')),
        findsOneWidget,
      );
      expect(find.text('Huevo — 4 unidades'), findsOneWidget);
      expect(find.text('Sal — al gusto'), findsOneWidget);
      expect(find.text('Freír patatas y cuajar'), findsOneWidget);

      const editedTitle = '$_e2eRecipePrefix Editada';
      await _tapVisible(tester, find.text('Editar'));
      await _pumpUntilFound(
        tester,
        find.byKey(const ValueKey('recipe_title_field')),
      );
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('recipe_title_field')),
        editedTitle,
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_cena')),
      );
      await _tapVisible(tester, find.text('Guardar receta'));
      await _pumpUntilFound(tester, find.text('Editar'));
      await _pumpUntilFound(tester, find.text(editedTitle));
      expect(
        find.byKey(const ValueKey('detail_meal_slot_almuerzo')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('detail_meal_slot_cena')), findsNothing);

      // 6. CU-03.2: eliminar con cancelación y posterior confirmación
      await _tapVisible(tester, find.text('Eliminar'));
      await _tapOverlay(tester, find.text('Cancelar'));
      expect(find.text(editedTitle), findsWidgets);

      await _tapVisible(tester, find.text('Eliminar'));
      await _tapOverlay(tester, find.widgetWithText(FilledButton, 'Eliminar'));
      await _pumpUntilFound(tester, find.text('Nueva receta'));
      await _pumpUntilGone(tester, find.text(editedTitle));
    },
  );
}
