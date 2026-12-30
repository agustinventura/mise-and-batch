import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/recipes/application/create_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/delete_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/application/update_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/application/assign_dish_to_slot_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/application/remove_dish_assignment_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/application/weekly_menu_recipe_usage_query.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

import '../helpers/fakes/fake_household_repository.dart';
import '../helpers/fakes/fake_recipe_repository.dart';
import '../helpers/fakes/fake_weekly_menu_repository.dart';
import '../helpers/fakes/sequential_id_generator.dart';
import '../helpers/gherkin_runner.dart';

const HouseholdId _defaultHouseholdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);
const MemberId _memberAId = MemberId('22222222-2222-4222-8222-222222222221');
const MemberId _memberBId = MemberId('22222222-2222-4222-8222-222222222222');

DayOfWeek _parseDay(String raw) {
  return switch (raw.trim().toLowerCase()) {
    'lunes' => DayOfWeek.monday,
    'martes' => DayOfWeek.tuesday,
    'miércoles' || 'miercoles' => DayOfWeek.wednesday,
    'jueves' => DayOfWeek.thursday,
    'viernes' => DayOfWeek.friday,
    'sábado' || 'sabado' => DayOfWeek.saturday,
    'domingo' => DayOfWeek.sunday,
    _ => throw FormatException('Día desconocido en paso Gherkin: $raw'),
  };
}

MealSlot _parseSlot(String dayRaw, String slotTypeRaw) {
  final day = _parseDay(dayRaw);
  final slotType = MealSlotType.fromDbCode(slotTypeRaw.trim().toLowerCase());
  if (slotType == null) {
    throw FormatException('Franja desconocida en paso Gherkin: $slotTypeRaw');
  }
  return MealSlot(day, slotType);
}

Multiplier _parseMultiplier(String raw) {
  final multiplier = Multiplier.fromDbValue(raw.replaceAll(',', '.'));
  if (multiplier == null) {
    throw FormatException('Multiplicador desconocido en paso Gherkin: $raw');
  }
  return multiplier;
}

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

Future<Recipe> _findRecipeByTitle(ScenarioContext ctx, String title) async {
  final repo = ctx.read<FakeRecipeRepository>('recipeRepo');
  final result = await repo.getRecipes(_defaultHouseholdId);
  expect(result, isA<Success<List<Recipe>, InfrastructureFailure>>());
  final recipes =
      (result as Success<List<Recipe>, InfrastructureFailure>).value;
  return recipes.firstWhere((r) => r.title == title);
}

Future<ActiveWeeklyMenu> _getActiveMenu(ScenarioContext ctx) async {
  final repo = ctx.read<FakeWeeklyMenuRepository>('weeklyMenuRepo');
  final result = await repo.getActiveMenu(_defaultHouseholdId);
  expect(result, isA<Success<ActiveWeeklyMenu, InfrastructureFailure>>());
  return (result as Success<ActiveWeeklyMenu, InfrastructureFailure>).value;
}

Set<MemberId> _resolveMembers(Household household, String rawNames) {
  final requested =
      rawNames
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
  return requested.map((name) {
    return household.members
        .firstWhere((member) => member.displayName == name)
        .id;
  }).toSet();
}

