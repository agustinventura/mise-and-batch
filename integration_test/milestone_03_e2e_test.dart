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
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/recipes/infrastructure/supabase_recipe_repository.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/developer_diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/shared/infrastructure/uuid_id_generator.dart';
import 'package:mise_and_batch/src/shopping_list/application/generate_shopping_list_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/shopping_list_weekly_menu_cycle_adapter.dart';
import 'package:mise_and_batch/src/shopping_list/application/start_new_weekly_menu_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/infrastructure/supabase_shopping_list_repository.dart';
import 'package:mise_and_batch/src/weekly_menu/infrastructure/supabase_weekly_menu_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const RecipeId _riceRecipeId = RecipeId('00000000-0000-4000-8000-000000030101');
const RecipeId _cheeseRecipeId = RecipeId(
  '00000000-0000-4000-8000-000000030102',
);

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

Future<void> _cleanupE2eData(
  SupabaseClient client,
  HouseholdId householdId,
) async {
  try {
    await client
        .from('shopping_list_items')
        .delete()
        .eq('household_id', householdId.value);
    await client
        .from('dish_assignments')
        .delete()
        .eq('household_id', householdId.value);
    await client
        .from('recipes')
        .delete()
        .eq('household_id', householdId.value)
        .inFilter('id', [_riceRecipeId.value, _cheeseRecipeId.value]);
  } on Object {
    // Limpieza best-effort en teardown.
  }
}

