import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/recipes/application/create_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/add_free_shopping_item_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/adjust_pending_menu_item_quantity_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/delete_free_shopping_item_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/generate_shopping_list_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/start_new_weekly_menu_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/toggle_shopping_item_purchased_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/weekly_menu/application/assign_dish_to_slot_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/application/remove_dish_assignment_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';

import '../helpers/fakes/fake_household_repository.dart';
import '../helpers/fakes/fake_recipe_repository.dart';
import '../helpers/fakes/fake_shopping_list_repository.dart';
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

CanonicalUnit _parseUnit(String raw) {
  final unit = CanonicalUnit.fromDbCode(raw.trim());
  if (unit == null) {
    throw FormatException('Unidad canónica desconocida en paso Gherkin: $raw');
  }
  return unit;
}

List<RecipeIngredientInput> _parseIngredientsTable(GherkinDataTable? table) {
  if (table == null) return const [];
  return table.rows.map((row) {
    final unit = _parseUnit(row['unidad']!);
    final rawQty = row['cantidad'];
    return RecipeIngredientInput(
      name: row['nombre']!,
      unit: unit,
      rawQuantity: (rawQty == null || rawQty.isEmpty) ? null : rawQty,
    );
  }).toList();
}

Future<Recipe> _findRecipe(ScenarioContext ctx, String title) async {
  final repo = ctx.read<FakeRecipeRepository>('recipeRepo');
  final result = await repo.getRecipes(_defaultHouseholdId);
  return (result as Success<List<Recipe>, InfrastructureFailure>).value
      .firstWhere((recipe) => recipe.title == title);
}

Future<ShoppingList> _getList(ScenarioContext ctx) async {
  final repo = ctx.read<FakeShoppingListRepository>('shoppingListRepo');
  final result = await repo.getShoppingList(_defaultHouseholdId);
  return (result as Success<ShoppingList, InfrastructureFailure>).value;
}

Future<ActiveWeeklyMenu> _getMenu(ScenarioContext ctx) async {
  final repo = ctx.read<FakeWeeklyMenuRepository>('weeklyMenuRepo');
  final result = await repo.getActiveMenu(_defaultHouseholdId);
  return (result as Success<ActiveWeeklyMenu, InfrastructureFailure>).value;
}

