import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

Recipe _buildSampleRecipe({
  required HouseholdId householdId,
  required RecipeId id,
  required String title,
  Set<MealSlotType> mealSlots = const {MealSlotType.lunch},
  String instructions = '',
  int ingredientSeed = 100,
  List<RecipeIngredientInput>? ingredients,
}) {
  final result = Recipe.create(
    id: id,
    householdId: householdId,
    title: title,
    mealSlots: mealSlots,
    instructions: instructions,
    ingredients:
        ingredients ??
        const [
          RecipeIngredientInput(
            name: 'Patata',
            unit: CanonicalUnit.grams,
            rawQuantity: '500',
          ),
          RecipeIngredientInput(name: 'Sal', unit: CanonicalUnit.toTaste),
        ],
    ingredientIdBuilder:
        (index) => RecipeIngredientId(
          '00000000-0000-4000-8000-${(ingredientSeed + index).toString().padLeft(12, '0')}',
        ),
    createdAt: DateTime.utc(2026, 12, 29, 10),
  );
  return (result as Success<Recipe, RecipeFailure>).value;
}

void runRecipeRepositoryContractTests({
  required String description,
  required Future<
    ({
      RecipeRepositoryPort repository,
      HouseholdId householdId,
      Future<void> Function() dispose,
    })
  >
  Function()
  setUpHarness,
}) {
  group('Contrato RecipeRepositoryPort ($description)', () {
    test('crea, ordena por título, actualiza y elimina recetas', () async {
      final harness = await setUpHarness();
      addTearDown(harness.dispose);

      const idTortilla = RecipeId('00000000-0000-4000-8000-000000000010');
      const idEnsalada = RecipeId('00000000-0000-4000-8000-000000000011');

      final tortilla = _buildSampleRecipe(
        householdId: harness.householdId,
        id: idTortilla,
        title: 'Tortilla de patatas',
        instructions: 'Freír y cuajar.',
        ingredientSeed: 100,
      );
      final ensalada = _buildSampleRecipe(
        householdId: harness.householdId,
        id: idEnsalada,
        title: 'Ensalada mixta',
        ingredientSeed: 200,
      );

      expect(
        await harness.repository.saveRecipe(tortilla),
        isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
      );
      expect(
        await harness.repository.saveRecipe(ensalada),
        isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
      );

      final listResult = await harness.repository.getRecipes(
        harness.householdId,
      );
      expect(listResult, isA<Success<List<Recipe>, InfrastructureFailure>>());
      final recipes =
          (listResult as Success<List<Recipe>, InfrastructureFailure>).value;
      expect(recipes.map((r) => r.title).toList(), [
        'Ensalada mixta',
        'Tortilla de patatas',
      ]);

      final updated = _buildSampleRecipe(
        householdId: harness.householdId,
        id: idEnsalada,
        title: 'Ensalada completa',
        mealSlots: const {MealSlotType.dinner, MealSlotType.lunch},
        instructions: 'Mezclar en bol.',
        ingredients: const [
          RecipeIngredientInput(
            id: RecipeIngredientId('00000000-0000-4000-8000-000000000103'),
            name: 'Lechuga',
            unit: CanonicalUnit.units,
            rawQuantity: '1',
          ),
          RecipeIngredientInput(
            id: RecipeIngredientId('00000000-0000-4000-8000-000000000104'),
            name: 'Aceite',
            unit: CanonicalUnit.tablespoons,
            rawQuantity: '2',
          ),
        ],
      );
      expect(
        await harness.repository.saveRecipe(updated),
        isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
      );

      final afterUpdate =
          (await harness.repository.getRecipes(harness.householdId)
                  as Success<List<Recipe>, InfrastructureFailure>)
              .value;
      final fetched = afterUpdate.firstWhere((r) => r.id == idEnsalada);
      expect(fetched.title, 'Ensalada completa');
      expect(fetched.mealSlots.toList(), [
        MealSlotType.lunch,
        MealSlotType.dinner,
      ]);
      expect(fetched.instructions, 'Mezclar en bol.');
      expect(fetched.ingredients.map((i) => i.name).toList(), [
        'Lechuga',
        'Aceite',
      ]);
      expect(fetched.ingredients.map((i) => i.sortOrder).toList(), [0, 1]);

      expect(
        await harness.repository.deleteRecipe(
          householdId: harness.householdId,
          recipeId: idTortilla,
        ),
        isA<Success<Unit, AppFailure<RecipeFailure>>>(),
      );

      final afterDelete =
          (await harness.repository.getRecipes(harness.householdId)
                  as Success<List<Recipe>, InfrastructureFailure>)
              .value;
      expect(afterDelete.map((r) => r.id).toList(), [idEnsalada]);
    });

    test('watchRecipes emite snapshot inicial y cambios reactivos', () async {
      final harness = await setUpHarness();
      addTearDown(harness.dispose);

      const idSopa = RecipeId('00000000-0000-4000-8000-000000000012');
      final streamFuture =
          harness.repository.watchRecipes(harness.householdId).take(2).toList();

      await Future<void>.delayed(Duration.zero);
      await harness.repository.saveRecipe(
        _buildSampleRecipe(
          householdId: harness.householdId,
          id: idSopa,
          title: 'Sopa rápida',
          ingredientSeed: 300,
        ),
      );

      final emissions = await streamFuture;
      expect(emissions.first, isEmpty);
      expect(emissions.last.map((r) => r.title).toList(), ['Sopa rápida']);
    });

    test('deleteRecipe devuelve RecipeNotFound si no existe', () async {
      final harness = await setUpHarness();
      addTearDown(harness.dispose);

      final result = await harness.repository.deleteRecipe(
        householdId: harness.householdId,
        recipeId: const RecipeId('00000000-0000-4000-8000-000000000999'),
      );
      expect(result, isA<Failure<Unit, AppFailure<RecipeFailure>>>());
      final error = (result as Failure<Unit, AppFailure<RecipeFailure>>).error;
      expect(error, isA<BusinessFailure<RecipeFailure>>());
      expect(
        (error as BusinessFailure<RecipeFailure>).failure,
        isA<RecipeNotFound>(),
      );
    });
  });
}
