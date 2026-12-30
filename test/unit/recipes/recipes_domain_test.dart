import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/create_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/delete_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/update_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

import '../../helpers/fakes/fake_recipe_repository.dart';
import '../../helpers/fakes/fake_recipe_usage_query.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

void main() {
  const householdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  final fixedTime = DateTime.utc(2026, 12, 29, 9, 30);

  group('Recipes dominio y casos de uso', () {
    test(
      'admite las 7 unidades canónicas e instrucciones opcionales',
      () async {
        final repo = FakeRecipeRepository();
        addTearDown(repo.dispose);
        final useCase = CreateRecipeUseCase(
          recipeRepository: repo,
          idGenerator: SequentialIdGenerator(),
          now: () => fixedTime,
        );

        final result = await useCase.execute(
          householdId: householdId,
          title: 'Receta completa',
          mealSlots: const {MealSlotType.dinner, MealSlotType.lunch},
          ingredients: const [
            RecipeIngredientInput(
              name: 'Huevos',
              unit: CanonicalUnit.units,
              rawQuantity: '2',
            ),
            RecipeIngredientInput(
              name: 'Harina',
              unit: CanonicalUnit.grams,
              rawQuantity: '250',
            ),
            RecipeIngredientInput(
              name: 'Patata',
              unit: CanonicalUnit.kilograms,
              rawQuantity: '1,5',
            ),
            RecipeIngredientInput(
              name: 'Agua',
              unit: CanonicalUnit.milliliters,
              rawQuantity: '200',
            ),
            RecipeIngredientInput(
              name: 'Leche',
              unit: CanonicalUnit.liters,
              rawQuantity: '1',
            ),
            RecipeIngredientInput(
              name: 'Aceite',
              unit: CanonicalUnit.tablespoons,
              rawQuantity: '2',
            ),
            RecipeIngredientInput(name: 'Sal', unit: CanonicalUnit.toTaste),
          ],
        );

        expect(result, isA<Success<Recipe, AppFailure<RecipeFailure>>>());
        final recipe =
            (result as Success<Recipe, AppFailure<RecipeFailure>>).value;
        expect(recipe.mealSlots.toList(), [
          MealSlotType.lunch,
          MealSlotType.dinner,
        ]);
        expect(recipe.instructions, '');
        expect(recipe.createdAt, fixedTime);
        expect(recipe.ingredients.length, 7);
        expect(recipe.ingredients.last.quantity, isNull);
      },
    );

    test(
      'rechaza recetas sin franjas de comida y compara mealSlots en igualdad',
      () async {
        final repo = FakeRecipeRepository();
        addTearDown(repo.dispose);
        final useCase = CreateRecipeUseCase(
          recipeRepository: repo,
          idGenerator: SequentialIdGenerator(),
          now: () => fixedTime,
        );

        final emptyResult = await useCase.execute(
          householdId: householdId,
          title: 'Sin franjas',
          mealSlots: const {},
          ingredients: const [
            RecipeIngredientInput(
              name: 'Arroz',
              unit: CanonicalUnit.grams,
              rawQuantity: '100',
            ),
          ],
        );
        expect(
          ((emptyResult as Failure<Recipe, AppFailure<RecipeFailure>>).error
                  as BusinessFailure<RecipeFailure>)
              .failure,
          isA<EmptyRecipeMealSlots>(),
        );

        final a =
            (Recipe.create(
                      id: const RecipeId('id-1'),
                      householdId: householdId,
                      title: 'Tortilla',
                      mealSlots: const {
                        MealSlotType.dinner,
                        MealSlotType.lunch,
                      },
                      ingredients: const [
                        RecipeIngredientInput(
                          name: 'Huevo',
                          unit: CanonicalUnit.units,
                          rawQuantity: '2',
                        ),
                      ],
                      ingredientIdBuilder: (i) => RecipeIngredientId('ing-$i'),
                      createdAt: fixedTime,
                    )
                    as Success<Recipe, RecipeFailure>)
                .value;
        final b =
            (Recipe.create(
                      id: const RecipeId('id-1'),
                      householdId: householdId,
                      title: 'Tortilla',
                      mealSlots: const {
                        MealSlotType.lunch,
                        MealSlotType.dinner,
                      },
                      ingredients: const [
                        RecipeIngredientInput(
                          name: 'Huevo',
                          unit: CanonicalUnit.units,
                          rawQuantity: '2',
                        ),
                      ],
                      ingredientIdBuilder: (i) => RecipeIngredientId('ing-$i'),
                      createdAt: fixedTime,
                    )
                    as Success<Recipe, RecipeFailure>)
                .value;
        final c =
            (Recipe.create(
                      id: const RecipeId('id-1'),
                      householdId: householdId,
                      title: 'Tortilla',
                      mealSlots: const {MealSlotType.breakfast},
                      ingredients: const [
                        RecipeIngredientInput(
                          name: 'Huevo',
                          unit: CanonicalUnit.units,
                          rawQuantity: '2',
                        ),
                      ],
                      ingredientIdBuilder: (i) => RecipeIngredientId('ing-$i'),
                      createdAt: fixedTime,
                    )
                    as Success<Recipe, RecipeFailure>)
                .value;
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
        expect(a, isNot(equals(c)));
      },
    );

    test('reporta el índice exacto en errores de ingrediente', () async {
      final repo = FakeRecipeRepository();
      addTearDown(repo.dispose);
      final useCase = CreateRecipeUseCase(
        recipeRepository: repo,
        idGenerator: SequentialIdGenerator(),
        now: () => fixedTime,
      );

      final result = await useCase.execute(
        householdId: householdId,
        title: 'Receta con error en fila 1',
        mealSlots: const {MealSlotType.lunch},
        ingredients: const [
          RecipeIngredientInput(
            name: 'Arroz',
            unit: CanonicalUnit.grams,
            rawQuantity: '300',
          ),
          RecipeIngredientInput(
            name: 'Pimienta',
            unit: CanonicalUnit.toTaste,
            rawQuantity: '2',
          ),
        ],
      );

      final failure =
          ((result as Failure<Recipe, AppFailure<RecipeFailure>>).error
                  as BusinessFailure<RecipeFailure>)
              .failure;
      expect(failure, isA<InvalidIngredientQuantity>());
      final invalid = failure as InvalidIngredientQuantity;
      expect(invalid.ingredientIndex, 1);
      expect(invalid.cause, isA<QuantityNotAllowedForToTaste>());
    });

    test(
      'bloquea edición y borrado cuando RecipeUsageQueryPort devuelve true',
      () async {
        final repo = FakeRecipeRepository();
        final usageQuery = FakeRecipeUsageQuery();
        final idGen = SequentialIdGenerator();
        addTearDown(repo.dispose);
        addTearDown(usageQuery.dispose);

        final createUseCase = CreateRecipeUseCase(
          recipeRepository: repo,
          idGenerator: idGen,
          now: () => fixedTime,
        );
        final updateUseCase = UpdateRecipeUseCase(
          recipeRepository: repo,
          recipeUsageQuery: usageQuery,
          idGenerator: idGen,
        );
        final deleteUseCase = DeleteRecipeUseCase(
          recipeRepository: repo,
          recipeUsageQuery: usageQuery,
        );

        final created =
            ((await createUseCase.execute(
                      householdId: householdId,
                      title: 'Lentejas',
                      mealSlots: const {MealSlotType.lunch},
                      ingredients: const [
                        RecipeIngredientInput(
                          name: 'Lentejas',
                          unit: CanonicalUnit.grams,
                          rawQuantity: '400',
                        ),
                      ],
                    ))
                    as Success<Recipe, AppFailure<RecipeFailure>>)
                .value;

        usageQuery.markInUse(householdId, created.id);

        final updateBlocked = await updateUseCase.execute(
          householdId: householdId,
          recipeId: created.id,
          title: 'Lentejas editadas',
          mealSlots: const {MealSlotType.lunch},
          ingredients: const [
            RecipeIngredientInput(
              name: 'Lentejas',
              unit: CanonicalUnit.grams,
              rawQuantity: '500',
            ),
          ],
        );
        expect(
          ((updateBlocked as Failure<Recipe, AppFailure<RecipeFailure>>).error
                  as BusinessFailure<RecipeFailure>)
              .failure,
          isA<RecipeInUseInActiveMenu>(),
        );

        final deleteBlocked = await deleteUseCase.execute(
          householdId: householdId,
          recipeId: created.id,
        );
        expect(
          ((deleteBlocked as Failure<Unit, AppFailure<RecipeFailure>>).error
                  as BusinessFailure<RecipeFailure>)
              .failure,
          isA<RecipeInUseInActiveMenu>(),
        );

        // Al desmarcarla, la edición preserva createdAt y funciona.
        usageQuery.markUnused(householdId, created.id);
        final updateOk = await updateUseCase.execute(
          householdId: householdId,
          recipeId: created.id,
          title: 'Lentejas caseras',
          mealSlots: const {MealSlotType.lunch, MealSlotType.dinner},
          instructions: 'Cocer a fuego lento.',
          ingredients: const [
            RecipeIngredientInput(
              name: 'Lentejas',
              unit: CanonicalUnit.grams,
              rawQuantity: '500',
            ),
          ],
        );
        final updated =
            (updateOk as Success<Recipe, AppFailure<RecipeFailure>>).value;
        expect(updated.title, 'Lentejas caseras');
        expect(updated.createdAt, created.createdAt);
      },
    );

    test(
      'UpdateRecipeUseCase devuelve RecipeNotFound y propaga fallos de infraestructura',
      () async {
        final repo = FakeRecipeRepository();
        final usageQuery = FakeRecipeUsageQuery();
        final idGen = SequentialIdGenerator();
        addTearDown(repo.dispose);
        addTearDown(usageQuery.dispose);

        final updateUseCase = UpdateRecipeUseCase(
          recipeRepository: repo,
          recipeUsageQuery: usageQuery,
          idGenerator: idGen,
        );
        final deleteUseCase = DeleteRecipeUseCase(
          recipeRepository: repo,
          recipeUsageQuery: usageQuery,
        );

        const missingId = RecipeId('00000000-0000-4000-8000-000000000777');
        final missingResult = await updateUseCase.execute(
          householdId: householdId,
          recipeId: missingId,
          title: 'Inexistente',
          mealSlots: const {MealSlotType.dinner},
          ingredients: const [
            RecipeIngredientInput(
              name: 'Agua',
              unit: CanonicalUnit.milliliters,
              rawQuantity: '100',
            ),
          ],
        );
        expect(
          ((missingResult as Failure<Recipe, AppFailure<RecipeFailure>>).error
                  as BusinessFailure<RecipeFailure>)
              .failure,
          isA<RecipeNotFound>(),
        );

        usageQuery.nextQueryFailure = const NetworkUnavailable();
        final updateInfraFail = await updateUseCase.execute(
          householdId: householdId,
          recipeId: missingId,
          title: 'Con corte',
          mealSlots: const {MealSlotType.dinner},
          ingredients: const [
            RecipeIngredientInput(
              name: 'Agua',
              unit: CanonicalUnit.milliliters,
              rawQuantity: '100',
            ),
          ],
        );
        expect(
          ((updateInfraFail as Failure<Recipe, AppFailure<RecipeFailure>>).error
                  as InfraFailure<RecipeFailure>)
              .failure,
          isA<NetworkUnavailable>(),
        );

        final deleteInfraFail = await deleteUseCase.execute(
          householdId: householdId,
          recipeId: missingId,
        );
        expect(
          ((deleteInfraFail as Failure<Unit, AppFailure<RecipeFailure>>).error
                  as InfraFailure<RecipeFailure>)
              .failure,
          isA<NetworkUnavailable>(),
        );
      },
    );
  });
}
