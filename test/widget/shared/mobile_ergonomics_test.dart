import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_catalog_screen.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/shopping_list_screen.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/providers.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/weekly_menu_board_screen.dart';

import '../../helpers/fakes/fake_household_repository.dart';
import '../../helpers/fakes/fake_recipe_repository.dart';
import '../../helpers/fakes/fake_recipe_usage_query.dart';
import '../../helpers/fakes/fake_shopping_list_repository.dart';
import '../../helpers/fakes/fake_sync_status_port.dart';
import '../../helpers/fakes/fake_weekly_menu_cycle_port.dart';
import '../../helpers/fakes/fake_weekly_menu_repository.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

const HouseholdId _householdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);
const MemberId _anaId = MemberId('22222222-2222-4222-8222-222222222201');
const MemberId _luisId = MemberId('22222222-2222-4222-8222-222222222202');

ThemeData _buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    colorSchemeSeed: const Color(0xFF3E6B48),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

Household _buildHousehold() {
  return Household(
    id: _householdId,
    name: 'Casa',
    members: [
      Member(id: _anaId, householdId: _householdId, displayName: 'Ana'),
      Member(id: _luisId, householdId: _householdId, displayName: 'Luis'),
    ],
  );
}

Recipe _buildRecipe(int index) {
  final id = 'rec-${index.toString().padLeft(2, '0')}';
  final result = Recipe.create(
    id: RecipeId(id),
    householdId: _householdId,
    title: 'Receta casera ${index.toString().padLeft(2, '0')}',
    mealSlots: const {MealSlotType.lunch},
    ingredients: const [
      RecipeIngredientInput(
        name: 'Ingrediente',
        unit: CanonicalUnit.grams,
        rawQuantity: '200',
      ),
    ],
    ingredientIdBuilder: (i) => RecipeIngredientId('$id-ing-$i'),
    createdAt: DateTime.utc(2026, 12, 1),
  );
  return switch (result) {
    Success(value: final recipe) => recipe,
    Failure(error: final failure) =>
      throw StateError('Receta inválida: $failure'),
  };
}

Quantity _qty(String raw) =>
    (Quantity.parse(raw) as Success<Quantity, QuantityFailure>).value;

Widget _wrapMobileApp(
  Widget home, {
  Key? scopeKey,
  required List<Override> overrides,
}) {
  return ProviderScope(
    key: scopeKey,
    overrides: overrides,
    child: MaterialApp(
      theme: _buildAppTheme(),
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: home,
    ),
  );
}

