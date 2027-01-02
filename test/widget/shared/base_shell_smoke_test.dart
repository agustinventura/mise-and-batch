import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/app/app.dart';
import 'package:mise_and_batch/app/bootstrap.dart';
import 'package:mise_and_batch/app/di_overrides.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/generate_shopping_list_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/shopping_list_weekly_menu_cycle_adapter.dart';
import 'package:mise_and_batch/src/shopping_list/application/start_new_weekly_menu_use_case.dart';

import '../../helpers/fakes/fake_active_profile_store.dart';
import '../../helpers/fakes/fake_diagnostic_logger.dart';
import '../../helpers/fakes/fake_household_repository.dart';
import '../../helpers/fakes/fake_recipe_repository.dart';
import '../../helpers/fakes/fake_shopping_list_repository.dart';
import '../../helpers/fakes/fake_sync_status_port.dart';
import '../../helpers/fakes/fake_weekly_menu_repository.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

const HouseholdId _householdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);
const MemberId _agustinId = MemberId('22222222-2222-4222-8222-222222222221');
const MemberId _mariaId = MemberId('22222222-2222-4222-8222-222222222222');

Household _buildHousehold() => Household(
  id: _householdId,
  name: 'Casa Local',
  members: [
    Member(id: _agustinId, householdId: _householdId, displayName: 'Agustín'),
    Member(id: _mariaId, householdId: _householdId, displayName: 'María'),
  ],
);

List<Override> _buildTestOverrides({
  required FakeHouseholdRepository householdRepo,
  required FakeActiveProfileStore profileStore,
  required FakeRecipeRepository recipeRepo,
  required FakeWeeklyMenuRepository weeklyMenuRepo,
  required FakeShoppingListRepository shoppingListRepo,
  required FakeSyncStatusPort syncPort,
}) {
  final idGenerator = SequentialIdGenerator();
  return buildProductionOverrides(
    householdId: _householdId,
    syncStatusPort: syncPort,
    logger: FakeDiagnosticLogger(),
    idGenerator: idGenerator,
    householdRepository: householdRepo,
    activeProfileStore: profileStore,
    recipeRepository: recipeRepo,
    recipeUsageQuery: weeklyMenuRepo,
    weeklyMenuRepository: weeklyMenuRepo,
    shoppingListRepository: shoppingListRepo,
    weeklyMenuCyclePort: ShoppingListWeeklyMenuCycleAdapter(
      shoppingListRepository: shoppingListRepo,
      generateShoppingListUseCase: GenerateShoppingListUseCase(
        weeklyMenuRepository: weeklyMenuRepo,
        recipeRepository: recipeRepo,
        shoppingListRepository: shoppingListRepo,
        idGenerator: idGenerator,
      ),
      startNewWeeklyMenuUseCase: StartNewWeeklyMenuUseCase(
        shoppingListRepository: shoppingListRepo,
      ),
    ),
  );
}

