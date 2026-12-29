import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/create_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/delete_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/update_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

import '../helpers/fakes/fake_recipe_repository.dart';
import '../helpers/fakes/fake_recipe_usage_query.dart';
import '../helpers/fakes/sequential_id_generator.dart';
import '../helpers/gherkin_runner.dart';

const HouseholdId _defaultHouseholdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);

List<RecipeIngredientInput> _parseIngredientsTable(GherkinDataTable? table) {
  if (table == null) return const [];
  return table.rows.map((row) {
    final unitCode = row['unidad']!;
    final unit = CanonicalUnit.fromDbCode(unitCode);
    if (unit == null) {
      throw FormatException('Unidad canónica desconocida en tabla: $unitCode');
    }
    final rawQty = row['cantidad'];
    return RecipeIngredientInput(
      name: row['nombre']!,
      unit: unit,
      rawQuantity: (rawQty == null || rawQty.isEmpty) ? null : rawQty,
    );
  }).toList();
}

RecipeFailure _extractRecipeFailure(ScenarioContext ctx) {
  final result = ctx.read<Result<Recipe, AppFailure<RecipeFailure>>>(
    'lastResult',
  );
  expect(result, isA<Failure<Recipe, AppFailure<RecipeFailure>>>());
  final appFailure =
      (result as Failure<Recipe, AppFailure<RecipeFailure>>).error;
  expect(appFailure, isA<BusinessFailure<RecipeFailure>>());
  return (appFailure as BusinessFailure<RecipeFailure>).failure;
}

Future<Recipe> _findRecipeByTitle(ScenarioContext ctx, String title) async {
  final repo = ctx.read<FakeRecipeRepository>('recipeRepo');
  final result = await repo.getRecipes(_defaultHouseholdId);
  expect(result, isA<Success<List<Recipe>, InfrastructureFailure>>());
  final recipes =
      (result as Success<List<Recipe>, InfrastructureFailure>).value;
  return recipes.firstWhere((r) => r.title == title);
}