void main() {
  testWidgets(
    'DishAssignmentBottomSheet con 25 recetas mantiene controles y CTA visibles sin scroll en 360x740 (1.3x)',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final recipes = [for (var i = 1; i <= 25; i++) _buildRecipe(i)];
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository(initialRecipes: recipes);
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

      await tester.pumpWidget(
        _wrapMobileApp(
          const WeeklyMenuBoardScreen(),
          scopeKey: const ValueKey('menu_scope'),
          overrides: [
            weeklyMenuHouseholdIdProvider.overrideWithValue(_householdId),
            weeklyMenuHouseholdRepositoryPortProvider.overrideWithValue(
              householdRepo,
            ),
            weeklyMenuRecipeRepositoryPortProvider.overrideWithValue(
              recipeRepo,
            ),
            weeklyMenuRepositoryPortProvider.overrideWithValue(menuRepo),
            weeklyMenuCyclePortProvider.overrideWithValue(cyclePort),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('add_dish_1_almuerzo')));
      await tester.pumpAndSettle();

      final rationsFinder = find.text('Raciones');
      final forWhomFinder = find.text('Para quién');
      final ctaTextFinder = find.text('Añadir al hueco');
      final ctaButtonFinder = find.ancestor(
        of: ctaTextFinder,
        matching: find.byType(FilledButton),
      );

      expect(rationsFinder, findsOneWidget);
      expect(forWhomFinder, findsOneWidget);
      expect(ctaButtonFinder, findsOneWidget);

      final viewportRect = Rect.fromLTWH(0, 0, 360, 740);
      expect(
        viewportRect.contains(tester.getCenter(rationsFinder)),
        isTrue,
        reason: 'Raciones debe ser visible sin hacer scroll',
      );
      expect(
        viewportRect.contains(tester.getCenter(forWhomFinder)),
        isTrue,
        reason: 'Para quién debe ser visible sin hacer scroll',
      );
      expect(
        viewportRect.contains(tester.getCenter(ctaButtonFinder)),
        isTrue,
        reason: 'El botón Añadir al hueco debe ser visible sin hacer scroll',
      );
      expect(tester.getSize(ctaButtonFinder).height, greaterThanOrEqualTo(48));

      // Selecciona la 1.ª receta y pulsa Añadir al hueco sin hacer scroll.
      await tester.tap(find.byKey(const ValueKey('picker_recipe_rec-01')));
      await tester.pumpAndSettle();
      await tester.tap(ctaButtonFinder);
      await tester.pumpAndSettle();

      expect(find.text('Añadir plato'), findsNothing);
      expect(find.text('Receta casera 01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ShoppingListScreen garantiza áreas táctiles >= 48dp y cero overflows en 360x740 (1.3x)',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final menuItem =
          (MenuShoppingItem.create(
                    id: const ShoppingItemId('m-rice'),
                    householdId: _householdId,
                    displayName: 'Arroz bomba de grano largo',
                    unit: CanonicalUnit.kilograms,
                    quantity: _qty('1,2'),
                    isPurchased: false,
                    createdAt: DateTime.utc(2026, 12, 31, 10),
                  )
                  as Success<MenuShoppingItem, ShoppingListFailure>)
              .value;
      final freeItem =
          (FreeShoppingItem.create(
                    id: const ShoppingItemId('f-paper'),
                    householdId: _householdId,
                    displayName: 'Papel higiénico',
                    isPurchased: false,
                    createdAt: DateTime.utc(2026, 12, 31, 10),
                  )
                  as Success<FreeShoppingItem, ShoppingListFailure>)
              .value;

      final repository = FakeShoppingListRepository(
        initialItems: [menuItem, freeItem],
      );
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await syncStatus.dispose();
      });

      await tester.pumpWidget(
        _wrapMobileApp(
          const ShoppingListScreen(),
          overrides: [
            shoppingListHouseholdIdProvider.overrideWithValue(_householdId),
            shoppingListRepositoryPortProvider.overrideWithValue(repository),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      for (final key in const [
        ValueKey('add_free_item_button'),
        ValueKey('adjust_item_m-rice'),
        ValueKey('delete_free_item_f-paper'),
      ]) {
        final size = tester.getSize(find.byKey(key));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }

      for (final key in const [
        ValueKey('shopping_item_m-rice'),
        ValueKey('shopping_item_f-paper'),
      ]) {
        final size = tester.getSize(find.byKey(key));
        expect(size.height, greaterThanOrEqualTo(48));
      }

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RecipeCatalogScreen reserva padding inferior para el FAB y WeeklyMenuBoardScreen evita overflows en barra de ciclo',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final recipes = [for (var i = 1; i <= 12; i++) _buildRecipe(i)];
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildHousehold()],
      );
      final recipeRepo = FakeRecipeRepository(initialRecipes: recipes);
      final usageQuery = FakeRecipeUsageQuery();
      final menuRepo = FakeWeeklyMenuRepository();
      final syncStatus = FakeSyncStatusPort();
      final cyclePort = FakeWeeklyMenuCyclePort();
      addTearDown(() async {
        await householdRepo.dispose();
        await recipeRepo.dispose();
        await usageQuery.dispose();
        await menuRepo.dispose();
        await syncStatus.dispose();
        await cyclePort.dispose();
      });

      await tester.pumpWidget(
        _wrapMobileApp(
          RecipeCatalogScreen(onCreateRecipe: () {}, onOpenRecipe: (_) {}),
          scopeKey: const ValueKey('catalog_scope'),
          overrides: [
            recipesHouseholdIdProvider.overrideWithValue(_householdId),
            recipeRepositoryPortProvider.overrideWithValue(recipeRepo),
            recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final catalogListView = tester.widget<ListView>(find.byType(ListView));
      final padding = catalogListView.padding! as EdgeInsets;
      expect(padding.bottom, greaterThanOrEqualTo(80));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapMobileApp(
          const WeeklyMenuBoardScreen(),
          scopeKey: const ValueKey('menu_scope'),
          overrides: [
            weeklyMenuHouseholdIdProvider.overrideWithValue(_householdId),
            weeklyMenuHouseholdRepositoryPortProvider.overrideWithValue(
              householdRepo,
            ),
            weeklyMenuRecipeRepositoryPortProvider.overrideWithValue(
              recipeRepo,
            ),
            weeklyMenuRepositoryPortProvider.overrideWithValue(menuRepo),
            weeklyMenuCyclePortProvider.overrideWithValue(cyclePort),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final newMenuSize = tester.getSize(
        find.byKey(const ValueKey('start_new_menu_button')),
      );
      final generateSize = tester.getSize(
        find.byKey(const ValueKey('generate_shopping_list_button')),
      );
      expect(newMenuSize.height, greaterThanOrEqualTo(48));
      expect(generateSize.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    },
  );
}