Recipe _buildRecipe({
  required RecipeId id,
  required HouseholdId householdId,
  required String title,
  required Set<MealSlotType> mealSlots,
  required List<RecipeIngredientInput> ingredients,
}) {
  final result = Recipe.create(
    id: id,
    householdId: householdId,
    title: title,
    mealSlots: mealSlots,
    ingredients: ingredients,
    ingredientIdBuilder:
        (_) => throw StateError('Se esperaba id explícito en seed E2E.'),
    createdAt: DateTime.utc(2026, 12, 31, 12),
  );
  return (result as Success<Recipe, RecipeFailure>).value;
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
    'Hito 0.3 E2E: consolidación, libres, ajuste CU-10, tachado simultáneo CU-08.2 y nuevo menú CU-09',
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
      await _cleanupE2eData(client, householdId);

      final primarySync = SupabaseSyncStatusController();
      final recipeRepo = SupabaseRecipeRepository(
        client: client,
        syncStatusController: primarySync,
        logger: logger,
      );
      final listRepo = SupabaseShoppingListRepository(
        client: client,
        syncStatusController: primarySync,
        logger: logger,
      );

      final riceRecipe = _buildRecipe(
        id: _riceRecipeId,
        householdId: householdId,
        title: 'Arroz E2E M03',
        mealSlots: const {MealSlotType.lunch},
        ingredients: const [
          RecipeIngredientInput(
            id: RecipeIngredientId('00000000-0000-4000-8000-000000030111'),
            name: 'Arroz',
            unit: CanonicalUnit.kilograms,
            rawQuantity: '1,2',
          ),
          RecipeIngredientInput(
            id: RecipeIngredientId('00000000-0000-4000-8000-000000030112'),
            name: 'Sal',
            unit: CanonicalUnit.toTaste,
          ),
        ],
      );
      final cheeseRecipe = _buildRecipe(
        id: _cheeseRecipeId,
        householdId: householdId,
        title: 'Queso E2E M03',
        mealSlots: const {MealSlotType.lunch},
        ingredients: const [
          RecipeIngredientInput(
            id: RecipeIngredientId('00000000-0000-4000-8000-000000030113'),
            name: 'Queso',
            unit: CanonicalUnit.grams,
            rawQuantity: '200',
          ),
          RecipeIngredientInput(
            id: RecipeIngredientId('00000000-0000-4000-8000-000000030114'),
            name: 'queso',
            unit: CanonicalUnit.units,
            rawQuantity: '2',
          ),
        ],
      );
      expect(
        await recipeRepo.saveRecipe(riceRecipe),
        isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
      );
      expect(
        await recipeRepo.saveRecipe(cheeseRecipe),
        isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
      );

      final secondClient = SupabaseClient(
        config.supabaseUrl,
        config.supabaseAnonKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      await secondClient.auth.signInWithPassword(
        email: config.bootstrapTechEmail,
        password: config.bootstrapTechPassword,
      );
      final secondSync = SupabaseSyncStatusController();
      final secondListRepo = SupabaseShoppingListRepository(
        client: secondClient,
        syncStatusController: secondSync,
        logger: logger,
      );

      addTearDown(() async {
        await _cleanupE2eData(client, householdId);
        await secondSync.dispose();
        await secondClient.dispose();
        await primarySync.dispose();
      });

      await tester.pumpWidget(
        _buildApp(
          client: client,
          householdId: householdId,
          preferences: preferences,
          syncController: primarySync,
          logger: logger,
        ),
      );
      await _pumpUntilFound(
        tester,
        find.text('¿Quién está usando este teléfono?'),
      );
      await tester.tap(find.text('Agustín'));
      await _pumpUntilFound(tester, find.text('Menú semanal'));

      // Asignar ambas recetas a Lunes — Almuerzo
      for (final recipeId in [_riceRecipeId, _cheeseRecipeId]) {
        await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
        await _pumpUntilFound(tester, find.text('Añadir plato'));
        await tester.tap(
          find.byKey(ValueKey('picker_recipe_${recipeId.value}')),
        );
        await tester.pumpAndSettle();
        final confirmAdd = find.text('Añadir al hueco');
        await tester.ensureVisible(confirmAdd);
        await tester.tap(confirmAdd);
        await _pumpUntilGone(tester, find.text('Añadir plato'));
      }

      // CU-06: Generar lista
      await tester.tap(
        find.byKey(const ValueKey('generate_shopping_list_button')),
      );
      await _pumpUntilFound(tester, find.text('Lista de la compra'));
      await _pumpUntilFound(tester, find.text('1,2 kilos'));
      expect(find.text('al gusto'), findsOneWidget);
      expect(find.text('200 gramos'), findsOneWidget);
      expect(find.text('2 unidades'), findsOneWidget);

      // CU-07: Alta de ítem libre
      await tester.enterText(
        find.byKey(const ValueKey('free_item_input')),
        'Papel higiénico',
      );
      await tester.tap(find.byKey(const ValueKey('add_free_item_button')));
      await _pumpUntilFound(tester, find.text('Papel higiénico'));

      // CU-10.1: Ajustar Arroz de 1,2 kilos a 800 gramos (0,8 kg)
      await tester.tap(find.byTooltip('Ajustar cantidad de Arroz'));
      await _pumpUntilFound(tester, find.text('Ajustar cantidad'));
      await tester.enterText(
        find.byKey(const ValueKey('adjust_quantity_field')),
        '0,8',
      );
      await tester.tap(
        find.byKey(const ValueKey('save_quantity_adjustment_button')),
      );
      await _pumpUntilFound(tester, find.text('800 gramos'));

      // CU-10.4: Regenerar lista sobrescribe el ajuste pendiente de Arroz
      await tester.tap(find.text('Menú'));
      await _pumpUntilFound(tester, find.text('Regenerar lista'));
      await tester.tap(
        find.byKey(const ValueKey('generate_shopping_list_button')),
      );
      await _pumpUntilFound(tester, find.text('1,2 kilos'));
      expect(find.text('Papel higiénico'), findsOneWidget);

      // CU-08.2: tachado simultáneo real entre UI principal y 2.º SupabaseClient
      final snapshotResult = await listRepo.getShoppingList(householdId);
      final snapshot =
          (snapshotResult as Success<ShoppingList, InfrastructureFailure>)
              .value;
      final paperItem = snapshot.freeItems.firstWhere(
        (i) => i.displayName == 'Papel higiénico',
      );

      final secondToggleFuture = secondListRepo.setItemPurchased(
        householdId: householdId,
        itemId: paperItem.id,
        isPurchased: true,
      );
      await tester.tap(find.text('Arroz'));
      final secondToggleResult = await secondToggleFuture;
      expect(
        secondToggleResult,
        isA<Success<Unit, AppFailure<ShoppingListFailure>>>(),
      );
      await _pumpUntilFound(tester, find.text('Comprados (2)'));

      // C3.1: retirar Arroz E2E M03 (cuyo Arroz ya está comprado y Sal pendiente)
      // y regenerar lista: desaparecen Arroz (comprado obsoleto) y Sal (pendiente obsoleto),
      // mientras el libre Papel higiénico (comprado) y Queso (vigente) permanecen.
      await tester.tap(find.text('Menú'));
      await _pumpUntilFound(tester, find.text('Arroz E2E M03'));
      final removeRice = find.byTooltip('Retirar Arroz E2E M03');
      await tester.ensureVisible(removeRice);
      await tester.tap(removeRice);
      await _pumpUntilGone(tester, find.text('Arroz E2E M03'));

      await tester.tap(
        find.byKey(const ValueKey('generate_shopping_list_button')),
      );
      await _pumpUntilFound(tester, find.text('Lista de la compra'));
      await _pumpUntilFound(tester, find.text('Comprados (1)'));
      expect(find.text('Pendientes (2)'), findsOneWidget);
      expect(find.text('Papel higiénico'), findsOneWidget);
      expect(find.text('Arroz'), findsNothing);
      expect(find.text('Sal'), findsNothing);
      expect(find.text('200 gramos'), findsOneWidget);
      expect(find.text('2 unidades'), findsOneWidget);

      // CU-09.1: cancelar Nuevo menú no altera lista ni tablero
      await tester.tap(find.text('Menú'));
      await _pumpUntilFound(tester, find.text('Nuevo menú'));
      await tester.tap(find.byKey(const ValueKey('start_new_menu_button')));
      await _pumpUntilFound(
        tester,
        find.byKey(const ValueKey('confirm_new_menu_dialog')),
      );
      await tester.tap(find.byKey(const ValueKey('cancel_new_menu_button')));
      await tester.pumpAndSettle();
      expect(find.text('Queso E2E M03'), findsOneWidget);

      // CU-09.2: confirmar Nuevo menú vacía tablero y limpia solo comprados
      await tester.tap(find.byKey(const ValueKey('start_new_menu_button')));
      await _pumpUntilFound(
        tester,
        find.byKey(const ValueKey('confirm_new_menu_dialog')),
      );
      await tester.tap(find.byKey(const ValueKey('confirm_new_menu_button')));
      await _pumpUntilGone(tester, find.text('Queso E2E M03'));

      await tester.tap(find.text('Lista'));
      await _pumpUntilFound(tester, find.text('Pendientes (2)'));
      expect(find.text('Comprados (1)'), findsNothing);
      expect(find.text('Papel higiénico'), findsNothing);
      expect(find.text('Arroz'), findsNothing);
      expect(find.text('Sal'), findsNothing);
      expect(find.text('200 gramos'), findsOneWidget);
      expect(find.text('2 unidades'), findsOneWidget);
    },
  );
}