void main() {
  testWidgets(
    'CU-01.1: redirige a ProfileSelectScreen, entra a Menú y refleja SyncStatusBanner',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final profileStore = FakeActiveProfileStore();
      final recipeRepo = FakeRecipeRepository();
      final weeklyMenuRepo = FakeWeeklyMenuRepository();
      final shoppingListRepo = FakeShoppingListRepository(
        onResetActiveMenu: weeklyMenuRepo.clearHouseholdMenu,
      );
      final syncPort = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await weeklyMenuRepo.dispose();
        await shoppingListRepo.dispose();
        await syncPort.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: _buildTestOverrides(
            householdRepo: householdRepo,
            profileStore: profileStore,
            recipeRepo: recipeRepo,
            weeklyMenuRepo: weeklyMenuRepo,
            shoppingListRepo: shoppingListRepo,
            syncPort: syncPort,
          ),
          child: const MiseAndBatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('¿Quién está usando este teléfono?'), findsOneWidget);
      expect(find.text('Agustín'), findsOneWidget);
      expect(find.text('María'), findsOneWidget);

      await tester.tap(find.text('Agustín'));
      await tester.pumpAndSettle();

      expect(find.text('Menú semanal'), findsOneWidget);
      expect(find.text('Agustín'), findsOneWidget);
      expect(find.text('Reconectando con el hogar...'), findsNothing);
      expect(
        find.text(
          'Sin conexión — puedes consultar los datos, pero los cambios requieren señal',
        ),
        findsNothing,
      );

      syncPort.emit(SyncConnectionState.reconnecting);
      await tester.pump();
      await tester.pump();
      expect(find.text('Reconectando con el hogar...'), findsOneWidget);

      syncPort.emit(SyncConnectionState.offline);
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'Sin conexión — puedes consultar los datos, pero los cambios requieren señal',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'CU-01.2: navega entre Menú, Lista y Recetas y cambia perfil desde el chip activo',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final profileStore = FakeActiveProfileStore(initialMemberId: _agustinId);
      final recipeRepo = FakeRecipeRepository();
      final weeklyMenuRepo = FakeWeeklyMenuRepository();
      final shoppingListRepo = FakeShoppingListRepository(
        onResetActiveMenu: weeklyMenuRepo.clearHouseholdMenu,
      );
      final syncPort = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await weeklyMenuRepo.dispose();
        await shoppingListRepo.dispose();
        await syncPort.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: _buildTestOverrides(
            householdRepo: householdRepo,
            profileStore: profileStore,
            recipeRepo: recipeRepo,
            weeklyMenuRepo: weeklyMenuRepo,
            shoppingListRepo: shoppingListRepo,
            syncPort: syncPort,
          ),
          child: const MiseAndBatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Menú semanal'), findsOneWidget);
      expect(find.text('Agustín'), findsOneWidget);

      await tester.tap(find.text('Lista'));
      await tester.pumpAndSettle();
      expect(find.text('Tu lista está vacía'), findsOneWidget);

      await tester.tap(find.text('Recetas'));
      await tester.pumpAndSettle();
      expect(find.text('Aún no hay recetas'), findsOneWidget);

      await tester.tap(find.text('Menú'));
      await tester.pumpAndSettle();
      expect(find.text('Menú semanal'), findsOneWidget);

      await tester.tap(find.text('Agustín'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar perfil activo'), findsOneWidget);

      await tester.tap(find.text('María'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar perfil activo'), findsNothing);
      expect(find.text('María'), findsOneWidget);
      expect(find.text('Menú semanal'), findsOneWidget);
    },
  );

  testWidgets(
    'flujo CRUD de recetas sobre GoRouter real (crear, editar y eliminar)',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final profileStore = FakeActiveProfileStore(initialMemberId: _agustinId);
      final recipeRepo = FakeRecipeRepository();
      final weeklyMenuRepo = FakeWeeklyMenuRepository();
      final shoppingListRepo = FakeShoppingListRepository(
        onResetActiveMenu: weeklyMenuRepo.clearHouseholdMenu,
      );
      final syncPort = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await weeklyMenuRepo.dispose();
        await shoppingListRepo.dispose();
        await syncPort.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: _buildTestOverrides(
            householdRepo: householdRepo,
            profileStore: profileStore,
            recipeRepo: recipeRepo,
            weeklyMenuRepo: weeklyMenuRepo,
            shoppingListRepo: shoppingListRepo,
            syncPort: syncPort,
          ),
          child: const MiseAndBatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Recetas'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nueva receta'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('recipe_title_field')),
        'Tortilla rápida',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recipe_meal_slot_almuerzo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recipe_meal_slot_cena')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_name')),
        'Patata',
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
        '500',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byType(DropdownButtonFormField<CanonicalUnit>).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gramos').last);
      await tester.pumpAndSettle();

      final addRowButton = find.text('+ Añadir ingrediente');
      await tester.ensureVisible(addRowButton);
      await tester.tap(addRowButton);
      await tester.pumpAndSettle();

      final secondName = find.byKey(const ValueKey('ingredient_row_2_name'));
      await tester.ensureVisible(secondName);
      await tester.enterText(secondName, 'Sal');
      await tester.pumpAndSettle();
      final secondDropdown = find
          .byType(DropdownButtonFormField<CanonicalUnit>)
          .at(1);
      await tester.ensureVisible(secondDropdown);
      await tester.tap(secondDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Al gusto').last);
      await tester.pumpAndSettle();
      expect(find.text('Sin cantidad'), findsOneWidget);

      final saveButton = find.text('Guardar receta');
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Tortilla rápida'), findsOneWidget);
      expect(find.text('Almuerzo · Cena · 2 ingredientes'), findsOneWidget);

      await tester.tap(find.text('Tortilla rápida'));
      await tester.pumpAndSettle();
      expect(find.text('Patata — 500 g'), findsOneWidget);
      expect(find.text('Sal — al gusto'), findsOneWidget);

      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('recipe_title_field')),
        'Tortilla editada',
      );
      await tester.pumpAndSettle();
      final saveEditButton = find.text('Guardar receta');
      await tester.scrollUntilVisible(
        saveEditButton,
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
      await tester.tap(saveEditButton);
      await tester.pumpAndSettle();

      expect(find.text('Tortilla editada'), findsWidgets);

      final deleteButton = find.text('Eliminar');
      await tester.ensureVisible(deleteButton);
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Aún no hay recetas'), findsOneWidget);
      expect(find.text('Tortilla editada'), findsNothing);
    },
  );

  testWidgets(
    'CU-03.3 + CU-05.2: asignar en Menú bloquea Editar/Eliminar en Recetas y retirar desbloquea',
    (tester) async {
      final seededRecipe =
          (Recipe.create(
                    id: const RecipeId('rec-lentejas'),
                    householdId: _householdId,
                    title: 'Lentejas caseras',
                    mealSlots: const {MealSlotType.lunch},
                    ingredients: const [
                      RecipeIngredientInput(
                        name: 'Lentejas',
                        unit: CanonicalUnit.grams,
                        rawQuantity: '400',
                      ),
                    ],
                    ingredientIdBuilder:
                        (i) => RecipeIngredientId('rec-lentejas-ing-$i'),
                    createdAt: DateTime.utc(2026, 12, 30),
                  )
                  as Success<Recipe, RecipeFailure>)
              .value;

      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final profileStore = FakeActiveProfileStore(initialMemberId: _agustinId);
      final recipeRepo = FakeRecipeRepository(initialRecipes: [seededRecipe]);
      final weeklyMenuRepo = FakeWeeklyMenuRepository();
      final shoppingListRepo = FakeShoppingListRepository(
        onResetActiveMenu: weeklyMenuRepo.clearHouseholdMenu,
      );
      final syncPort = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await weeklyMenuRepo.dispose();
        await shoppingListRepo.dispose();
        await syncPort.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: _buildTestOverrides(
            householdRepo: householdRepo,
            profileStore: profileStore,
            recipeRepo: recipeRepo,
            weeklyMenuRepo: weeklyMenuRepo,
            shoppingListRepo: shoppingListRepo,
            syncPort: syncPort,
          ),
          child: const MiseAndBatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Asignar Lentejas caseras en Lunes — Almuerzo.
      final addButton = find.byKey(const ValueKey('add_dish_1_almuerzo'));
      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lentejas caseras'));
      await tester.pumpAndSettle();
      final confirmAdd = find.text('Añadir al hueco');
      await tester.ensureVisible(confirmAdd);
      await tester.tap(confirmAdd);
      await tester.pumpAndSettle();
      expect(find.text('Lentejas caseras'), findsOneWidget);

      // Ir a Recetas -> detalle: debe estar bloqueada.
      await tester.tap(find.text('Recetas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lentejas caseras'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('recipe_in_use_banner')),
        findsOneWidget,
      );
      final editButtonLocked = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Editar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      final deleteButtonLocked = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Eliminar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(editButtonLocked.onPressed, isNull);
      expect(deleteButtonLocked.onPressed, isNull);

      // Volver atrás, ir a Menú y retirar el plato.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Menú'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Retirar Lentejas caseras'));
      await tester.pumpAndSettle();
      expect(find.text('Lentejas caseras'), findsNothing);

      // Regresar a Recetas -> detalle: debe volver a estar habilitada.
      await tester.tap(find.text('Recetas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lentejas caseras'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('recipe_in_use_banner')), findsNothing);
      final editButtonUnlocked = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Editar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      final deleteButtonUnlocked = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Eliminar'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(editButtonUnlocked.onPressed, isNotNull);
      expect(deleteButtonUnlocked.onPressed, isNotNull);
    },
  );

  testWidgets(
    'flujo completo Hito 0.3 en Shell: Menú -> Generar lista -> Libre + ajuste + tachado -> Nuevo menú',
    (tester) async {
      final riceRecipe =
          (Recipe.create(
                    id: const RecipeId('rec-arroz'),
                    householdId: _householdId,
                    title: 'Arroz caldoso',
                    mealSlots: const {MealSlotType.lunch},
                    ingredients: const [
                      RecipeIngredientInput(
                        name: 'Arroz',
                        unit: CanonicalUnit.kilograms,
                        rawQuantity: '1,2',
                      ),
                    ],
                    ingredientIdBuilder:
                        (i) => RecipeIngredientId('rec-arroz-ing-$i'),
                    createdAt: DateTime.utc(2026, 12, 31),
                  )
                  as Success<Recipe, RecipeFailure>)
              .value;

      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final profileStore = FakeActiveProfileStore(initialMemberId: _agustinId);
      final recipeRepo = FakeRecipeRepository(initialRecipes: [riceRecipe]);
      final weeklyMenuRepo = FakeWeeklyMenuRepository();
      final shoppingListRepo = FakeShoppingListRepository(
        onResetActiveMenu: weeklyMenuRepo.clearHouseholdMenu,
      );
      final syncPort = FakeSyncStatusPort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await weeklyMenuRepo.dispose();
        await shoppingListRepo.dispose();
        await syncPort.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: _buildTestOverrides(
            householdRepo: householdRepo,
            profileStore: profileStore,
            recipeRepo: recipeRepo,
            weeklyMenuRepo: weeklyMenuRepo,
            shoppingListRepo: shoppingListRepo,
            syncPort: syncPort,
          ),
          child: const MiseAndBatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Asignar Arroz caldoso a Lunes — Almuerzo
      await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arroz caldoso'));
      await tester.pumpAndSettle();
      final confirmAdd = find.text('Añadir al hueco');
      await tester.ensureVisible(confirmAdd);
      await tester.tap(confirmAdd);
      await tester.pumpAndSettle();

      // Generar lista -> navega automáticamente a /shopping-list
      await tester.tap(
        find.byKey(const ValueKey('generate_shopping_list_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lista de la compra'), findsOneWidget);
      expect(find.text('1,2 kilos'), findsOneWidget);

      // Añadir ítem libre y tachar Arroz
      await tester.enterText(
        find.byKey(const ValueKey('free_item_input')),
        'Papel higiénico',
      );
      await tester.tap(find.byKey(const ValueKey('add_free_item_button')));
      await tester.pumpAndSettle();
      expect(find.text('Pendientes (2)'), findsOneWidget);

      await tester.tap(find.text('Arroz'));
      await tester.pumpAndSettle();
      expect(find.text('Pendientes (1)'), findsOneWidget);
      expect(find.text('Comprados (1)'), findsOneWidget);

      // Volver a Menú -> Nuevo menú -> Confirmar
      await tester.tap(find.text('Menú'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start_new_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_new_menu_button')));
      await tester.pumpAndSettle();
      expect(find.text('Arroz caldoso'), findsNothing);

      // En Lista solo queda el pendiente libre
      await tester.tap(find.text('Lista'));
      await tester.pumpAndSettle();
      expect(find.text('Pendientes (1)'), findsOneWidget);
      expect(find.text('Papel higiénico'), findsOneWidget);
      expect(find.text('Arroz'), findsNothing);
    },
  );

  testWidgets('BootstrapErrorScreen ofrece Reintentar sin campos de login', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(home: BootstrapErrorScreen(onRetry: () => retried = true)),
    );

    expect(
      find.text(
        'Se necesita conexión a internet la primera vez para conectar con el hogar.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TextFormField), findsNothing);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(retried, isTrue);
  });
}
