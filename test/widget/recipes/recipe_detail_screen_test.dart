import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_detail_screen.dart';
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

Recipe _buildRecipe({
  required String id,
  required String title,
  Set<MealSlotType> mealSlots = const {MealSlotType.lunch},
  required List<RecipeIngredientInput> ingredients,
  String instructions = '',
}) {
  final result = Recipe.create(
    id: RecipeId(id),
    householdId: _householdId,
    title: title,
    mealSlots: mealSlots,
    ingredients: ingredients,
    ingredientIdBuilder: (index) => RecipeIngredientId('$id-ing-$index'),
    instructions: instructions,
    createdAt: DateTime.utc(2026, 12, 1),
  );
  return switch (result) {
    Success(value: final recipe) => recipe,
    Failure(error: final failure) =>
      throw StateError('Receta inválida: $failure'),
  };
}

void main() {
  testWidgets(
    'muestra ingredientes formateados, instrucciones rellenas/vacías y onEditRecipe',
    (tester) async {
      final recipeWithInstructions = _buildRecipe(
        id: 'rec-1',
        title: 'Tortilla española',
        mealSlots: const {MealSlotType.dinner, MealSlotType.lunch},
        instructions: 'Batir huevos y cuajar.',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Patata',
            unit: CanonicalUnit.grams,
            rawQuantity: '500',
          ),
          RecipeIngredientInput(
            name: 'Huevo',
            unit: CanonicalUnit.units,
            rawQuantity: '4',
          ),
          RecipeIngredientInput(name: 'Sal', unit: CanonicalUnit.toTaste),
        ],
      );

      final repository = FakeRecipeRepository(
        initialRecipes: [recipeWithInstructions],
      );
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      RecipeId? editedId;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recipesHouseholdIdProvider.overrideWithValue(_householdId),
            recipeRepositoryPortProvider.overrideWithValue(repository),
            recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
          child: MaterialApp(
            home: RecipeDetailScreen(
              recipeId: recipeWithInstructions.id,
              onEditRecipe: (id) => editedId = id,
              onDeleted: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final lunchChip = find.byKey(const ValueKey('detail_meal_slot_almuerzo'));
      final dinnerChip = find.byKey(const ValueKey('detail_meal_slot_cena'));
      expect(lunchChip, findsOneWidget);
      expect(dinnerChip, findsOneWidget);
      expect(
        tester.getTopLeft(lunchChip).dx,
        lessThan(tester.getTopLeft(dinnerChip).dx),
      );
      expect(find.text('Patata — 500 g'), findsOneWidget);
      expect(find.text('Huevo — 4 unidades'), findsOneWidget);
      expect(find.text('Sal — al gusto'), findsOneWidget);
      expect(find.text('Batir huevos y cuajar.'), findsOneWidget);

      await tester.tap(find.text('Editar'));
      await tester.pump();
      expect(editedId, equals(recipeWithInstructions.id));
    },
  );

  testWidgets('muestra "Sin instrucciones" cuando instrucciones está vacío', (
    tester,
  ) async {
    final recipe = _buildRecipe(
      id: 'rec-sin-inst',
      title: 'Tostada',
      ingredients: const [
        RecipeIngredientInput(
          name: 'Pan',
          unit: CanonicalUnit.units,
          rawQuantity: '1',
        ),
      ],
    );

    final repository = FakeRecipeRepository(initialRecipes: [recipe]);
    final usageQuery = FakeRecipeUsageQuery();
    final syncStatus = FakeSyncStatusPort();
    addTearDown(() async {
      await repository.dispose();
      await usageQuery.dispose();
      await syncStatus.dispose();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recipesHouseholdIdProvider.overrideWithValue(_householdId),
          recipeRepositoryPortProvider.overrideWithValue(repository),
          recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
          syncStatusPortProvider.overrideWithValue(syncStatus),
          idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
        ],
        child: MaterialApp(
          home: RecipeDetailScreen(
            recipeId: recipe.id,
            onEditRecipe: (_) {},
            onDeleted: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pan — 1 unidad'), findsOneWidget);
    expect(find.text('Sin instrucciones'), findsOneWidget);
  });

  testWidgets(
    'CU-03.2: cancelar diálogo de eliminación no borra y confirmar borra llamando onDeleted',
    (tester) async {
      final recipe = _buildRecipe(
        id: 'rec-del',
        title: 'Gazpacho',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Tomate',
            unit: CanonicalUnit.grams,
            rawQuantity: '1000',
          ),
        ],
      );

      final repository = FakeRecipeRepository(initialRecipes: [recipe]);
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      var deletedCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recipesHouseholdIdProvider.overrideWithValue(_householdId),
            recipeRepositoryPortProvider.overrideWithValue(repository),
            recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
          child: MaterialApp(
            home: RecipeDetailScreen(
              recipeId: recipe.id,
              onEditRecipe: (_) {},
              onDeleted: () => deletedCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir diálogo y cancelar
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(deletedCalled, isFalse);
      final afterCancel = await repository.getRecipes(_householdId);
      expect(afterCancel, isA<Success<List<Recipe>, InfrastructureFailure>>());
      expect(
        (afterCancel as Success<List<Recipe>, InfrastructureFailure>).value,
        hasLength(1),
      );

      // Abrir diálogo y confirmar
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      final dialogConfirmButton = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Eliminar'),
      );
      await tester.tap(dialogConfirmButton);
      await tester.pumpAndSettle();

      expect(deletedCalled, isTrue);
      final afterConfirm = await repository.getRecipes(_householdId);
      expect(
        (afterConfirm as Success<List<Recipe>, InfrastructureFailure>).value,
        isEmpty,
      );
    },
  );

  testWidgets(
    'muestra SnackBar con Reintentar ante fallo NetworkUnavailable y borra al recuperar red',
    (tester) async {
      final recipe = _buildRecipe(
        id: 'rec-net',
        title: 'Crema de calabaza',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Calabaza',
            unit: CanonicalUnit.grams,
            rawQuantity: '600',
          ),
        ],
      );

      final repository = FakeRecipeRepository(initialRecipes: [recipe])
        ..nextWriteFailure = const NetworkUnavailable();
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      var deletedCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recipesHouseholdIdProvider.overrideWithValue(_householdId),
            recipeRepositoryPortProvider.overrideWithValue(repository),
            recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
          child: MaterialApp(
            home: RecipeDetailScreen(
              recipeId: recipe.id,
              onEditRecipe: (_) {},
              onDeleted: () => deletedCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Eliminar'),
        ),
      );
      await tester.pumpAndSettle();

      expect(deletedCalled, isFalse);
      expect(
        find.text('Sin conexión. Comprueba tu cobertura e inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);

      repository.nextWriteFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(deletedCalled, isTrue);
    },
  );

  testWidgets(
    'CU-03.3: receta en uso muestra banner y deshabilita Editar y Eliminar',
    (tester) async {
      final recipe = _buildRecipe(
        id: 'rec-in-use',
        title: 'Lentejas estofadas',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Lenteja',
            unit: CanonicalUnit.grams,
            rawQuantity: '300',
          ),
        ],
      );

      final repository = FakeRecipeRepository(initialRecipes: [recipe]);
      final usageQuery =
          FakeRecipeUsageQuery()..markInUse(_householdId, recipe.id);
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      RecipeId? editedId;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recipesHouseholdIdProvider.overrideWithValue(_householdId),
            recipeRepositoryPortProvider.overrideWithValue(repository),
            recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
          child: MaterialApp(
            home: RecipeDetailScreen(
              recipeId: recipe.id,
              onEditRecipe: (id) => editedId = id,
              onDeleted: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('recipe_in_use_banner')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Esta receta está asignada al menú semanal activo. Retírala primero del menú para poder editarla o eliminarla.',
        ),
        findsOneWidget,
      );

      final editButtonFinder = find.ancestor(
        of: find.text('Editar'),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      );
      final deleteButtonFinder = find.ancestor(
        of: find.text('Eliminar'),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      );

      expect(
        tester.widget<ButtonStyleButton>(editButtonFinder).onPressed,
        isNull,
      );
      expect(
        tester.widget<ButtonStyleButton>(deleteButtonFinder).onPressed,
        isNull,
      );

      await tester.tap(find.text('Editar'));
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(editedId, isNull);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'CU-05.2: retirar la receta del menú activo oculta el banner y reactiva Editar y Eliminar',
    (tester) async {
      final recipe = _buildRecipe(
        id: 'rec-release',
        title: 'Pollo al horno',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Pollo',
            unit: CanonicalUnit.grams,
            rawQuantity: '800',
          ),
        ],
      );

      final repository = FakeRecipeRepository(initialRecipes: [recipe]);
      final usageQuery =
          FakeRecipeUsageQuery()..markInUse(_householdId, recipe.id);
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      RecipeId? editedId;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recipesHouseholdIdProvider.overrideWithValue(_householdId),
            recipeRepositoryPortProvider.overrideWithValue(repository),
            recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
          child: MaterialApp(
            home: RecipeDetailScreen(
              recipeId: recipe.id,
              onEditRecipe: (id) => editedId = id,
              onDeleted: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('recipe_in_use_banner')),
        findsOneWidget,
      );

      usageQuery.markUnused(_householdId, recipe.id);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('recipe_in_use_banner')), findsNothing);

      final editButtonFinder = find.ancestor(
        of: find.text('Editar'),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      );
      final deleteButtonFinder = find.ancestor(
        of: find.text('Eliminar'),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      );

      expect(
        tester.widget<ButtonStyleButton>(editButtonFinder).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<ButtonStyleButton>(deleteButtonFinder).onPressed,
        isNotNull,
      );

      await tester.tap(find.text('Editar'));
      await tester.pump();
      expect(editedId, equals(recipe.id));

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    },
  );

  testWidgets(
    'carrera concurrente al eliminar muestra SnackBar sin Reintentar y no llama onDeleted',
    (tester) async {
      final recipe = _buildRecipe(
        id: 'rec-race',
        title: 'Arroz caldoso',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Arroz',
            unit: CanonicalUnit.grams,
            rawQuantity: '250',
          ),
        ],
      );

      final repository = FakeRecipeRepository(initialRecipes: [recipe])
        ..simulateConcurrentInUse(_householdId, recipe.id);
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      var deletedCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recipesHouseholdIdProvider.overrideWithValue(_householdId),
            recipeRepositoryPortProvider.overrideWithValue(repository),
            recipeUsageQueryPortProvider.overrideWithValue(usageQuery),
            syncStatusPortProvider.overrideWithValue(syncStatus),
            idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
          ],
          child: MaterialApp(
            home: RecipeDetailScreen(
              recipeId: recipe.id,
              onEditRecipe: (_) {},
              onDeleted: () => deletedCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Eliminar'),
        ),
      );
      await tester.pumpAndSettle();

      expect(deletedCalled, isFalse);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text(
          'Esta receta está en el menú activo. Retírala primero del menú para editarla o borrarla.',
        ),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsNothing);
    },
  );
}