void registerShoppingListSteps(StepRegistry registry) {
  registry
    ..dado(r'^un hogar de compras con menú semanal y lista vacía$', (
      ctx,
      _,
      _,
    ) {
      final household = Household(
        id: _defaultHouseholdId,
        name: 'Casa Local',
        members: [
          Member(
            id: _memberAId,
            householdId: _defaultHouseholdId,
            displayName: 'Agustín',
          ),
          Member(
            id: _memberBId,
            householdId: _defaultHouseholdId,
            displayName: 'María',
          ),
        ],
      );

      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [household],
      );
      final recipeRepo = FakeRecipeRepository();
      final weeklyMenuRepo = FakeWeeklyMenuRepository();
      final shoppingListRepo = FakeShoppingListRepository(
        onResetActiveMenu: weeklyMenuRepo.clearHouseholdMenu,
      );
      final idGen = SequentialIdGenerator();
      var tick = 0;
      DateTime nextNow() => DateTime.utc(2026, 12, 31, 10, tick++);

      addTearDown(householdRepo.dispose);
      addTearDown(recipeRepo.dispose);
      addTearDown(weeklyMenuRepo.dispose);
      addTearDown(shoppingListRepo.dispose);

      ctx.write('household', household);
      ctx.write('householdRepo', householdRepo);
      ctx.write('recipeRepo', recipeRepo);
      ctx.write('weeklyMenuRepo', weeklyMenuRepo);
      ctx.write('shoppingListRepo', shoppingListRepo);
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
      ctx.write(
        'generateList',
        GenerateShoppingListUseCase(
          weeklyMenuRepository: weeklyMenuRepo,
          recipeRepository: recipeRepo,
          shoppingListRepository: shoppingListRepo,
          idGenerator: idGen,
          now: nextNow,
        ),
      );
      ctx.write(
        'addFreeItem',
        AddFreeShoppingItemUseCase(
          shoppingListRepository: shoppingListRepo,
          idGenerator: idGen,
          now: nextNow,
        ),
      );
      ctx.write(
        'deleteFreeItem',
        DeleteFreeShoppingItemUseCase(shoppingListRepository: shoppingListRepo),
      );
      ctx.write(
        'togglePurchased',
        ToggleShoppingItemPurchasedUseCase(
          shoppingListRepository: shoppingListRepo,
        ),
      );
      ctx.write(
        'adjustQuantity',
        AdjustPendingMenuItemQuantityUseCase(
          shoppingListRepository: shoppingListRepo,
        ),
      );
      ctx.write(
        'startNewMenu',
        StartNewWeeklyMenuUseCase(shoppingListRepository: shoppingListRepo),
      );
    })
    ..dado(
      r'^(?:que )?en el catálogo existe la receta "([^"]+)" con ingredientes:$',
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
    ..dado(
      r'^se asigna "([^"]+)" a "([^"]+)" "([^"]+)" con multiplicador "([^"]+)"$',
      (ctx, match, _) async {
        final recipe = await _findRecipe(ctx, match.group(1)!);
        final slot = _parseSlot(match.group(2)!, match.group(3)!);
        final multiplier = _parseMultiplier(match.group(4)!);
        final assignDish = ctx.read<AssignDishToSlotUseCase>('assignDish');
        final result = await assignDish.execute(
          householdId: _defaultHouseholdId,
          slot: slot,
          recipeId: recipe.id,
          multiplier: multiplier,
          assignedMemberIds: const {_memberAId, _memberBId},
        );
        expect(
          result,
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );
      },
    )
    ..cuando(r'^se retira "([^"]+)" del hueco "([^"]+)" "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final recipe = await _findRecipe(ctx, match.group(1)!);
      final slot = _parseSlot(match.group(2)!, match.group(3)!);
      final menu = await _getMenu(ctx);
      final assignment = menu
          .assignmentsFor(slot)
          .firstWhere((a) => a.recipeId == recipe.id);
      final removeDish = ctx.read<RemoveDishAssignmentUseCase>('removeDish');
      final result = await removeDish.execute(
        householdId: _defaultHouseholdId,
        assignmentId: assignment.id,
      );
      expect(result, isA<Success<Unit, AppFailure<WeeklyMenuFailure>>>());
    })
    ..cuando(r'^el usuario genera la lista de la compra$', (ctx, _, _) async {
      final generate = ctx.read<GenerateShoppingListUseCase>('generateList');
      final result = await generate.execute(_defaultHouseholdId);
      expect(result, isA<Success<Unit, InfrastructureFailure>>());
    })
    ..cuando(r'^(?:que )?el usuario añade el ítem libre "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final addFree = ctx.read<AddFreeShoppingItemUseCase>('addFreeItem');
      final result = await addFree.execute(
        householdId: _defaultHouseholdId,
        rawText: match.group(1)!,
      );
      expect(
        result,
        isA<Success<FreeShoppingItem, AppFailure<ShoppingListFailure>>>(),
      );
    })
    ..cuando(r'^el usuario elimina el ítem libre "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      final item = list.freeItems.firstWhere(
        (i) => i.displayName == match.group(1)!,
      );
      final deleteFree = ctx.read<DeleteFreeShoppingItemUseCase>(
        'deleteFreeItem',
      );
      final result = await deleteFree.execute(
        householdId: _defaultHouseholdId,
        itemId: item.id,
      );
      expect(result, isA<Success<Unit, AppFailure<ShoppingListFailure>>>());
    })
    ..cuando(r'^el usuario marca el ítem "([^"]+)" como comprado$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      final item = list.items.firstWhere(
        (i) => i.displayName == match.group(1)!,
      );
      final toggle = ctx.read<ToggleShoppingItemPurchasedUseCase>(
        'togglePurchased',
      );
      final result = await toggle.execute(
        householdId: _defaultHouseholdId,
        itemId: item.id,
        isPurchased: true,
      );
      expect(result, isA<Success<Unit, AppFailure<ShoppingListFailure>>>());
    })
    ..cuando(r'^el usuario desmarca el ítem "([^"]+)" como pendiente$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      final item = list.items.firstWhere(
        (i) => i.displayName == match.group(1)!,
      );
      final toggle = ctx.read<ToggleShoppingItemPurchasedUseCase>(
        'togglePurchased',
      );
      final result = await toggle.execute(
        householdId: _defaultHouseholdId,
        itemId: item.id,
        isPurchased: false,
      );
      expect(result, isA<Success<Unit, AppFailure<ShoppingListFailure>>>());
    })
    ..cuando(
      r'^se marcan simultáneamente "([^"]+)" y "([^"]+)" como comprados$',
      (ctx, match, _) async {
        final list = await _getList(ctx);
        final first = list.items.firstWhere(
          (i) => i.displayName == match.group(1)!,
        );
        final second = list.items.firstWhere(
          (i) => i.displayName == match.group(2)!,
        );
        final toggle = ctx.read<ToggleShoppingItemPurchasedUseCase>(
          'togglePurchased',
        );
        final results = await Future.wait([
          toggle.execute(
            householdId: _defaultHouseholdId,
            itemId: first.id,
            isPurchased: true,
          ),
          toggle.execute(
            householdId: _defaultHouseholdId,
            itemId: second.id,
            isPurchased: true,
          ),
        ]);
        for (final result in results) {
          expect(result, isA<Success<Unit, AppFailure<ShoppingListFailure>>>());
        }
      },
    )
    ..cuando(r'^el usuario cancela la acción de nuevo menú$', (ctx, _, _) {
      // En dominio, cancelar la confirmación no invoca StartNewWeeklyMenuUseCase.
    })
    ..cuando(r'^el usuario confirma iniciar un nuevo menú$', (ctx, _, _) async {
      final startNew = ctx.read<StartNewWeeklyMenuUseCase>('startNewMenu');
      final result = await startNew.execute(_defaultHouseholdId);
      expect(result, isA<Success<Unit, InfrastructureFailure>>());
    })
    ..cuando(
      r'^el usuario ajusta el ítem "([^"]+)" a cantidad "([^"]*)" y unidad "([^"]+)"$',
      (ctx, match, _) async {
        final list = await _getList(ctx);
        final item = list.menuItems.firstWhere(
          (i) => i.displayName == match.group(1)!,
        );
        final adjust = ctx.read<AdjustPendingMenuItemQuantityUseCase>(
          'adjustQuantity',
        );
        final result = await adjust.execute(
          householdId: _defaultHouseholdId,
          itemId: item.id,
          rawQuantity: match.group(2)!,
          requestedUnit: _parseUnit(match.group(3)!),
        );
        expect(
          result,
          isA<Success<MenuShoppingItem, AppFailure<ShoppingListFailure>>>(),
        );
      },
    )
    ..cuando(
      r'^el usuario intenta ajustar el ítem "([^"]+)" a cantidad "([^"]*)" y unidad "([^"]+)"$',
      (ctx, match, _) async {
        final list = await _getList(ctx);
        final item = list.menuItems.firstWhere(
          (i) => i.displayName == match.group(1)!,
        );
        final adjust = ctx.read<AdjustPendingMenuItemQuantityUseCase>(
          'adjustQuantity',
        );
        final result = await adjust.execute(
          householdId: _defaultHouseholdId,
          itemId: item.id,
          rawQuantity: match.group(2)!,
          requestedUnit: _parseUnit(match.group(3)!),
        );
        ctx.write('lastAdjustResult', result);
      },
    )
    ..entonces(
      r'^la lista pendiente contiene el ítem de menú "([^"]+)" con cantidad "([^"]+)" y unidad "([^"]+)"$',
      (ctx, match, _) async {
        final list = await _getList(ctx);
        final expectedName = match.group(1)!;
        final expectedQty = match.group(2)!;
        final expectedUnit = _parseUnit(match.group(3)!);

        final found = list.pendingItems.whereType<MenuShoppingItem>().any(
          (item) =>
              item.displayName == expectedName &&
              item.unit == expectedUnit &&
              item.quantity?.formatClean() == expectedQty,
        );
        expect(
          found,
          isTrue,
          reason:
              'No se encontró "$expectedName — $expectedQty ${expectedUnit.dbCode}" en ${list.pendingItems}',
        );
      },
    )
    ..entonces(
      r'^la lista comprada contiene el ítem de menú "([^"]+)" con cantidad "([^"]+)" y unidad "([^"]+)"$',
      (ctx, match, _) async {
        final list = await _getList(ctx);
        final expectedName = match.group(1)!;
        final expectedQty = match.group(2)!;
        final expectedUnit = _parseUnit(match.group(3)!);

        final found = list.purchasedItems.whereType<MenuShoppingItem>().any(
          (item) =>
              item.displayName == expectedName &&
              item.unit == expectedUnit &&
              item.quantity?.formatClean() == expectedQty,
        );
        expect(found, isTrue);
      },
    )
    ..entonces(
      r'^la lista pendiente contiene el ítem de menú "([^"]+)" al gusto sin cantidad$',
      (ctx, match, _) async {
        final list = await _getList(ctx);
        final expectedName = match.group(1)!;
        final found = list.pendingItems.whereType<MenuShoppingItem>().any(
          (item) =>
              item.displayName == expectedName &&
              item.unit == CanonicalUnit.toTaste &&
              item.quantity == null,
        );
        expect(found, isTrue);
      },
    )
    ..entonces(r'^la lista pendiente contiene el ítem libre "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      expect(
        list.pendingItems.whereType<FreeShoppingItem>().any(
          (item) => item.displayName == match.group(1)!,
        ),
        isTrue,
      );
    })
    ..entonces(r'^la lista comprada contiene el ítem libre "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      expect(
        list.purchasedItems.whereType<FreeShoppingItem>().any(
          (item) => item.displayName == match.group(1)!,
        ),
        isTrue,
      );
    })
    ..entonces(r'^la lista no contiene el ítem "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      expect(
        list.items.any((item) => item.displayName == match.group(1)!),
        isFalse,
      );
    })
    ..entonces(r'^la lista pendiente no contiene el ítem "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      expect(
        list.pendingItems.any((item) => item.displayName == match.group(1)!),
        isFalse,
      );
    })
    ..entonces(r'^la lista contiene exactamente (\d+) ítems?$', (
      ctx,
      match,
      _,
    ) async {
      final list = await _getList(ctx);
      expect(list.items.length, int.parse(match.group(1)!));
    })
    ..entonces(r'^la lista comprada está vacía$', (ctx, _, _) async {
      final list = await _getList(ctx);
      expect(list.purchasedItems, isEmpty);
    })
    ..entonces(r'^el menú semanal tiene (\d+) platos? asignados?$', (
      ctx,
      match,
      _,
    ) async {
      final menu = await _getMenu(ctx);
      expect(menu.assignments.length, int.parse(match.group(1)!));
    })
    ..entonces(
      r'^la receta "([^"]+)" conserva el ingrediente "([^"]+)" con cantidad "([^"]+)" y unidad "([^"]+)"$',
      (ctx, match, _) async {
        final recipe = await _findRecipe(ctx, match.group(1)!);
        final ingredient = recipe.ingredients.firstWhere(
          (i) => i.name == match.group(2)!,
        );
        expect(ingredient.quantity?.formatClean(), match.group(3)!);
        expect(ingredient.unit, _parseUnit(match.group(4)!));
      },
    )
    ..entonces(r'^el ajuste es rechazado por cantidad no positiva$', (
      ctx,
      _,
      _,
    ) {
      final result = ctx
          .read<Result<MenuShoppingItem, AppFailure<ShoppingListFailure>>>(
            'lastAdjustResult',
          );
      final failure =
          ((result
                          as Failure<
                            MenuShoppingItem,
                            AppFailure<ShoppingListFailure>
                          >)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure;
      expect(
        failure,
        isA<InvalidQuantityAdjustment>().having(
          (f) => f.cause,
          'cause',
          isA<NonPositiveQuantity>(),
        ),
      );
    })
    ..entonces(r'^el ajuste es rechazado por formato de cantidad inválido$', (
      ctx,
      _,
      _,
    ) {
      final result = ctx
          .read<Result<MenuShoppingItem, AppFailure<ShoppingListFailure>>>(
            'lastAdjustResult',
          );
      final failure =
          ((result
                          as Failure<
                            MenuShoppingItem,
                            AppFailure<ShoppingListFailure>
                          >)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure;
      expect(
        failure,
        isA<InvalidQuantityAdjustment>().having(
          (f) => f.cause,
          'cause',
          isA<InvalidQuantityFormat>(),
        ),
      );
    })
    ..entonces(r'^el ajuste es rechazado porque el ítem es al gusto$', (
      ctx,
      _,
      _,
    ) {
      final result = ctx
          .read<Result<MenuShoppingItem, AppFailure<ShoppingListFailure>>>(
            'lastAdjustResult',
          );
      final failure =
          ((result
                          as Failure<
                            MenuShoppingItem,
                            AppFailure<ShoppingListFailure>
                          >)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure;
      expect(
        failure,
        isA<InvalidQuantityAdjustment>().having(
          (f) => f.cause,
          'cause',
          isA<QuantityNotAllowedForToTaste>(),
        ),
      );
    })
    ..entonces(r'^el ajuste es rechazado porque el ítem está comprado$', (
      ctx,
      _,
      _,
    ) {
      final result = ctx
          .read<Result<MenuShoppingItem, AppFailure<ShoppingListFailure>>>(
            'lastAdjustResult',
          );
      final failure =
          ((result
                          as Failure<
                            MenuShoppingItem,
                            AppFailure<ShoppingListFailure>
                          >)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure;
      expect(failure, isA<CannotAdjustPurchasedItem>());
    });
}