/// Pasos de bloqueo de recetas por menú activo para `CU-03.3`.
///
/// Se registra junto con `registerRecipesSteps` en el runner de `cu03`.
void registerWeeklyMenuRecipeBlockingSteps(StepRegistry registry) {
  registry
    ..dado(
      r'^la receta "([^"]+)" está asignada al hueco "([^"]+)" "([^"]+)"$',
      (ctx, match, _) async {
        final recipeRepo = ctx.read<FakeRecipeRepository>('recipeRepo');
        final idGen = ctx.read<SequentialIdGenerator>('idGenerator');
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);

        final weeklyMenuRepo = FakeWeeklyMenuRepository();
        addTearDown(weeklyMenuRepo.dispose);

        final assignmentResult = DishAssignment.create(
          id: AssignmentId(idGen.generateUuid()),
          householdId: _defaultHouseholdId,
          slot: slot,
          recipeId: recipe.id,
          multiplier: Multiplier.single,
          assignedMemberIds: const {_memberAId, _memberBId},
          createdAt: DateTime.utc(2026, 12, 30, 12),
        );
        expect(
          assignmentResult,
          isA<Success<DishAssignment, WeeklyMenuFailure>>(),
        );
        final assignment =
            (assignmentResult as Success<DishAssignment, WeeklyMenuFailure>)
                .value;
        expect(
          await weeklyMenuRepo.addDishAssignment(assignment),
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );

        final usageQuery = WeeklyMenuRecipeUsageQuery(
          weeklyMenuRepository: weeklyMenuRepo,
        );
        ctx.write('weeklyMenuRepo', weeklyMenuRepo);
        ctx.write(
          'updateRecipe',
          UpdateRecipeUseCase(
            recipeRepository: recipeRepo,
            recipeUsageQuery: usageQuery,
            idGenerator: idGen,
          ),
        );
        ctx.write(
          'deleteRecipe',
          DeleteRecipeUseCase(
            recipeRepository: recipeRepo,
            recipeUsageQuery: usageQuery,
          ),
        );
      },
    )
    ..cuando(r'^el usuario intenta editar la receta "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
      final updateRecipe = ctx.read<UpdateRecipeUseCase>('updateRecipe');
      final result = await updateRecipe.execute(
        householdId: _defaultHouseholdId,
        recipeId: recipe.id,
        title: '${recipe.title} modificada',
        mealSlots: recipe.mealSlots,
        instructions: recipe.instructions,
        ingredients: const [
          RecipeIngredientInput(
            name: 'Lentejas',
            unit: CanonicalUnit.grams,
            rawQuantity: '500',
          ),
        ],
      );
      ctx.write('lastUpdateResult', result);
    })
    ..cuando(r'^el usuario intenta eliminar la receta "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
      final deleteRecipe = ctx.read<DeleteRecipeUseCase>('deleteRecipe');
      final result = await deleteRecipe.execute(
        householdId: _defaultHouseholdId,
        recipeId: recipe.id,
      );
      ctx.write('lastDeleteResult', result);
    })
    ..entonces(
      r'^la edición es rechazada porque la receta está en uso en el menú activo$',
      (ctx, _, _) {
        final result = ctx.read<Result<Recipe, AppFailure<RecipeFailure>>>(
          'lastUpdateResult',
        );
        expect(result, isA<Failure<Recipe, AppFailure<RecipeFailure>>>());
        final error =
            (result as Failure<Recipe, AppFailure<RecipeFailure>>).error;
        expect(error, isA<BusinessFailure<RecipeFailure>>());
        expect(
          (error as BusinessFailure<RecipeFailure>).failure,
          isA<RecipeInUseInActiveMenu>(),
        );
      },
    )
    ..entonces(
      r'^el borrado es rechazado porque la receta está en uso en el menú activo$',
      (ctx, _, _) {
        final result = ctx.read<Result<Unit, AppFailure<RecipeFailure>>>(
          'lastDeleteResult',
        );
        expect(result, isA<Failure<Unit, AppFailure<RecipeFailure>>>());
        final error =
            (result as Failure<Unit, AppFailure<RecipeFailure>>).error;
        expect(error, isA<BusinessFailure<RecipeFailure>>());
        expect(
          (error as BusinessFailure<RecipeFailure>).failure,
          isA<RecipeInUseInActiveMenu>(),
        );
      },
    );
}

