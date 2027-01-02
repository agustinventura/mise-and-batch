import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/add_free_shopping_item_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/adjust_pending_menu_item_quantity_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/delete_free_shopping_item_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/generate_shopping_list_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/shopping_list_weekly_menu_cycle_adapter.dart';
import 'package:mise_and_batch/src/shopping_list/application/start_new_weekly_menu_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/domain/consolidation_engine.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

import '../../helpers/fakes/fake_recipe_repository.dart';
import '../../helpers/fakes/fake_shopping_list_repository.dart';
import '../../helpers/fakes/fake_weekly_menu_repository.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

void main() {
  const householdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const otherHouseholdId = HouseholdId('99999999-9999-4999-8999-999999999999');
  const memberA = MemberId('22222222-2222-4222-8222-222222222221');
  final fixedTime = DateTime.utc(2026, 12, 31, 10, 0);

  Quantity qty(String raw) =>
      (Quantity.parse(raw) as Success<Quantity, QuantityFailure>).value;

  Recipe makeRecipe(String id, String title, List<RecipeIngredientInput> ings) {
    return (Recipe.create(
              id: RecipeId(id),
              householdId: householdId,
              title: title,
              mealSlots: const {MealSlotType.lunch},
              ingredients: ings,
              ingredientIdBuilder: (i) => RecipeIngredientId('$id-ing-$i'),
              createdAt: fixedTime,
            )
            as Success<Recipe, RecipeFailure>)
        .value;
  }

  DishAssignment makeAssignment(
    String id,
    RecipeId recipeId, {
    Multiplier multiplier = Multiplier.single,
    MealSlot slot = const MealSlot(DayOfWeek.monday, MealSlotType.lunch),
  }) {
    return (DishAssignment.create(
              id: AssignmentId(id),
              householdId: householdId,
              slot: slot,
              recipeId: recipeId,
              multiplier: multiplier,
              assignedMemberIds: const {memberA},
              createdAt: fixedTime,
            )
            as Success<DishAssignment, WeeklyMenuFailure>)
        .value;
  }

  group('ShoppingListItem y ShoppingList', () {
    test('valida invariantes de MenuShoppingItem y FreeShoppingItem', () {
      final invalidToTaste = MenuShoppingItem.create(
        id: const ShoppingItemId('i-1'),
        householdId: householdId,
        displayName: 'Sal',
        unit: CanonicalUnit.toTaste,
        quantity: qty('5'),
        createdAt: fixedTime,
      );
      expect(
        ((invalidToTaste as Failure<MenuShoppingItem, ShoppingListFailure>)
                    .error
                as InvalidQuantityAdjustment)
            .cause,
        isA<QuantityNotAllowedForToTaste>(),
      );

      final missingQty = MenuShoppingItem.create(
        id: const ShoppingItemId('i-2'),
        householdId: householdId,
        displayName: 'Arroz',
        unit: CanonicalUnit.grams,
        quantity: null,
        createdAt: fixedTime,
      );
      expect(
        ((missingQty as Failure<MenuShoppingItem, ShoppingListFailure>).error
                as InvalidQuantityAdjustment)
            .cause,
        isA<InvalidQuantityFormat>(),
      );

      final emptyFree = FreeShoppingItem.create(
        id: const ShoppingItemId('i-3'),
        householdId: householdId,
        displayName: '   ',
        createdAt: fixedTime,
      );
      expect(
        (emptyFree as Failure<FreeShoppingItem, ShoppingListFailure>).error,
        isA<EmptyFreeItemText>(),
      );

      final foreignItem =
          (FreeShoppingItem.create(
                    id: const ShoppingItemId('i-4'),
                    householdId: otherHouseholdId,
                    displayName: 'Jabón',
                    createdAt: fixedTime,
                  )
                  as Success<FreeShoppingItem, ShoppingListFailure>)
              .value;
      expect(
        () => ShoppingList(householdId: householdId, items: [foreignItem]),
        throwsArgumentError,
      );
    });

    test(
      'adjustMenuItemQuantity valida unidad incompatible, libre, inexistente y normaliza',
      () {
        final rice =
            (MenuShoppingItem.create(
                      id: const ShoppingItemId('i-rice'),
                      householdId: householdId,
                      displayName: 'Arroz',
                      unit: CanonicalUnit.kilograms,
                      quantity: qty('1,2'),
                      createdAt: fixedTime,
                    )
                    as Success<MenuShoppingItem, ShoppingListFailure>)
                .value;
        final free =
            (FreeShoppingItem.create(
                      id: const ShoppingItemId('i-free'),
                      householdId: householdId,
                      displayName: 'Papel',
                      createdAt: fixedTime,
                    )
                    as Success<FreeShoppingItem, ShoppingListFailure>)
                .value;
        final list = ShoppingList(
          householdId: householdId,
          items: [rice, free],
        );

        final incompatible = list.adjustMenuItemQuantity(
          itemId: rice.id,
          rawQuantity: '2',
          requestedUnit: CanonicalUnit.liters,
        );
        expect(
          ((incompatible as Failure<MenuShoppingItem, ShoppingListFailure>)
                      .error
                  as InvalidQuantityAdjustment)
              .cause,
          isA<IncompatibleUnitAdjustment>(),
        );

        final onFree = list.adjustMenuItemQuantity(
          itemId: free.id,
          rawQuantity: '2',
          requestedUnit: CanonicalUnit.units,
        );
        expect(
          (onFree as Failure<MenuShoppingItem, ShoppingListFailure>).error,
          isA<CannotAdjustFreeItem>(),
        );

        final missing = list.adjustMenuItemQuantity(
          itemId: const ShoppingItemId('missing'),
          rawQuantity: '1',
          requestedUnit: CanonicalUnit.units,
        );
        expect(
          (missing as Failure<MenuShoppingItem, ShoppingListFailure>).error,
          isA<ShoppingItemNotFound>(),
        );

        final adjusted = list.adjustMenuItemQuantity(
          itemId: rice.id,
          rawQuantity: '1000',
          requestedUnit: CanonicalUnit.grams,
        );
        final updated =
            (adjusted as Success<MenuShoppingItem, ShoppingListFailure>).value;
        expect(updated.unit, CanonicalUnit.kilograms);
        expect(updated.quantity, qty('1'));
      },
    );
  });

  group('ConsolidationEngine (TDD)', () {
    const engine = ConsolidationEngine();

    test(
      'maneja bordes 999g/1000g, 999ml/1000ml, 0.1+0.2 y 0.25x0.5=0.125->0.12',
      () {
        final r1 = makeRecipe('r1', 'R1', const [
          RecipeIngredientInput(
            name: 'Harina',
            unit: CanonicalUnit.grams,
            rawQuantity: '999',
          ),
          RecipeIngredientInput(
            name: 'Caldo',
            unit: CanonicalUnit.milliliters,
            rawQuantity: '999',
          ),
          RecipeIngredientInput(
            name: 'Azúcar',
            unit: CanonicalUnit.kilograms,
            rawQuantity: '0,1',
          ),
          RecipeIngredientInput(
            name: 'Especia',
            unit: CanonicalUnit.kilograms,
            rawQuantity: '0,25',
          ),
        ]);
        final r2 = makeRecipe('r2', 'R2', const [
          RecipeIngredientInput(
            name: 'Azúcar',
            unit: CanonicalUnit.kilograms,
            rawQuantity: '0,2',
          ),
        ]);

        final menuBelow = ActiveWeeklyMenu(
          householdId: householdId,
          assignments: [
            makeAssignment('a1', r1.id),
            makeAssignment('a2', r2.id),
          ],
        );
        final below = engine.consolidate(menu: menuBelow, recipes: [r1, r2]);
        final byName = {for (final c in below) c.displayName: c};

        expect(byName['Harina']!.unit, CanonicalUnit.grams);
        expect(byName['Harina']!.quantity!.formatClean(), '999');
        expect(byName['Caldo']!.unit, CanonicalUnit.milliliters);
        expect(byName['Caldo']!.quantity!.formatClean(), '999');
        expect(byName['Azúcar']!.unit, CanonicalUnit.grams);
        expect(byName['Azúcar']!.quantity!.formatClean(), '300');

        // 0,25 kg × 1 = 0,25 kg = 250 g
        expect(byName['Especia']!.unit, CanonicalUnit.grams);
        expect(byName['Especia']!.quantity!.formatClean(), '250');

        // 0,25 kg × 0,5 = 0,125 kg = 125 g y 0,25 cucharadas × 0,5 = 0,125 -> trunca a 0,12
        final rSpoon = makeRecipe('rs', 'Salsa', const [
          RecipeIngredientInput(
            name: 'Especia',
            unit: CanonicalUnit.kilograms,
            rawQuantity: '0,25',
          ),
          RecipeIngredientInput(
            name: 'Pimentón',
            unit: CanonicalUnit.tablespoons,
            rawQuantity: '0,25',
          ),
        ]);
        final spoonResult = engine.consolidate(
          menu: ActiveWeeklyMenu(
            householdId: householdId,
            assignments: [
              makeAssignment('as', rSpoon.id, multiplier: Multiplier.half),
            ],
          ),
          recipes: [rSpoon],
        );
        final spoonByName = {for (final c in spoonResult) c.displayName: c};
        expect(spoonByName['Especia']!.unit, CanonicalUnit.grams);
        expect(spoonByName['Especia']!.quantity!.formatClean(), '125');
        expect(spoonByName['Pimentón']!.unit, CanonicalUnit.tablespoons);
        expect(spoonByName['Pimentón']!.quantity!.formatClean(), '0,12');

        // Exactamente 1000 g y 1000 ml -> 1 kg y 1 l
        final rExact = makeRecipe('re', 'Exacta', const [
          RecipeIngredientInput(
            name: 'Harina',
            unit: CanonicalUnit.grams,
            rawQuantity: '1',
          ),
          RecipeIngredientInput(
            name: 'Caldo',
            unit: CanonicalUnit.milliliters,
            rawQuantity: '1',
          ),
        ]);
        final exactResult = engine.consolidate(
          menu: ActiveWeeklyMenu(
            householdId: householdId,
            assignments: [
              makeAssignment('a1', r1.id),
              makeAssignment('ae', rExact.id),
            ],
          ),
          recipes: [r1, rExact],
        );
        final exactByName = {for (final c in exactResult) c.displayName: c};
        expect(exactByName['Harina']!.unit, CanonicalUnit.kilograms);
        expect(exactByName['Harina']!.quantity!.formatClean(), '1');
        expect(exactByName['Caldo']!.unit, CanonicalUnit.liters);
        expect(exactByName['Caldo']!.quantity!.formatClean(), '1');
      },
    );

    test(
      'separa Sal en gramos y Sal al gusto sin error y conserva trim/case',
      () {
        final r1 = makeRecipe('r1', 'R1', const [
          RecipeIngredientInput(
            name: '  Sal  ',
            unit: CanonicalUnit.grams,
            rawQuantity: '500',
          ),
        ]);
        final r2 = makeRecipe('r2', 'R2', const [
          RecipeIngredientInput(name: 'sal', unit: CanonicalUnit.toTaste),
        ]);

        final result = engine.consolidate(
          menu: ActiveWeeklyMenu(
            householdId: householdId,
            assignments: [
              makeAssignment('a1', r1.id),
              makeAssignment('a2', r2.id),
            ],
          ),
          recipes: [r1, r2],
        );

        expect(result.length, 2);
        expect(result[0].displayName, 'Sal');
        expect(result[0].unit, CanonicalUnit.grams);
        expect(result[0].quantity!.formatClean(), '500');
        expect(result[1].displayName, 'sal');
        expect(result[1].unit, CanonicalUnit.toTaste);
        expect(result[1].quantity, isNull);
      },
    );
  });

  group('ShoppingListWeeklyMenuCycleAdapter y fallos de infra', () {
    test(
      'emite hasGeneratedMenuItems sin duplicados y delega generate/reset',
      () async {
        final recipe = makeRecipe('r1', 'Lentejas', const [
          RecipeIngredientInput(
            name: 'Lentejas',
            unit: CanonicalUnit.grams,
            rawQuantity: '400',
          ),
        ]);
        final recipeRepo = FakeRecipeRepository(initialRecipes: [recipe]);
        final menuRepo = FakeWeeklyMenuRepository(
          initialAssignments: [makeAssignment('a1', recipe.id)],
        );
        final listRepo = FakeShoppingListRepository(
          onResetActiveMenu: menuRepo.clearHouseholdMenu,
        );
        final idGen = SequentialIdGenerator();
        addTearDown(() async {
          await recipeRepo.dispose();
          await menuRepo.dispose();
          await listRepo.dispose();
        });

        final adapter = ShoppingListWeeklyMenuCycleAdapter(
          shoppingListRepository: listRepo,
          generateShoppingListUseCase: GenerateShoppingListUseCase(
            weeklyMenuRepository: menuRepo,
            recipeRepository: recipeRepo,
            shoppingListRepository: listRepo,
            idGenerator: idGen,
            now: () => fixedTime,
          ),
          startNewWeeklyMenuUseCase: StartNewWeeklyMenuUseCase(
            shoppingListRepository: listRepo,
          ),
        );

        final emissions =
            adapter.watchHasGeneratedMenuItems(householdId).take(2).toList();
        await Future<void>.delayed(Duration.zero);

        expect(
          await adapter.generateShoppingList(householdId),
          isA<Success<Unit, InfrastructureFailure>>(),
        );
        expect(await emissions, [false, true]);

        expect(
          await adapter.startNewWeeklyMenu(householdId),
          isA<Success<Unit, InfrastructureFailure>>(),
        );
        final menuAfter =
            (await menuRepo.getActiveMenu(householdId)
                    as Success<ActiveWeeklyMenu, InfrastructureFailure>)
                .value;
        expect(menuAfter.assignments, isEmpty);
      },
    );

    test('casos de uso propagan InfrastructureFailure correctamente', () async {
      final recipeRepo = FakeRecipeRepository();
      final menuRepo = FakeWeeklyMenuRepository();
      final listRepo = FakeShoppingListRepository();
      final idGen = SequentialIdGenerator();
      addTearDown(() async {
        await recipeRepo.dispose();
        await menuRepo.dispose();
        await listRepo.dispose();
      });

      final generate = GenerateShoppingListUseCase(
        weeklyMenuRepository: menuRepo,
        recipeRepository: recipeRepo,
        shoppingListRepository: listRepo,
        idGenerator: idGen,
      );
      final addFree = AddFreeShoppingItemUseCase(
        shoppingListRepository: listRepo,
        idGenerator: idGen,
      );
      final deleteFree = DeleteFreeShoppingItemUseCase(
        shoppingListRepository: listRepo,
      );
      final adjust = AdjustPendingMenuItemQuantityUseCase(
        shoppingListRepository: listRepo,
      );

      menuRepo.nextReadFailure = const NetworkUnavailable();
      expect(
        await generate.execute(householdId),
        isA<Failure<Unit, InfrastructureFailure>>(),
      );
      menuRepo.nextReadFailure = null;

      listRepo.nextWriteFailure = const OperationTimedOut();
      final addFail = await addFree.execute(
        householdId: householdId,
        rawText: 'Sal',
      );
      expect(
        ((addFail as Failure<FreeShoppingItem, AppFailure<ShoppingListFailure>>)
                    .error
                as InfraFailure<ShoppingListFailure>)
            .failure,
        isA<OperationTimedOut>(),
      );

      listRepo.nextReadFailure = const NetworkUnavailable();
      final deleteFail = await deleteFree.execute(
        householdId: householdId,
        itemId: const ShoppingItemId('x'),
      );
      expect(
        ((deleteFail as Failure<Unit, AppFailure<ShoppingListFailure>>).error
                as InfraFailure<ShoppingListFailure>)
            .failure,
        isA<NetworkUnavailable>(),
      );

      final adjustFail = await adjust.execute(
        householdId: householdId,
        itemId: const ShoppingItemId('x'),
        rawQuantity: '2',
        requestedUnit: CanonicalUnit.units,
      );
      expect(
        ((adjustFail
                        as Failure<
                          MenuShoppingItem,
                          AppFailure<ShoppingListFailure>
                        >)
                    .error
                as InfraFailure<ShoppingListFailure>)
            .failure,
        isA<NetworkUnavailable>(),
      );
    });
  });
}
