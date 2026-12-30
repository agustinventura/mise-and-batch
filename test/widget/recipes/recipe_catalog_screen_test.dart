import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_catalog_screen.dart';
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
}) {
  final result = Recipe.create(
    id: RecipeId(id),
    householdId: _householdId,
    title: title,
    mealSlots: mealSlots,
    ingredients: ingredients,
    ingredientIdBuilder: (index) => RecipeIngredientId('$id-ing-$index'),
    createdAt: DateTime.utc(2026, 12, 1),
  );
  return switch (result) {
    Success(value: final recipe) => recipe,
    Failure(error: final failure) =>
      throw StateError('Receta inválida: $failure'),
  };
}

void main() {
  testWidgets('muestra estado vacío guiado y dispara onCreateRecipe', (
    tester,
  ) async {
    final repository = FakeRecipeRepository();
    final usageQuery = FakeRecipeUsageQuery();
    final syncStatus = FakeSyncStatusPort();
    addTearDown(() async {
      await repository.dispose();
      await usageQuery.dispose();
      await syncStatus.dispose();
    });

    var createTapped = false;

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
          home: RecipeCatalogScreen(
            onCreateRecipe: () => createTapped = true,
            onOpenRecipe: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aún no hay recetas'), findsOneWidget);
    expect(find.text('Nueva receta'), findsOneWidget);

    await tester.tap(find.text('Nueva receta'));
    await tester.pump();
    expect(createTapped, isTrue);
  });

  testWidgets(
    'lista recetas alfabéticamente con resumen de franjas e ingredientes y dispara onOpenRecipe',
    (tester) async {
      final recetaTortilla = _buildRecipe(
        id: 'rec-2',
        title: 'Tortilla española',
        mealSlots: const {MealSlotType.dinner, MealSlotType.lunch},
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
      final recetaArroz = _buildRecipe(
        id: 'rec-1',
        title: 'Arroz blanco',
        mealSlots: const {MealSlotType.lunch},
        ingredients: const [
          RecipeIngredientInput(
            name: 'Arroz',
            unit: CanonicalUnit.grams,
            rawQuantity: '200',
          ),
        ],
      );

      final repository = FakeRecipeRepository(
        initialRecipes: [recetaTortilla, recetaArroz],
      );
      final usageQuery = FakeRecipeUsageQuery();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await usageQuery.dispose();
        await syncStatus.dispose();
      });

      RecipeId? openedId;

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
            home: RecipeCatalogScreen(
              onCreateRecipe: () {},
              onOpenRecipe: (id) => openedId = id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final arrozTop = tester.getTopLeft(find.text('Arroz blanco')).dy;
      final tortillaTop = tester.getTopLeft(find.text('Tortilla española')).dy;
      expect(arrozTop, lessThan(tortillaTop));
      expect(find.text('Todas (2)'), findsOneWidget);
      expect(find.text('Desayuno (0)'), findsOneWidget);
      expect(find.text('Almuerzo (2)'), findsOneWidget);
      expect(find.text('Merienda (0)'), findsOneWidget);
      expect(find.text('Cena (1)'), findsOneWidget);
      expect(find.text('Almuerzo · 1 ingrediente'), findsOneWidget);
      expect(find.text('Almuerzo · Cena · 3 ingredientes'), findsOneWidget);

      await tester.tap(find.text('Tortilla española'));
      await tester.pump();
      expect(openedId, equals(recetaTortilla.id));
    },
  );

  testWidgets(
    'CU-03.4: filtra por franja con chips, muestra estado vacío filtrado y botón Ver todas',
    (tester) async {
      final desayuno = _buildRecipe(
        id: 'rec-b',
        title: 'Tostadas',
        mealSlots: const {MealSlotType.breakfast},
        ingredients: const [
          RecipeIngredientInput(
            name: 'Pan',
            unit: CanonicalUnit.units,
            rawQuantity: '2',
          ),
        ],
      );
      final almuerzo = _buildRecipe(
        id: 'rec-l',
        title: 'Lentejas',
        mealSlots: const {MealSlotType.lunch},
        ingredients: const [
          RecipeIngredientInput(
            name: 'Lentejas',
            unit: CanonicalUnit.grams,
            rawQuantity: '300',
          ),
        ],
      );
      final mixta = _buildRecipe(
        id: 'rec-ld',
        title: 'Tortilla',
        mealSlots: const {MealSlotType.lunch, MealSlotType.dinner},
        ingredients: const [
          RecipeIngredientInput(
            name: 'Huevo',
            unit: CanonicalUnit.units,
            rawQuantity: '4',
          ),
        ],
      );

      final repository = FakeRecipeRepository(
        initialRecipes: [desayuno, almuerzo, mixta],
      );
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
            home: RecipeCatalogScreen(
              onCreateRecipe: () {},
              onOpenRecipe: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Filtrar por Almuerzo
      await tester.tap(find.byKey(const ValueKey('recipe_filter_almuerzo')));
      await tester.pumpAndSettle();
      expect(find.text('Lentejas'), findsOneWidget);
      expect(find.text('Tortilla'), findsOneWidget);
      expect(find.text('Tostadas'), findsNothing);

      // Filtrar por Merienda (vacía)
      final meriendaChip = find.byKey(const ValueKey('recipe_filter_merienda'));
      await tester.ensureVisible(meriendaChip);
      await tester.tap(meriendaChip);
      await tester.pumpAndSettle();
      expect(find.text('No hay recetas para Merienda'), findsOneWidget);
      expect(find.text('Ver todas'), findsOneWidget);

      // Volver a todas
      await tester.tap(find.text('Ver todas'));
      await tester.pumpAndSettle();
      expect(find.text('Tostadas'), findsOneWidget);
      expect(find.text('Lentejas'), findsOneWidget);
      expect(find.text('Tortilla'), findsOneWidget);
    },
  );
}
