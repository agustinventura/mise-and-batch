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
  required List<RecipeIngredientInput> ingredients,
}) {
  final result = Recipe.create(
    id: RecipeId(id),
    householdId: _householdId,
    title: title,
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
    'lista recetas alfabéticamente con contador de ingredientes y dispara onOpenRecipe',
    (tester) async {
      final recetaTortilla = _buildRecipe(
        id: 'rec-2',
        title: 'Tortilla española',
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
      expect(find.text('1 ingrediente'), findsOneWidget);
      expect(find.text('3 ingredientes'), findsOneWidget);

      await tester.tap(find.text('Tortilla española'));
      await tester.pump();
      expect(openedId, equals(recetaTortilla.id));
    },
  );
}
