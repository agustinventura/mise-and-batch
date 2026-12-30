import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_form_screen.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';

import '../../helpers/fakes/fake_recipe_repository.dart';
import '../../helpers/fakes/fake_recipe_usage_query.dart';
import '../../helpers/fakes/fake_sync_status_port.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

const HouseholdId _householdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);

Future<void> _pumpForm(
  WidgetTester tester, {
  required FakeRecipeRepository repository,
  required FakeRecipeUsageQuery usageQuery,
  required FakeSyncStatusPort syncStatus,
  MealSlotType? initialCatalogFilter,
  RecipeId? recipeId,
  ValueChanged<Recipe>? onSaved,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        recipesHouseholdIdProvider.overrideWithValue(_householdId),
        recipeRepositoryPortProvider.overrideWithValue(repository),
        recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
        syncStatusPortProvider.overrideWithValue(syncStatus),
        idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
        if (initialCatalogFilter != null)
          selectedRecipeMealSlotFilterProvider.overrideWith(
            (ref) => initialCatalogFilter,
          ),
      ],
      child: MaterialApp(
        home: RecipeFormScreen(recipeId: recipeId, onSaved: onSaved ?? (_) {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _selectUnit(
  WidgetTester tester,
  String rowId,
  CanonicalUnit targetUnit,
  String label,
) async {
  final dropdownFinder = find.byType(DropdownButtonFormField<CanonicalUnit>);
  final rowDropdown = dropdownFinder.evaluate().firstWhere(
    (element) =>
        element.widget.key is ValueKey<String> &&
        (element.widget.key! as ValueKey<String>).value.startsWith(
          '${rowId}_unit_',
        ),
  );
  await tester.ensureVisible(find.byWidget(rowDropdown.widget));
  await tester.tap(find.byWidget(rowDropdown.widget));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
  expect(targetUnit.name, isNotEmpty);
}

Future<void> _scrollToReveal(
  WidgetTester tester,
  Finder finder, {
  double delta = -200,
}) async {
  await tester.pumpAndSettle();
  if (finder.evaluate().isEmpty) {
    final scrollable =
        find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first;
    await tester.scrollUntilVisible(finder, delta, scrollable: scrollable);
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _scrollAndTap(
  WidgetTester tester,
  Finder finder, {
  double delta = 200,
}) async {
  await _scrollToReveal(tester, finder, delta: delta);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'CU-02.1: alta válida con Patata 500 g, Huevo 4 unidades, Sal al gusto e instrucciones',
    (tester) async {
      final repository = FakeRecipeRepository();
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      Recipe? savedRecipe;
      await _pumpForm(
        tester,
        repository: repository,
        usageQuery: usageQuery,
        syncStatus: syncStatus,
        onSaved: (recipe) => savedRecipe = recipe,
      );

      await tester.enterText(
        find.byKey(const ValueKey('recipe_title_field')),
        'Tortilla española',
      );
      await _scrollAndTap(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_cena')),
      );
      await _scrollAndTap(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_almuerzo')),
      );

      // Fila 1: Patata — 500 g
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_name')),
        'Patata',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
        '500',
      );
      await _selectUnit(
        tester,
        'ingredient_row_1',
        CanonicalUnit.grams,
        'Gramos',
      );

      // Añadir fila 2: Huevo — 4 unidades
      await _scrollAndTap(tester, find.text('+ Añadir ingrediente'));
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_2_name')),
        'Huevo',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_2_quantity')),
        '4',
      );

      // Añadir fila 3: Sal — al gusto
      await _scrollAndTap(tester, find.text('+ Añadir ingrediente'));
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_3_name')),
        'Sal',
      );
      await _selectUnit(
        tester,
        'ingredient_row_3',
        CanonicalUnit.toTaste,
        'Al gusto',
      );

      await tester.enterText(
        find.byKey(const ValueKey('recipe_instructions_field')),
        'Freír patatas y cuajar con huevo.',
      );

      await _scrollAndTap(tester, find.text('Guardar receta'));

      expect(savedRecipe, isNotNull);
      expect(savedRecipe!.title, 'Tortilla española');
      expect(savedRecipe!.mealSlots.toList(), [
        MealSlotType.lunch,
        MealSlotType.dinner,
      ]);
      expect(savedRecipe!.instructions, 'Freír patatas y cuajar con huevo.');
      expect(savedRecipe!.ingredients, hasLength(3));
      expect(savedRecipe!.ingredients[0].name, 'Patata');
      expect(savedRecipe!.ingredients[0].unit, CanonicalUnit.grams);
      expect(savedRecipe!.ingredients[0].quantity?.formatClean(), '500');
      expect(savedRecipe!.ingredients[1].name, 'Huevo');
      expect(savedRecipe!.ingredients[1].unit, CanonicalUnit.units);
      expect(savedRecipe!.ingredients[1].quantity?.formatClean(), '4');
      expect(savedRecipe!.ingredients[2].name, 'Sal');
      expect(savedRecipe!.ingredients[2].unit, CanonicalUnit.toTaste);
      expect(savedRecipe!.ingredients[2].quantity, isNull);
    },
  );

  testWidgets(
    'CU-02.2: título vacío y lista sin ingredientes muestran errores inline sin descartar datos',
    (tester) async {
      final repository = FakeRecipeRepository();
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      await _pumpForm(
        tester,
        repository: repository,
        usageQuery: usageQuery,
        syncStatus: syncStatus,
      );

      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_name')),
        'Arroz',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
        '250',
      );

      // Guardar con título vacío
      await _scrollAndTap(tester, find.text('Guardar receta'));
      await _scrollToReveal(
        tester,
        find.text('Introduce un título para la receta.'),
      );
      expect(find.text('Introduce un título para la receta.'), findsOneWidget);
      expect(find.text('Arroz'), findsOneWidget);
      expect(find.text('250'), findsOneWidget);

      // Rellenar título, comprobar error sin franjas, luego seleccionar franja y borrar fila
      await tester.enterText(
        find.byKey(const ValueKey('recipe_title_field')),
        'Arroz sencillo',
      );
      await _scrollAndTap(tester, find.text('Guardar receta'));
      await _scrollToReveal(
        tester,
        find.text('Selecciona al menos una franja de comida.'),
      );
      expect(
        find.text('Selecciona al menos una franja de comida.'),
        findsOneWidget,
      );
      await _scrollToReveal(tester, find.text('Arroz sencillo'));
      expect(find.text('Arroz sencillo'), findsOneWidget);
      expect(find.text('Arroz'), findsOneWidget);

      await _scrollAndTap(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_almuerzo')),
        delta: -200,
      );
      await _scrollAndTap(
        tester,
        find.byKey(const ValueKey('ingredient_row_1_remove')),
      );
      await _scrollAndTap(tester, find.text('Guardar receta'));
      await _scrollToReveal(
        tester,
        find.text('Añade al menos un ingrediente.'),
      );
      expect(find.text('Añade al menos un ingrediente.'), findsOneWidget);
      await _scrollToReveal(tester, find.text('Arroz sencillo'));
      expect(find.text('Arroz sencillo'), findsOneWidget);
    },
  );

  testWidgets(
    'preselecciona la franja activa del filtro del catálogo al abrir formulario nuevo',
    (tester) async {
      final repository = FakeRecipeRepository();
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      await _pumpForm(
        tester,
        repository: repository,
        usageQuery: usageQuery,
        syncStatus: syncStatus,
        initialCatalogFilter: MealSlotType.dinner,
      );

      final dinnerChip = tester.widget<FilterChip>(
        find.byKey(const ValueKey('recipe_meal_slot_cena')),
      );
      final lunchChip = tester.widget<FilterChip>(
        find.byKey(const ValueKey('recipe_meal_slot_almuerzo')),
      );
      expect(dinnerChip.selected, isTrue);
      expect(lunchChip.selected, isFalse);
    },
  );

  testWidgets(
    'CU-02.3: cantidad vacía, 0 y -5 muestran error inline exigiendo cantidad positiva',
    (tester) async {
      final repository = FakeRecipeRepository();
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      await _pumpForm(
        tester,
        repository: repository,
        usageQuery: usageQuery,
        syncStatus: syncStatus,
      );

      await tester.enterText(
        find.byKey(const ValueKey('recipe_title_field')),
        'Sopa',
      );
      await _scrollAndTap(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_cena')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_name')),
        'Agua',
      );

      for (final invalidQuantity in ['', '0', '-5']) {
        await tester.enterText(
          find.byKey(const ValueKey('ingredient_row_1_quantity')),
          invalidQuantity,
        );
        await _scrollAndTap(tester, find.text('Guardar receta'));
        expect(
          find.text('Introduce una cantidad mayor que cero.'),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'CU-02.4: al cambiar a Al gusto oculta TextField numérico, muestra Sin cantidad y limpia valor al volver a Gramos',
    (tester) async {
      final repository = FakeRecipeRepository();
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      await _pumpForm(
        tester,
        repository: repository,
        usageQuery: usageQuery,
        syncStatus: syncStatus,
      );

      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
        '200',
      );
      await _selectUnit(
        tester,
        'ingredient_row_1',
        CanonicalUnit.toTaste,
        'Al gusto',
      );

      expect(
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
        findsNothing,
      );
      expect(find.text('Sin cantidad'), findsOneWidget);

      await _selectUnit(
        tester,
        'ingredient_row_1',
        CanonicalUnit.grams,
        'Gramos',
      );
      final quantityField = tester.widget<TextField>(
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
      );
      expect(quantityField.controller?.text, isEmpty);
      expect(find.text('Sin cantidad'), findsNothing);
    },
  );

  testWidgets(
    'CU-03.1: modo edición precarga datos, permite modificar y guardar',
    (tester) async {
      final existingResult = Recipe.create(
        id: const RecipeId('rec-edit-1'),
        householdId: _householdId,
        title: 'Pasta con tomate',
        mealSlots: const {MealSlotType.lunch},
        ingredients: const [
          RecipeIngredientInput(
            id: RecipeIngredientId('ing-1'),
            name: 'Pasta',
            unit: CanonicalUnit.grams,
            rawQuantity: '250',
          ),
        ],
        ingredientIdBuilder: (i) => RecipeIngredientId('gen-$i'),
        instructions: 'Cocer 10 minutos.',
        createdAt: DateTime.utc(2026, 12, 1),
      );
      final existing = (existingResult as Success<Recipe, Object?>).value;

      final repository = FakeRecipeRepository(initialRecipes: [existing]);
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      Recipe? updatedRecipe;
      await _pumpForm(
        tester,
        repository: repository,
        usageQuery: usageQuery,
        syncStatus: syncStatus,
        recipeId: existing.id,
        onSaved: (recipe) => updatedRecipe = recipe,
      );

      expect(find.text('Editar receta'), findsOneWidget);
      expect(find.text('Pasta con tomate'), findsOneWidget);
      expect(find.text('Pasta'), findsOneWidget);
      expect(find.text('250'), findsOneWidget);
      expect(find.text('Cocer 10 minutos.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('recipe_title_field')),
        'Pasta con tomate y albahaca',
      );
      await _scrollAndTap(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_cena')),
      );
      await _scrollAndTap(tester, find.text('Guardar receta'));

      expect(updatedRecipe, isNotNull);
      expect(updatedRecipe!.id, existing.id);
      expect(updatedRecipe!.title, 'Pasta con tomate y albahaca');
      expect(updatedRecipe!.mealSlots.toList(), [
        MealSlotType.lunch,
        MealSlotType.dinner,
      ]);
    },
  );

  testWidgets(
    'fallo NetworkUnavailable al guardar preserva borrador completo y Reintentar guarda al recuperar señal',
    (tester) async {
      final repository =
          FakeRecipeRepository()..nextWriteFailure = const NetworkUnavailable();
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      Recipe? savedRecipe;
      await _pumpForm(
        tester,
        repository: repository,
        usageQuery: usageQuery,
        syncStatus: syncStatus,
        onSaved: (recipe) => savedRecipe = recipe,
      );

      await tester.enterText(
        find.byKey(const ValueKey('recipe_title_field')),
        'Lentejas',
      );
      await _scrollAndTap(
        tester,
        find.byKey(const ValueKey('recipe_meal_slot_almuerzo')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_name')),
        'Lentejas pardinas',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ingredient_row_1_quantity')),
        '300',
      );
      await tester.enterText(
        find.byKey(const ValueKey('recipe_instructions_field')),
        'Cocer a fuego lento.',
      );

      await _scrollAndTap(tester, find.text('Guardar receta'));

      expect(savedRecipe, isNull);
      expect(
        find.text('Sin conexión. Comprueba tu cobertura e inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('Cocer a fuego lento.'), findsOneWidget);
      await _scrollToReveal(tester, find.text('Lentejas'));
      expect(find.text('Lentejas'), findsOneWidget);
      expect(find.text('Lentejas pardinas'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);

      repository.nextWriteFailure = null;
      await _scrollAndTap(tester, find.text('Reintentar'));

      expect(savedRecipe, isNotNull);
      expect(savedRecipe!.title, 'Lentejas');
    },
  );
}
