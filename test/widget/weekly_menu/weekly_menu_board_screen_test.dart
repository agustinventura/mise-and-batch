import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/providers.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/weekly_menu_board_screen.dart';

import '../../helpers/fakes/fake_household_repository.dart';
import '../../helpers/fakes/fake_recipe_repository.dart';
import '../../helpers/fakes/fake_sync_status_port.dart';
import '../../helpers/fakes/fake_weekly_menu_cycle_port.dart';
import '../../helpers/fakes/fake_weekly_menu_repository.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

const HouseholdId _householdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);
const MemberId _anaId = MemberId('22222222-2222-4222-8222-222222222201');
const MemberId _luisId = MemberId('22222222-2222-4222-8222-222222222202');

Household _buildHousehold({List<Member>? members}) {
  return Household(
    id: _householdId,
    name: 'Casa',
    members:
        members ??
        [
          Member(id: _anaId, householdId: _householdId, displayName: 'Ana'),
          Member(id: _luisId, householdId: _householdId, displayName: 'Luis'),
        ],
  );
}

Recipe _buildRecipe({
  required String id,
  required String title,
  required Set<MealSlotType> mealSlots,
}) {
  final result = Recipe.create(
    id: RecipeId(id),
    householdId: _householdId,
    title: title,
    mealSlots: mealSlots,
    ingredients: const [
      RecipeIngredientInput(
        name: 'Ingrediente base',
        unit: CanonicalUnit.grams,
        rawQuantity: '200',
      ),
    ],
    ingredientIdBuilder: (index) => RecipeIngredientId('$id-ing-$index'),
    createdAt: DateTime.utc(2026, 12, 1),
  );
  return switch (result) {
    Success(value: final recipe) => recipe,
    Failure(error: final failure) =>
      throw StateError('Receta inválida: $failure'),
  };
}

DishAssignment _buildAssignment({
  required String id,
  required MealSlot slot,
  required RecipeId recipeId,
  Multiplier multiplier = Multiplier.single,
  required Set<MemberId> memberIds,
  DateTime? createdAt,
}) {
  final result = DishAssignment.create(
    id: AssignmentId(id),
    householdId: _householdId,
    slot: slot,
    recipeId: recipeId,
    multiplier: multiplier,
    assignedMemberIds: memberIds,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 1, 10),
  );
  return switch (result) {
    Success(value: final assignment) => assignment,
    Failure(error: final failure) =>
      throw StateError('Asignación inválida: $failure'),
  };
}