/// Pasos completos de `CU-04` y `CU-05`.
void registerWeeklyMenuSteps(StepRegistry registry) {
  registry
    ..dado(
      r'^un hogar con los miembros "([^"]+)" y "([^"]+)" y menú semanal vacío$',
      (ctx, match, _) {
        final household = Household(
          id: _defaultHouseholdId,
          name: 'Casa Local',
          members: [
            Member(
              id: _memberAId,
              householdId: _defaultHouseholdId,
              displayName: match.group(1)!,
            ),
            Member(
              id: _memberBId,
              householdId: _defaultHouseholdId,
              displayName: match.group(2)!,
            ),
          ],
        );

        final householdRepo = FakeHouseholdRepository(
          initialHouseholds: [household],
        );
        final recipeRepo = FakeRecipeRepository();
        final weeklyMenuRepo = FakeWeeklyMenuRepository();
        final usageQuery = WeeklyMenuRecipeUsageQuery(
          weeklyMenuRepository: weeklyMenuRepo,
        );
        final idGen = SequentialIdGenerator();
        var tick = 0;
        DateTime nextNow() => DateTime.utc(2026, 12, 30, 10, tick++);

        addTearDown(householdRepo.dispose);
        addTearDown(recipeRepo.dispose);
        addTearDown(weeklyMenuRepo.dispose);

        ctx.write('household', household);
        ctx.write('householdRepo', householdRepo);
        ctx.write('recipeRepo', recipeRepo);
        ctx.write('weeklyMenuRepo', weeklyMenuRepo);
        ctx.write('usageQuery', usageQuery);
        ctx.write('idGenerator', idGen);
        ctx.write(
          'createRecipe',
          CreateRecipeUseCase(
            recipeRepository: recipeRepo,
            idGenerator: idGen,
            now: nextNow,
          ),
        );
        ctx.write(
          'updateRecipe',
          UpdateRecipeUseCase(
            recipeRepository: recipeRepo,
            recipeUsageQuery: usageQuery,
            idGenerator: idGen,
          ),
        );
        ctx.write(
          'deleteRecipe',
          DeleteRecipeUseCase(
            recipeRepository: recipeRepo,
            recipeUsageQuery: usageQuery,
          ),
        );
        ctx.write(
          'assignDish',
          AssignDishToSlotUseCase(
            weeklyMenuRepository: weeklyMenuRepo,
            householdRepository: householdRepo,
            recipeRepository: recipeRepo,
            idGenerator: idGen,
            now: nextNow,
          ),
        );
        ctx.write(
          'removeDish',
          RemoveDishAssignmentUseCase(weeklyMenuRepository: weeklyMenuRepo),
        );
      },
    )
    ..dado(
      r'^(?:que )?en el catálogo del menú existe la receta "([^"]+)" con los ingredientes:$',
      (ctx, match, table) async {
        final createRecipe = ctx.read<CreateRecipeUseCase>('createRecipe');
        final result = await createRecipe.execute(
          householdId: _defaultHouseholdId,
          title: match.group(1)!,
          mealSlots: const {MealSlotType.lunch},
          ingredients: _parseIngredientsTable(table),
        );
        expect(result, isA<Success<Recipe, AppFailure<RecipeFailure>>>());
      },
    )
    ..cuando(
      r'^el usuario asigna "([^"]+)" al hueco "([^"]+)" "([^"]+)" con multiplicador "([^"]+)" para todos los miembros$',
      (ctx, match, _) async {
        final household = ctx.read<Household>('household');
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final multiplier = _parseMultiplier(match.group(4)!);
        final assignDish = ctx.read<AssignDishToSlotUseCase>('assignDish');

        final result = await assignDish.execute(
          householdId: _defaultHouseholdId,
          slot: slot,
          recipeId: recipe.id,
          multiplier: multiplier,
          assignedMemberIds: household.members.map((m) => m.id).toSet(),
        );
        expect(
          result,
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );
      },
    )
    ..cuando(
      r'^el usuario asigna "([^"]+)" al hueco "([^"]+)" "([^"]+)" con multiplicador "([^"]+)" para los miembros "([^"]+)"$',
      (ctx, match, _) async {
        final household = ctx.read<Household>('household');
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final multiplier = _parseMultiplier(match.group(4)!);
        final memberIds = _resolveMembers(household, match.group(5)!);
        final assignDish = ctx.read<AssignDishToSlotUseCase>('assignDish');

        final result = await assignDish.execute(
          householdId: _defaultHouseholdId,
          slot: slot,
          recipeId: recipe.id,
          multiplier: multiplier,
          assignedMemberIds: memberIds,
        );
        expect(
          result,
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );
      },
    )
    ..cuando(
      r'^el usuario retira el plato "([^"]+)" del hueco "([^"]+)" "([^"]+)"$',
      (ctx, match, _) async {
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final menu = await _getActiveMenu(ctx);
        final assignment = menu
            .assignmentsFor(slot)
            .firstWhere((a) => a.recipeId == recipe.id);

        final removeDish = ctx.read<RemoveDishAssignmentUseCase>('removeDish');
        final result = await removeDish.execute(
          householdId: _defaultHouseholdId,
          assignmentId: assignment.id,
        );
        expect(result, isA<Success<Unit, AppFailure<WeeklyMenuFailure>>>());
      },
    )
    ..entonces(r'^el hueco "([^"]+)" "([^"]+)" contiene (\d+) platos?$', (
      ctx,
      match,
      _,
    ) async {
      final slot = _parseSlot(match.group(1)!, match.group(2)!);
      final expectedCount = int.parse(match.group(3)!);
      final menu = await _getActiveMenu(ctx);
      expect(menu.assignmentsFor(slot).length, expectedCount);
    })
    ..entonces(
      r'^el plato "([^"]+)" en "([^"]+)" "([^"]+)" tiene multiplicador "([^"]+)" y es compartido por todos los miembros$',
      (ctx, match, _) async {
        final household = ctx.read<Household>('household');
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final expectedMultiplier = _parseMultiplier(match.group(4)!);
        final menu = await _getActiveMenu(ctx);
        final assignment = menu
            .assignmentsFor(slot)
            .firstWhere((a) => a.recipeId == recipe.id);

        expect(assignment.multiplier, expectedMultiplier);
        expect(menu.isSharedByAll(assignment, household), isTrue);
      },
    )
    ..entonces(
      r'^el plato "([^"]+)" en "([^"]+)" "([^"]+)" tiene multiplicador "([^"]+)" y los miembros "([^"]+)"$',
      (ctx, match, _) async {
        final household = ctx.read<Household>('household');
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final expectedMultiplier = _parseMultiplier(match.group(4)!);
        final expectedMembers = _resolveMembers(household, match.group(5)!);
        final menu = await _getActiveMenu(ctx);
        final assignment = menu
            .assignmentsFor(slot)
            .firstWhere((a) => a.recipeId == recipe.id);

        expect(assignment.multiplier, expectedMultiplier);
        expect(assignment.assignedMemberIds, expectedMembers);
        expect(menu.isSharedByAll(assignment, household), isFalse);
      },
    )
    ..entonces(
      r'^al escalar "([^"]+)" con el plato de "([^"]+)" "([^"]+)" el ingrediente "([^"]+)" resulta en "([^"]+)" y "([^"]+)" no tiene cantidad numérica$',
      (ctx, match, _) async {
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final menu = await _getActiveMenu(ctx);
        final assignment = menu
            .assignmentsFor(slot)
            .firstWhere((a) => a.recipeId == recipe.id);

        final numericIngredient = recipe.ingredients.firstWhere(
          (i) => i.name == match.group(4)!,
        );
        final scaledNumeric = assignment.multiplier.scaleIngredientQuantity(
          unit: numericIngredient.unit,
          quantity: numericIngredient.quantity,
        );
        expect(scaledNumeric, isNotNull);
        expect(scaledNumeric!.formatClean(), match.group(5)!);

        final toTasteIngredient = recipe.ingredients.firstWhere(
          (i) => i.name == match.group(6)!,
        );
        final scaledToTaste = assignment.multiplier.scaleIngredientQuantity(
          unit: toTasteIngredient.unit,
          quantity: toTasteIngredient.quantity,
        );
        expect(scaledToTaste, isNull);
      },
    )
    ..entonces(
      r'^el plato "([^"]+)" permanece en el hueco "([^"]+)" "([^"]+)"$',
      (ctx, match, _) async {
        final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final menu = await _getActiveMenu(ctx);
        expect(
          menu.assignmentsFor(slot).any((a) => a.recipeId == recipe.id),
          isTrue,
        );
      },
    )
    ..entonces(
      r'^la receta "([^"]+)" sigue disponible en el catálogo del menú$',
      (ctx, match, _) async {
        final recipeRepo = ctx.read<FakeRecipeRepository>('recipeRepo');
        final result = await recipeRepo.getRecipes(_defaultHouseholdId);
        final recipes =
            (result as Success<List<Recipe>, InfrastructureFailure>).value;
        expect(recipes.any((r) => r.title == match.group(1)!), isTrue);
      },
    )
    ..entonces(r'^la receta "([^"]+)" ya no está en uso en el menú activo$', (
      ctx,
      match,
      _,
    ) async {
      final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
      final usageQuery = ctx.read<WeeklyMenuRecipeUsageQuery>('usageQuery');
      final result = await usageQuery.isRecipeInActiveMenu(
        householdId: _defaultHouseholdId,
        recipeId: recipe.id,
      );
      expect(result, isA<Success<bool, InfrastructureFailure>>());
      expect((result as Success<bool, InfrastructureFailure>).value, isFalse);
    })
    ..entonces(r'^la receta "([^"]+)" vuelve a poder editarse y eliminarse$', (
      ctx,
      match,
      _,
    ) async {
      final recipe = await _findRecipeByTitle(ctx, match.group(1)!);
      final updateRecipe = ctx.read<UpdateRecipeUseCase>('updateRecipe');
      final deleteRecipe = ctx.read<DeleteRecipeUseCase>('deleteRecipe');

      final updatedTitle = '${recipe.title} editada';
      final updateResult = await updateRecipe.execute(
        householdId: _defaultHouseholdId,
        recipeId: recipe.id,
        title: updatedTitle,
        mealSlots: recipe.mealSlots,
        instructions: 'Actualizada tras liberar.',
        ingredients: const [
          RecipeIngredientInput(
            name: 'Lentejas',
            unit: CanonicalUnit.grams,
            rawQuantity: '450',
          ),
        ],
      );
      expect(updateResult, isA<Success<Recipe, AppFailure<RecipeFailure>>>());

      final deleteResult = await deleteRecipe.execute(
        householdId: _defaultHouseholdId,
        recipeId: recipe.id,
      );
      expect(deleteResult, isA<Success<Unit, AppFailure<RecipeFailure>>>());
    });
}