void registerRecipesSteps(StepRegistry registry) {
  registry
    ..dado(r'^un catálogo de recetas vacío para el hogar$', (ctx, _, _) {
      final repo = FakeRecipeRepository();
      final usageQuery = FakeRecipeUsageQuery();
      final idGen = SequentialIdGenerator();
      addTearDown(repo.dispose);
      addTearDown(usageQuery.dispose);

      ctx.write('recipeRepo', repo);
      ctx.write('recipeUsageQuery', usageQuery);
      ctx.write('idGenerator', idGen);
      ctx.write(
        'createRecipe',
        CreateRecipeUseCase(
          recipeRepository: repo,
          idGenerator: idGen,
          now: () => DateTime.utc(2026, 12, 29, 10),
        ),
      );
      ctx.write(
        'updateRecipe',
        UpdateRecipeUseCase(
          recipeRepository: repo,
          recipeUsageQuery: usageQuery,
          idGenerator: idGen,
        ),
      );
      ctx.write(
        'deleteRecipe',
        DeleteRecipeUseCase(
          recipeRepository: repo,
          recipeUsageQuery: usageQuery,
        ),
      );
    })
    ..dado(r'^que existe la receta libre "([^"]+)" en el catálogo$', (
      ctx,
      match,
      _,
    ) async {
      final createRecipe = ctx.read<CreateRecipeUseCase>('createRecipe');
      final result = await createRecipe.execute(
        householdId: _defaultHouseholdId,
        title: match.group(1)!,
        instructions: 'Instrucción inicial.',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Tomate',
            unit: CanonicalUnit.units,
            rawQuantity: '2',
          ),
        ],
      );
      expect(result, isA<Success<Recipe, AppFailure<RecipeFailure>>>());
      ctx.write('lastResult', result);
    })
    ..cuando(
      r'^el usuario crea la receta "([^"]+)" con instrucciones "([^"]*)" y los ingredientes:$',
      (ctx, match, table) async {
        final createRecipe = ctx.read<CreateRecipeUseCase>('createRecipe');
        final result = await createRecipe.execute(
          householdId: _defaultHouseholdId,
          title: match.group(1)!,
          instructions: match.group(2)!,
          ingredients: _parseIngredientsTable(table),
        );
        ctx.write('lastResult', result);
      },
    )
    ..cuando(
      r'^el usuario crea la receta "([^"]+)" sin instrucciones y con los ingredientes:$',
      (ctx, match, table) async {
        final createRecipe = ctx.read<CreateRecipeUseCase>('createRecipe');
        final result = await createRecipe.execute(
          householdId: _defaultHouseholdId,
          title: match.group(1)!,
          ingredients: _parseIngredientsTable(table),
        );
        ctx.write('lastResult', result);
      },
    )
    ..cuando(
      r'^el usuario intenta crear la receta "([^"]*)" con los ingredientes:$',
      (ctx, match, table) async {
        final createRecipe = ctx.read<CreateRecipeUseCase>('createRecipe');
        final result = await createRecipe.execute(
          householdId: _defaultHouseholdId,
          title: match.group(1)!,
          ingredients: _parseIngredientsTable(table),
        );
        ctx.write('lastResult', result);
      },
    )
    ..cuando(
      r'^el usuario intenta crear la receta "([^"]*)" sin ingredientes$',
      (ctx, match, _) async {
        final createRecipe = ctx.read<CreateRecipeUseCase>('createRecipe');
        final result = await createRecipe.execute(
          householdId: _defaultHouseholdId,
          title: match.group(1)!,
          ingredients: const [],
        );
        ctx.write('lastResult', result);
      },
    )
    ..cuando(
      r'^el usuario actualiza la receta "([^"]+)" con título "([^"]+)", instrucciones "([^"]*)" y los ingredientes:$',
      (ctx, match, table) async {
        final existing = await _findRecipeByTitle(ctx, match.group(1)!);
        final updateRecipe = ctx.read<UpdateRecipeUseCase>('updateRecipe');
        final result = await updateRecipe.execute(
          householdId: _defaultHouseholdId,
          recipeId: existing.id,
          title: match.group(2)!,
          instructions: match.group(3)!,
          ingredients: _parseIngredientsTable(table),
        );
        ctx.write('lastResult', result);
      },
    )
    ..cuando(r'^el usuario elimina la receta "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final existing = await _findRecipeByTitle(ctx, match.group(1)!);
      final deleteRecipe = ctx.read<DeleteRecipeUseCase>('deleteRecipe');
      final result = await deleteRecipe.execute(
        householdId: _defaultHouseholdId,
        recipeId: existing.id,
      );
      expect(result, isA<Success<Unit, AppFailure<RecipeFailure>>>());
    })
    ..entonces(
      r'^la receta "([^"]+)" queda guardada en el catálogo compartido$',
      (ctx, match, _) async {
        final repo = ctx.read<FakeRecipeRepository>('recipeRepo');
        final result = await repo.getRecipes(_defaultHouseholdId);
        expect(result, isA<Success<List<Recipe>, InfrastructureFailure>>());
        final recipes =
            (result as Success<List<Recipe>, InfrastructureFailure>).value;
        expect(recipes.any((r) => r.title == match.group(1)!), isTrue);
      },
    )
    ..entonces(r'^la receta guardada "([^"]+)" tiene (\d+) ingredientes$', (
      ctx,
      match,
      _,
    ) async {
      final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
      expect(recipe.ingredients.length, int.parse(match.group(2)!));
    })
    ..entonces(r'^la receta "([^"]+)" tiene instrucciones "([^"]*)"$', (
      ctx,
      match,
      _,
    ) async {
      final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
      expect(recipe.instructions, match.group(2)!);
    })
    ..entonces(r'^el guardado es rechazado por título vacío$', (ctx, _, _) {
      expect(_extractRecipeFailure(ctx), isA<EmptyRecipeTitle>());
    })
    ..entonces(r'^el guardado es rechazado por lista de ingredientes vacía$', (
      ctx,
      _,
      _,
    ) {
      expect(_extractRecipeFailure(ctx), isA<EmptyRecipeIngredients>());
    })
    ..entonces(
      r'^el guardado es rechazado por nombre de ingrediente vacío en el índice (\d+)$',
      (ctx, match, _) {
        final failure = _extractRecipeFailure(ctx);
        expect(failure, isA<EmptyIngredientName>());
        expect(
          (failure as EmptyIngredientName).ingredientIndex,
          int.parse(match.group(1)!),
        );
      },
    )
    ..entonces(
      r'^el guardado es rechazado por formato de cantidad inválido en el índice (\d+)$',
      (ctx, match, _) {
        final failure = _extractRecipeFailure(ctx);
        expect(failure, isA<InvalidIngredientQuantity>());
        final invalid = failure as InvalidIngredientQuantity;
        expect(invalid.ingredientIndex, int.parse(match.group(1)!));
        expect(invalid.cause, isA<InvalidQuantityFormat>());
      },
    )
    ..entonces(
      r'^el guardado es rechazado por cantidad no positiva en el índice (\d+)$',
      (ctx, match, _) {
        final failure = _extractRecipeFailure(ctx);
        expect(failure, isA<InvalidIngredientQuantity>());
        final invalid = failure as InvalidIngredientQuantity;
        expect(invalid.ingredientIndex, int.parse(match.group(1)!));
        expect(invalid.cause, isA<NonPositiveQuantity>());
      },
    )
    ..entonces(
      r'^el guardado es rechazado por cantidad no permitida en al gusto en el índice (\d+)$',
      (ctx, match, _) {
        final failure = _extractRecipeFailure(ctx);
        expect(failure, isA<InvalidIngredientQuantity>());
        final invalid = failure as InvalidIngredientQuantity;
        expect(invalid.ingredientIndex, int.parse(match.group(1)!));
        expect(invalid.cause, isA<QuantityNotAllowedForToTaste>());
      },
    )
    ..entonces(
      r'^el ingrediente "([^"]+)" de la receta "([^"]+)" no tiene cantidad numérica$',
      (ctx, match, _) async {
        final recipe = await _findRecipeByTitle(ctx, match.group(2)!);
        final ingredient = recipe.ingredients.firstWhere(
          (i) => i.name == match.group(1)!,
        );
        expect(ingredient.unit, CanonicalUnit.toTaste);
        expect(ingredient.quantity, isNull);
      },
    )
    ..entonces(r'^la receta "([^"]+)" ya no existe en el catálogo$', (
      ctx,
      match,
      _,
    ) async {
      final repo = ctx.read<FakeRecipeRepository>('recipeRepo');
      final result = await repo.getRecipes(_defaultHouseholdId);
      expect(result, isA<Success<List<Recipe>, InfrastructureFailure>>());
      final recipes =
          (result as Success<List<Recipe>, InfrastructureFailure>).value;
      expect(recipes.any((r) => r.title == match.group(1)!), isFalse);
    });
}