Future<void> _pumpBoard(
  WidgetTester tester, {
  required FakeHouseholdRepository householdRepo,
  required FakeRecipeRepository recipeRepo,
  required FakeWeeklyMenuRepository menuRepo,
  required FakeSyncStatusPort syncStatus,
  FakeWeeklyMenuCyclePort? cyclePort,
  VoidCallback? onGoToRecipes,
  VoidCallback? onShoppingListGenerated,
}) async {
  final effectiveCyclePort = cyclePort ?? FakeWeeklyMenuCyclePort();
  if (cyclePort == null) {
    addTearDown(effectiveCyclePort.dispose);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        weeklyMenuHouseholdIdProvider.overrideWithValue(_householdId),
        weeklyMenuHouseholdRepositoryPortProvider.overrideWithValue(
          householdRepo,
        ),
        weeklyMenuRecipeRepositoryPortProvider.overrideWithValue(recipeRepo),
        weeklyMenuRepositoryPortProvider.overrideWithValue(menuRepo),
        weeklyMenuCyclePortProvider.overrideWithValue(effectiveCyclePort),
        syncStatusPortProvider.overrideWithValue(syncStatus),
        idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
      ],
      child: MaterialApp(
        home: WeeklyMenuBoardScreen(
          onGoToRecipes: onGoToRecipes,
          onShoppingListGenerated: onShoppingListGenerated,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renderiza tablero 7x4 y navega con chips de día L M X J V S D', (
    tester,
  ) async {
    final householdRepo = FakeHouseholdRepository(
      initialHouseholds: [_buildHousehold()],
    );
    final recipeRepo = FakeRecipeRepository();
    final menuRepo = FakeWeeklyMenuRepository();
    final syncStatus = FakeSyncStatusPort();
    addTearDown(() async {
      await householdRepo.dispose();
      await recipeRepo.dispose();
      await menuRepo.dispose();
      await syncStatus.dispose();
    });

    await _pumpBoard(
      tester,
      householdRepo: householdRepo,
      recipeRepo: recipeRepo,
      menuRepo: menuRepo,
      syncStatus: syncStatus,
    );

    for (final day in DayOfWeek.values) {
      expect(find.byKey(ValueKey('day_chip_${day.isoNumber}')), findsOneWidget);
      for (final slotType in MealSlotType.values) {
        expect(
          find.byKey(ValueKey('add_dish_${day.isoNumber}_${slotType.dbCode}')),
          findsOneWidget,
        );
      }
    }
    expect(find.text('Lunes'), findsOneWidget);
    expect(find.text('Domingo'), findsOneWidget);
    expect(find.text('Sin platos asignados'), findsNWidgets(28));

    final scrollBefore = tester.getTopLeft(find.text('Domingo')).dy;
    await tester.tap(find.byKey(const ValueKey('day_chip_7')));
    await tester.pumpAndSettle();
    final scrollAfter = tester.getTopLeft(find.text('Domingo')).dy;
    expect(scrollAfter, lessThan(scrollBefore));
  });

  testWidgets('CU-04.1: asigna receta compartida 1x pre-filtrada por franja', (
    tester,
  ) async {
    final desayuno = _buildRecipe(
      id: 'rec-b',
      title: 'Tostadas',
      mealSlots: const {MealSlotType.breakfast},
    );
    final almuerzo = _buildRecipe(
      id: 'rec-l',
      title: 'Lentejas',
      mealSlots: const {MealSlotType.lunch},
    );
    final householdRepo = FakeHouseholdRepository(
      initialHouseholds: [_buildHousehold()],
    );
    final recipeRepo = FakeRecipeRepository(
      initialRecipes: [desayuno, almuerzo],
    );
    final menuRepo = FakeWeeklyMenuRepository();
    final syncStatus = FakeSyncStatusPort();
    addTearDown(() async {
      await householdRepo.dispose();
      await recipeRepo.dispose();
      await menuRepo.dispose();
      await syncStatus.dispose();
    });

    await _pumpBoard(
      tester,
      householdRepo: householdRepo,
      recipeRepo: recipeRepo,
      menuRepo: menuRepo,
      syncStatus: syncStatus,
    );

    await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
    await tester.pumpAndSettle();

    // Pre-filtrado por Almuerzo
    expect(find.text('Lentejas'), findsOneWidget);
    expect(find.text('Tostadas'), findsNothing);
    expect(find.byKey(const ValueKey('picker_filter_all')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('picker_filter_almuerzo')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('picker_recipe_rec-l')));
    await tester.pumpAndSettle();
    final addButton = find.text('Añadir al hueco');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(find.text('Añadir plato'), findsNothing);
    expect(find.text('Lentejas'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(find.text('Todos'), findsOneWidget);
  });

  testWidgets(
    'C1.1: muestra estado vacío filtrado y botón Ver todas para asignar otra franja',
    (tester) async {
      final desayuno = _buildRecipe(
        id: 'rec-b',
        title: 'Porridge',
        mealSlots: const {MealSlotType.breakfast},
      );
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository(initialRecipes: [desayuno]);
      final menuRepo = FakeWeeklyMenuRepository();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
      });

      await _pumpBoard(
        tester,
        householdRepo: householdRepo,
        recipeRepo: recipeRepo,
        menuRepo: menuRepo,
        syncStatus: syncStatus,
      );

      final meriendaBtn = find.byKey(const ValueKey('add_dish_1_merienda'));
      await tester.ensureVisible(meriendaBtn);
      await tester.tap(meriendaBtn);
      await tester.pumpAndSettle();

      expect(find.text('No hay recetas para Merienda'), findsOneWidget);
      expect(find.text('Porridge'), findsNothing);

      await tester.tap(find.text('Ver todas'));
      await tester.pumpAndSettle();
      expect(find.text('Porridge'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('picker_recipe_rec-b')));
      await tester.pumpAndSettle();
      final addButton = find.text('Añadir al hueco');
      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(find.text('Porridge'), findsOneWidget);
      expect(find.text('Todos'), findsOneWidget);
    },
  );

  testWidgets(
    'CU-04.2: muestra platos apilados con multiplicadores y etiquetas por miembro',
    (tester) async {
      const sofiaId = MemberId('22222222-2222-4222-8222-222222222203');
      final household = _buildHousehold(
        members: [
          Member(id: _anaId, householdId: _householdId, displayName: 'Ana'),
          Member(id: _luisId, householdId: _householdId, displayName: 'Luis'),
          Member(id: sofiaId, householdId: _householdId, displayName: 'Sofía'),
        ],
      );
      final recetaA = _buildRecipe(
        id: 'rec-a',
        title: 'Pollo al horno',
        mealSlots: const {MealSlotType.lunch},
      );
      final recetaB = _buildRecipe(
        id: 'rec-b',
        title: 'Ensalada César',
        mealSlots: const {MealSlotType.lunch},
      );
      const slot = MealSlot(DayOfWeek.monday, MealSlotType.lunch);
      final assignmentA = _buildAssignment(
        id: 'asg-1',
        slot: slot,
        recipeId: recetaA.id,
        multiplier: Multiplier.half,
        memberIds: {_anaId, sofiaId},
        createdAt: DateTime.utc(2026, 12, 1, 10),
      );
      final assignmentB = _buildAssignment(
        id: 'asg-2',
        slot: slot,
        recipeId: recetaB.id,
        multiplier: Multiplier.single,
        memberIds: {_luisId},
        createdAt: DateTime.utc(2026, 12, 1, 11),
      );

      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [household],
      );
      final recipeRepo = FakeRecipeRepository(
        initialRecipes: [recetaA, recetaB],
      );
      final menuRepo = FakeWeeklyMenuRepository(
        initialAssignments: [assignmentA, assignmentB],
      );
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
      });

      await _pumpBoard(
        tester,
        householdRepo: householdRepo,
        recipeRepo: recipeRepo,
        menuRepo: menuRepo,
        syncStatus: syncStatus,
      );

      expect(find.text('Pollo al horno'), findsOneWidget);
      expect(find.text('0,5x'), findsOneWidget);
      expect(find.text('Ana, Sofía'), findsOneWidget);
      expect(find.text('Ensalada César'), findsOneWidget);
      expect(find.text('1x'), findsOneWidget);
      expect(find.text('Luis'), findsOneWidget);
    },
  );

  testWidgets('CU-04.3: permite asignar con multiplicador 2x', (tester) async {
    final receta = _buildRecipe(
      id: 'rec-l',
      title: 'Arroz con pollo',
      mealSlots: const {MealSlotType.lunch},
    );
    final householdRepo = FakeHouseholdRepository(
      initialHouseholds: [_buildHousehold()],
    );
    final recipeRepo = FakeRecipeRepository(initialRecipes: [receta]);
    final menuRepo = FakeWeeklyMenuRepository();
    final syncStatus = FakeSyncStatusPort();
    addTearDown(() async {
      await householdRepo.dispose();
      await recipeRepo.dispose();
      await menuRepo.dispose();
      await syncStatus.dispose();
    });

    await _pumpBoard(
      tester,
      householdRepo: householdRepo,
      recipeRepo: recipeRepo,
      menuRepo: menuRepo,
      syncStatus: syncStatus,
    );

    await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('picker_recipe_rec-l')));
    await tester.pumpAndSettle();

    final doubleOption = find.text('2x');
    await tester.ensureVisible(doubleOption);
    await tester.tap(doubleOption);
    await tester.pumpAndSettle();

    final addButton = find.text('Añadir al hueco');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(find.text('Arroz con pollo'), findsOneWidget);
    expect(find.text('2x'), findsOneWidget);

    final snapshot = await menuRepo.getActiveMenu(_householdId);
    final menu = switch (snapshot) {
      Success<ActiveWeeklyMenu, InfrastructureFailure>(value: final value) =>
        value,
      Failure<ActiveWeeklyMenu, InfrastructureFailure>(error: final error) =>
        throw StateError('No se pudo leer el menú: $error'),
    };
    expect(menu.assignments.single.multiplier, Multiplier.doubleBatch);
  });

  testWidgets('CU-05.1: retira selectivamente un plato en hueco apilado', (
    tester,
  ) async {
    final recetaA = _buildRecipe(
      id: 'rec-a',
      title: 'Sopa',
      mealSlots: const {MealSlotType.dinner},
    );
    final recetaB = _buildRecipe(
      id: 'rec-b',
      title: 'Tortilla',
      mealSlots: const {MealSlotType.dinner},
    );
    const slot = MealSlot(DayOfWeek.monday, MealSlotType.dinner);
    final assignmentA = _buildAssignment(
      id: 'asg-1',
      slot: slot,
      recipeId: recetaA.id,
      memberIds: {_anaId},
      createdAt: DateTime.utc(2026, 12, 1, 18),
    );
    final assignmentB = _buildAssignment(
      id: 'asg-2',
      slot: slot,
      recipeId: recetaB.id,
      memberIds: {_luisId},
      createdAt: DateTime.utc(2026, 12, 1, 19),
    );

    final householdRepo = FakeHouseholdRepository(
      initialHouseholds: [_buildHousehold()],
    );
    final recipeRepo = FakeRecipeRepository(initialRecipes: [recetaA, recetaB]);
    final menuRepo = FakeWeeklyMenuRepository(
      initialAssignments: [assignmentA, assignmentB],
    );
    final syncStatus = FakeSyncStatusPort();
    addTearDown(() async {
      await householdRepo.dispose();
      await recipeRepo.dispose();
      await menuRepo.dispose();
      await syncStatus.dispose();
    });

    await _pumpBoard(
      tester,
      householdRepo: householdRepo,
      recipeRepo: recipeRepo,
      menuRepo: menuRepo,
      syncStatus: syncStatus,
    );

    final removeButton = find.byKey(const ValueKey('remove_dish_asg-1'));
    await tester.ensureVisible(removeButton);
    await tester.tap(removeButton);
    await tester.pumpAndSettle();

    expect(find.text('Sopa'), findsNothing);
    expect(find.text('Tortilla'), findsOneWidget);
    expect(find.text('Luis'), findsOneWidget);
  });

  testWidgets(
    'muestra aviso inline de EmptyAssignedMembers al desmarcar todos los miembros',
    (tester) async {
      final receta = _buildRecipe(
        id: 'rec-l',
        title: 'Lentejas',
        mealSlots: const {MealSlotType.lunch},
      );
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository(initialRecipes: [receta]);
      final menuRepo = FakeWeeklyMenuRepository();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
      });

      await _pumpBoard(
        tester,
        householdRepo: householdRepo,
        recipeRepo: recipeRepo,
        menuRepo: menuRepo,
        syncStatus: syncStatus,
      );

      await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('picker_recipe_rec-l')));
      await tester.pumpAndSettle();

      final anaChip = find.byKey(ValueKey('picker_member_${_anaId.value}'));
      final luisChip = find.byKey(ValueKey('picker_member_${_luisId.value}'));
      await tester.ensureVisible(anaChip);
      await tester.tap(anaChip);
      await tester.pumpAndSettle();
      await tester.ensureVisible(luisChip);
      await tester.tap(luisChip);
      await tester.pumpAndSettle();

      expect(
        find.text('Selecciona al menos un miembro del hogar.'),
        findsOneWidget,
      );

      final buttonFinder = find.widgetWithText(FilledButton, 'Añadir al hueco');
      final buttonWidget = tester.widget<FilledButton>(buttonFinder);
      expect(buttonWidget.onPressed, isNull);
    },
  );

  testWidgets(
    'muestra error con Reintentar y conserva selección al fallar la red al añadir',
    (tester) async {
      final receta = _buildRecipe(
        id: 'rec-l',
        title: 'Garbanzos',
        mealSlots: const {MealSlotType.lunch},
      );
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository(initialRecipes: [receta]);
      final menuRepo = FakeWeeklyMenuRepository();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
      });

      await _pumpBoard(
        tester,
        householdRepo: householdRepo,
        recipeRepo: recipeRepo,
        menuRepo: menuRepo,
        syncStatus: syncStatus,
      );

      await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('picker_recipe_rec-l')));
      await tester.pumpAndSettle();

      final doubleOption = find.text('2x');
      await tester.ensureVisible(doubleOption);
      await tester.tap(doubleOption);
      await tester.pumpAndSettle();

      final luisChip = find.byKey(ValueKey('picker_member_${_luisId.value}'));
      await tester.ensureVisible(luisChip);
      await tester.tap(luisChip);
      await tester.pumpAndSettle();

      menuRepo.nextWriteFailure = const NetworkUnavailable();

      final addButton = find.text('Añadir al hueco');
      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(
        find.text('Sin conexión. Comprueba tu cobertura e inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);

      // La selección sigue preservada
      final recipeTile = tester.widget<ListTile>(
        find.byKey(const ValueKey('picker_recipe_rec-l')),
      );
      expect(recipeTile.selected, isTrue);
      final multiplierControl = tester.widget<SegmentedButton<Multiplier>>(
        find.byType(SegmentedButton<Multiplier>),
      );
      expect(multiplierControl.selected, {Multiplier.doubleBatch});
      final anaChipWidget = tester.widget<FilterChip>(
        find.byKey(ValueKey('picker_member_${_anaId.value}')),
      );
      final luisChipWidget = tester.widget<FilterChip>(
        find.byKey(ValueKey('picker_member_${_luisId.value}')),
      );
      expect(anaChipWidget.selected, isTrue);
      expect(luisChipWidget.selected, isFalse);

      // Reintento exitoso
      menuRepo.nextWriteFailure = null;
      final retryButton = find.text('Reintentar');
      await tester.ensureVisible(retryButton);
      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(find.text('Añadir plato'), findsNothing);
      expect(find.text('Garbanzos'), findsOneWidget);
      expect(find.text('2x'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
    },
  );

  testWidgets(
    'muestra SnackBar con Reintentar al fallar la red al retirar y completa al reintentar',
    (tester) async {
      final receta = _buildRecipe(
        id: 'rec-l',
        title: 'Pasta',
        mealSlots: const {MealSlotType.lunch},
      );
      const slot = MealSlot(DayOfWeek.monday, MealSlotType.lunch);
      final assignment = _buildAssignment(
        id: 'asg-1',
        slot: slot,
        recipeId: receta.id,
        memberIds: {_anaId},
      );

      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository(initialRecipes: [receta]);
      final menuRepo = FakeWeeklyMenuRepository(
        initialAssignments: [assignment],
      );
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
      });

      await _pumpBoard(
        tester,
        householdRepo: householdRepo,
        recipeRepo: recipeRepo,
        menuRepo: menuRepo,
        syncStatus: syncStatus,
      );

      menuRepo.nextWriteFailure = const NetworkUnavailable();

      await tester.tap(find.byKey(const ValueKey('remove_dish_asg-1')));
      await tester.pumpAndSettle();

      expect(find.text('Pasta'), findsOneWidget);
      expect(
        find.text('Sin conexión. Comprueba tu cobertura e inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);

      menuRepo.nextWriteFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Pasta'), findsNothing);
    },
  );

  testWidgets(
    'muestra estado vacío de catálogo en el selector con botón Ir a Recetas',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository();
      final menuRepo = FakeWeeklyMenuRepository();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
      });

      var wentToRecipes = false;
      await _pumpBoard(
        tester,
        householdRepo: householdRepo,
        recipeRepo: recipeRepo,
        menuRepo: menuRepo,
        syncStatus: syncStatus,
        onGoToRecipes: () => wentToRecipes = true,
      );

      await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
      await tester.pumpAndSettle();

      expect(find.text('Aún no hay recetas en el catálogo'), findsOneWidget);
      await tester.tap(find.text('Ir a Recetas'));
      await tester.pumpAndSettle();
      expect(wentToRecipes, isTrue);
    },
  );

  testWidgets(
    'CU-06 / CU-09: alterna Generar/Regenerar lista, cancela y confirma Nuevo menú y reintenta ante fallo de red',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository();
      final menuRepo = FakeWeeklyMenuRepository();
      final syncStatus = FakeSyncStatusPort();
      final cyclePort = FakeWeeklyMenuCyclePort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
        await cyclePort.dispose();
      });

      var generatedCallbacks = 0;
      await _pumpBoard(
        tester,
        householdRepo: householdRepo,
        recipeRepo: recipeRepo,
        menuRepo: menuRepo,
        syncStatus: syncStatus,
        cyclePort: cyclePort,
        onShoppingListGenerated: () => generatedCallbacks++,
      );

      expect(find.text('Generar lista'), findsOneWidget);

      // Fallo de red al generar -> SnackBar con Reintentar
      cyclePort.nextFailure = const NetworkUnavailable();
      await tester.tap(
        find.byKey(const ValueKey('generate_shopping_list_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Sin conexión. Comprueba tu cobertura e inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(generatedCallbacks, 0);

      // Reintentar con éxito -> cambia etiqueta a Regenerar lista y dispara callback
      cyclePort.nextFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(generatedCallbacks, 1);
      expect(find.text('Regenerar lista'), findsOneWidget);

      // CU-09.1: abrir diálogo Nuevo menú y cancelar
      await tester.tap(find.byKey(const ValueKey('start_new_menu_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('confirm_new_menu_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('cancel_new_menu_button')));
      await tester.pumpAndSettle();
      expect(cyclePort.startNewMenuCalls, isEmpty);

      // CU-09.2: abrir diálogo Nuevo menú y confirmar
      await tester.tap(find.byKey(const ValueKey('start_new_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_new_menu_button')));
      await tester.pumpAndSettle();
      expect(cyclePort.startNewMenuCalls, [_householdId]);
    },
  );
}
