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
import 'package:mise_and_batch/src/shopping_list/infrastructure/supabase_shopping_list_repository.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';
import 'package:mise_and_batch/src/weekly_menu/infrastructure/supabase_weekly_menu_repository.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/dish_assignment_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _toastTitle = 'Tostada E2E M02';
const String _chickenTitle = 'Pollo E2E M02';
const RecipeId _toastRecipeId = RecipeId(
  '00000000-0000-4000-8000-000000020101',
);
const RecipeId _chickenRecipeId = RecipeId(
  '00000000-0000-4000-8000-000000020102',
);
const AssignmentId _remoteStackAssignmentId = AssignmentId(
  '00000000-0000-4000-8000-000000020201',
);
const MemberId _mariaId = MemberId('22222222-2222-4222-8222-222222222222');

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
        .from('dish_assignments')
        .delete()
        .eq('household_id', householdId.value);
    await client
        .from('recipes')
        .delete()
        .eq('household_id', householdId.value)
        .inFilter('id', [_toastRecipeId.value, _chickenRecipeId.value]);
  } on Object {
    // Limpieza best-effort en teardown.
  }
}

Recipe _buildSeedRecipe({
  required RecipeId id,
  required HouseholdId householdId,
  required String title,
  required Set<MealSlotType> mealSlots,
  required String ingredientId,
  required String ingredientName,
  required CanonicalUnit unit,
  required String rawQuantity,
}) {
  final result = Recipe.create(
    id: id,
    householdId: householdId,
    title: title,
    mealSlots: mealSlots,
    ingredients: [
      RecipeIngredientInput(
        id: RecipeIngredientId(ingredientId),
        name: ingredientName,
        unit: unit,
        rawQuantity: rawQuantity,
      ),
    ],
    ingredientIdBuilder:
        (_) => throw StateError('Se esperaba id explícito en seed E2E.'),
    createdAt: DateTime.utc(2026, 12, 30, 12),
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
    'Hito 0.2 E2E: apilado concurrente Realtime (2.º cliente), 2x, bloqueo CU-03.3 y liberación CU-05.2',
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

      final toastRecipe = _buildSeedRecipe(
        id: _toastRecipeId,
        householdId: householdId,
        title: _toastTitle,
        mealSlots: const {MealSlotType.breakfast},
        ingredientId: '00000000-0000-4000-8000-000000020111',
        ingredientName: 'Pan',
        unit: CanonicalUnit.units,
        rawQuantity: '2',
      );
      final chickenRecipe = _buildSeedRecipe(
        id: _chickenRecipeId,
        householdId: householdId,
        title: _chickenTitle,
        mealSlots: const {MealSlotType.dinner},
        ingredientId: '00000000-0000-4000-8000-000000020112',
        ingredientName: 'Pollo',
        unit: CanonicalUnit.grams,
        rawQuantity: '500',
      );
      expect(
        await recipeRepo.saveRecipe(toastRecipe),
        isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
      );
      expect(
        await recipeRepo.saveRecipe(chickenRecipe),
        isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
      );

      // 2.º SupabaseClient independiente simulando el segundo móvil del hogar.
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
      final secondMenuRepo = SupabaseWeeklyMenuRepository(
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

      // 1. CU-01.1 -> aterriza en /menu (Menú semanal).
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
      await _pumpUntilFound(tester, find.byKey(const ValueKey('day_chip_2')));

      // 2. CU-04.2 + C1.1: saltar a Martes, abrir Desayuno pre-filtrado y asignar para Agustín.
      await tester.tap(find.byKey(const ValueKey('day_chip_2')));
      await tester.pumpAndSettle();

      final addTueBreakfast = find.byKey(const ValueKey('add_dish_2_desayuno'));
      await tester.ensureVisible(addTueBreakfast);
      await tester.tap(addTueBreakfast);
      await _pumpUntilFound(tester, find.text('Añadir plato'));

      final pickerToast = find.byKey(
        ValueKey('picker_recipe_${_toastRecipeId.value}'),
      );
      final pickerChicken = find.byKey(
        ValueKey('picker_recipe_${_chickenRecipeId.value}'),
      );
      expect(pickerToast, findsOneWidget);
      expect(pickerChicken, findsNothing);

      await tester.tap(pickerToast);
      await tester.pumpAndSettle();

      final mariaChip = find.byKey(ValueKey('picker_member_${_mariaId.value}'));
      await tester.ensureVisible(mariaChip);
      await tester.tap(mariaChip);
      await tester.pumpAndSettle();

      final confirmAdd = find.text('Añadir al hueco');
      await tester.ensureVisible(confirmAdd);
      await tester.tap(confirmAdd);
      await _pumpUntilFound(tester, find.text(_toastTitle));
      expect(find.text('1x'), findsOneWidget);
      expect(find.text('Agustín'), findsWidgets);

      // Apilado concurrente desde el 2.º SupabaseClient en Martes — Desayuno.
      final stackedResult = DishAssignment.create(
        id: _remoteStackAssignmentId,
        householdId: householdId,
        slot: const MealSlot(DayOfWeek.tuesday, MealSlotType.breakfast),
        recipeId: _chickenRecipeId,
        multiplier: Multiplier.half,
        assignedMemberIds: const {_mariaId},
        createdAt: DateTime.utc(2026, 12, 30, 12, 1),
      );
      expect(stackedResult, isA<Success<DishAssignment, WeeklyMenuFailure>>());
      final stackedAssignment =
          (stackedResult as Success<DishAssignment, WeeklyMenuFailure>).value;
      expect(
        await secondMenuRepo.addDishAssignment(stackedAssignment),
        isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
      );

      await _pumpUntilFound(tester, find.text(_chickenTitle));
      expect(find.text('0,5x'), findsOneWidget);
      expect(find.text('María'), findsOneWidget);
      expect(find.text('1x'), findsOneWidget);

      // 3. CU-04.3: Miércoles — Cena con multiplicador 2x compartido por Todos.
      await tester.tap(find.byKey(const ValueKey('day_chip_3')));
      await tester.pumpAndSettle();

      final addWedDinner = find.byKey(const ValueKey('add_dish_3_cena'));
      await tester.ensureVisible(addWedDinner);
      await tester.tap(addWedDinner);
      await _pumpUntilFound(tester, find.text('Añadir plato'));

      final pickerChickenDinner = find.byKey(
        ValueKey('picker_recipe_${_chickenRecipeId.value}'),
      );
      expect(pickerChickenDinner, findsOneWidget);
      await tester.tap(pickerChickenDinner);
      await tester.pumpAndSettle();

      final twoXSegment = find.descendant(
        of: find.byType(DishAssignmentBottomSheet),
        matching: find.text('2x'),
      );
      await tester.ensureVisible(twoXSegment);
      await tester.tap(twoXSegment);
      await tester.pumpAndSettle();

      final confirmAddDinner = find.text('Añadir al hueco');
      await tester.ensureVisible(confirmAddDinner);
      await tester.tap(confirmAddDinner);
      await _pumpUntilFound(tester, find.text('Todos'));
      expect(find.text('2x'), findsOneWidget);

      // 4. CU-03.3: abrir detalle de Tostada E2E M02 y confirmar bloqueo.
      await tester.tap(find.text('Recetas'));
      await _pumpUntilFound(tester, find.text(_toastTitle));
      await tester.tap(find.text(_toastTitle));
      await _pumpUntilFound(
        tester,
        find.byKey(const ValueKey('recipe_in_use_banner')),
      );

      final lockedEdit = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Editar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      final lockedDelete = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Eliminar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(lockedEdit.onPressed, isNull);
      expect(lockedDelete.onPressed, isNull);

      await tester.pageBack();
      await _pumpUntilFound(tester, find.text('Nueva receta'));

      // 5. CU-05.1 + CU-05.2: retirada selectiva en Martes y desbloqueo en Recetas.
      await tester.tap(find.text('Menú'));
      await _pumpUntilFound(tester, find.byKey(const ValueKey('day_chip_2')));
      await tester.tap(find.byKey(const ValueKey('day_chip_2')));
      await tester.pumpAndSettle();

      final removeToast = find.byTooltip('Retirar $_toastTitle');
      await tester.ensureVisible(removeToast);
      await tester.tap(removeToast);
      await _pumpUntilGone(tester, find.text(_toastTitle));
      expect(find.text(_chickenTitle), findsWidgets);

      await tester.tap(find.text('Recetas'));
      await _pumpUntilFound(tester, find.text(_toastTitle));
      await tester.tap(find.text(_toastTitle));
      await _pumpUntilFound(tester, find.text('Editar'));
      await _pumpUntilGone(
        tester,
        find.byKey(const ValueKey('recipe_in_use_banner')),
      );

      final unlockedEdit = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Editar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      final unlockedDelete = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Eliminar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(unlockedEdit.onPressed, isNotNull);
      expect(unlockedDelete.onPressed, isNotNull);
    },
  );
}
