import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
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
import 'package:mise_and_batch/src/weekly_menu/application/assign_dish_to_slot_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/application/remove_dish_assignment_use_case.dart';
import 'package:mise_and_batch/src/weekly_menu/application/weekly_menu_recipe_usage_query.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

import '../../helpers/fakes/fake_household_repository.dart';
import '../../helpers/fakes/fake_recipe_repository.dart';
import '../../helpers/fakes/fake_weekly_menu_cycle_port.dart';
import '../../helpers/fakes/fake_weekly_menu_repository.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

void main() {
  const householdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const otherHouseholdId = HouseholdId('99999999-9999-4999-8999-999999999999');
  const memberA = MemberId('22222222-2222-4222-8222-222222222221');
  const memberB = MemberId('22222222-2222-4222-8222-222222222222');
  const memberC = MemberId('22222222-2222-4222-8222-222222222223');
  const outsider = MemberId('22222222-2222-4222-8222-999999999999');
  const recipeId = RecipeId('00000000-0000-4000-8000-000000000010');
  const missingRecipeId = RecipeId('00000000-0000-4000-8000-000000000404');
  final fixedTime = DateTime.utc(2026, 12, 30, 10, 0);

  Household buildHousehold({bool threeMembers = false}) => Household(
    id: householdId,
    name: 'Casa Local',
    members: [
      Member(id: memberA, householdId: householdId, displayName: 'Agustín'),
      Member(id: memberB, householdId: householdId, displayName: 'María'),
      if (threeMembers)
        Member(id: memberC, householdId: householdId, displayName: 'Lucía'),
    ],
  );

  Recipe buildRecipe({
    Set<MealSlotType> mealSlots = const {MealSlotType.breakfast},
  }) =>
      (Recipe.create(
                id: recipeId,
                householdId: householdId,
                title: 'Tostadas',
                mealSlots: mealSlots,
                ingredients: const [
                  RecipeIngredientInput(
                    name: 'Pan',
                    unit: CanonicalUnit.units,
                    rawQuantity: '1',
                  ),
                ],
                ingredientIdBuilder:
                    (i) => RecipeIngredientId(
                      '00000000-0000-4000-8000-${(100 + i).toString().padLeft(12, '0')}',
                    ),
                createdAt: fixedTime,
              )
              as Success<Recipe, RecipeFailure>)
          .value;

  Quantity parseQty(String raw) =>
      (Quantity.parse(raw) as Success<Quantity, QuantityFailure>).value;

  group('DayOfWeek y MealSlot', () {
    test('define 7 días ISO y exactamente 28 huecos en orden canónico', () {
      expect(DayOfWeek.values.map((d) => d.isoNumber).toList(), [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
      ]);
      expect(DayOfWeek.fromIsoNumber(1), DayOfWeek.monday);
      expect(DayOfWeek.fromIsoNumber(7), DayOfWeek.sunday);
      expect(DayOfWeek.fromIsoNumber(0), isNull);
      expect(DayOfWeek.fromIsoNumber(8), isNull);

      expect(MealSlot.all.length, 28);
      expect(MealSlot.all.toSet().length, 28);
      expect(
        MealSlot.all.first,
        const MealSlot(DayOfWeek.monday, MealSlotType.breakfast),
      );
      expect(
        MealSlot.all.last,
        const MealSlot(DayOfWeek.sunday, MealSlotType.dinner),
      );

      for (var i = 1; i < MealSlot.all.length; i++) {
        expect(MealSlot.all[i - 1].compareTo(MealSlot.all[i]), lessThan(0));
      }
    });
  });

  group('Multiplier', () {
    test(
      'parsea dbValue y escala con decimales limpios e inmunidad al gusto',
      () {
        expect(Multiplier.fromDbValue('0.5'), Multiplier.half);
        expect(Multiplier.fromDbValue('1.0'), Multiplier.single);
        expect(Multiplier.fromDbValue('1'), Multiplier.single);
        expect(Multiplier.fromDbValue('2.0'), Multiplier.doubleBatch);
        expect(Multiplier.fromDbValue('2'), Multiplier.doubleBatch);
        expect(Multiplier.fromDbValue('3.0'), isNull);

        expect(
          Multiplier.half
              .scaleIngredientQuantity(
                unit: CanonicalUnit.units,
                quantity: parseQty('1'),
              )
              ?.formatClean(),
          '0,5',
        );
        expect(
          Multiplier.half
              .scaleIngredientQuantity(
                unit: CanonicalUnit.tablespoons,
                quantity: parseQty('3'),
              )
              ?.formatClean(),
          '1,5',
        );
        expect(
          Multiplier.half
              .scaleIngredientQuantity(
                unit: CanonicalUnit.kilograms,
                quantity: parseQty('0,25'),
              )
              ?.formatClean(),
          '0,12',
        );
        expect(
          Multiplier.doubleBatch
              .scaleIngredientQuantity(
                unit: CanonicalUnit.grams,
                quantity: parseQty('250'),
              )
              ?.formatClean(),
          '500',
        );
        expect(
          Multiplier.doubleBatch.scaleIngredientQuantity(
            unit: CanonicalUnit.toTaste,
            quantity: null,
          ),
          isNull,
        );
        expect(
          Multiplier.half.scaleIngredientQuantity(
            unit: CanonicalUnit.toTaste,
            quantity: parseQty('10'),
          ),
          isNull,
        );
      },
    );
  });

  group('DishAssignment y ActiveWeeklyMenu', () {
    test(
      'rechaza EmptyAssignedMembers y compara miembros sin importar orden',
      () {
        final empty = DishAssignment.create(
          id: const AssignmentId('a-1'),
          householdId: householdId,
          slot: const MealSlot(DayOfWeek.monday, MealSlotType.lunch),
          recipeId: recipeId,
          multiplier: Multiplier.single,
          assignedMemberIds: const {},
          createdAt: fixedTime,
        );
        expect(empty, isA<Failure<DishAssignment, WeeklyMenuFailure>>());
        expect(
          (empty as Failure<DishAssignment, WeeklyMenuFailure>).error,
          isA<EmptyAssignedMembers>(),
        );

        final a =
            (DishAssignment.create(
                      id: const AssignmentId('a-1'),
                      householdId: householdId,
                      slot: const MealSlot(
                        DayOfWeek.monday,
                        MealSlotType.lunch,
                      ),
                      recipeId: recipeId,
                      multiplier: Multiplier.single,
                      assignedMemberIds: {memberB, memberA},
                      createdAt: DateTime(2026, 12, 30, 11, 0),
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;
        final b =
            (DishAssignment.create(
                      id: const AssignmentId('a-1'),
                      householdId: householdId,
                      slot: const MealSlot(
                        DayOfWeek.monday,
                        MealSlotType.lunch,
                      ),
                      recipeId: recipeId,
                      multiplier: Multiplier.single,
                      assignedMemberIds: {memberA, memberB},
                      createdAt: DateTime(2026, 12, 30, 11, 0),
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;

        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
        expect(a.createdAt.isUtc, isTrue);
        expect(() => a.assignedMemberIds.add(memberC), throwsUnsupportedError);
      },
    );

    test(
      'ActiveWeeklyMenu valida householdId, ordena por (createdAt, id) y respeta 1:N en isSharedByAll',
      () {
        final foreignAssignment =
            (DishAssignment.create(
                      id: const AssignmentId('a-foreign'),
                      householdId: otherHouseholdId,
                      slot: const MealSlot(
                        DayOfWeek.monday,
                        MealSlotType.lunch,
                      ),
                      recipeId: recipeId,
                      multiplier: Multiplier.single,
                      assignedMemberIds: {memberA},
                      createdAt: fixedTime,
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;
        expect(
          () => ActiveWeeklyMenu(
            householdId: householdId,
            assignments: [foreignAssignment],
          ),
          throwsArgumentError,
        );

        const slot = MealSlot(DayOfWeek.monday, MealSlotType.lunch);
        final aLate =
            (DishAssignment.create(
                      id: const AssignmentId('a-1'),
                      householdId: householdId,
                      slot: slot,
                      recipeId: recipeId,
                      multiplier: Multiplier.single,
                      assignedMemberIds: {memberA, memberB},
                      createdAt: fixedTime.add(const Duration(minutes: 2)),
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;
        final aTieB =
            (DishAssignment.create(
                      id: const AssignmentId('a-b'),
                      householdId: householdId,
                      slot: slot,
                      recipeId: recipeId,
                      multiplier: Multiplier.half,
                      assignedMemberIds: {memberA},
                      createdAt: fixedTime,
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;
        final aTieA =
            (DishAssignment.create(
                      id: const AssignmentId('a-a'),
                      householdId: householdId,
                      slot: slot,
                      recipeId: recipeId,
                      multiplier: Multiplier.doubleBatch,
                      assignedMemberIds: {memberA, memberB, memberC},
                      createdAt: fixedTime,
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;

        final menu = ActiveWeeklyMenu(
          householdId: householdId,
          assignments: [aLate, aTieB, aTieA],
        );

        expect(menu.assignmentsFor(slot).map((a) => a.id).toList(), [
          aTieA.id,
          aTieB.id,
          aLate.id,
        ]);
        expect(menu.isRecipeInUse(recipeId), isTrue);
        expect(menu.isRecipeInUse(missingRecipeId), isFalse);

        final twoMembersHousehold = buildHousehold(threeMembers: false);
        final threeMembersHousehold = buildHousehold(threeMembers: true);
        expect(menu.isSharedByAll(aLate, twoMembersHousehold), isTrue);
        expect(menu.isSharedByAll(aLate, threeMembersHousehold), isFalse);
        expect(menu.isSharedByAll(aTieA, threeMembersHousehold), isTrue);
      },
    );
  });

  group('Casos de uso de weekly_menu', () {
    test(
      'permite repetir la misma receta en un hueco y asignar a una franja distinta de sus mealSlots',
      () async {
        final householdRepo = FakeHouseholdRepository(
          initialHouseholds: [buildHousehold()],
        );
        final recipeRepo = FakeRecipeRepository(
          initialRecipes: [
            buildRecipe(mealSlots: const {MealSlotType.breakfast}),
          ],
        );
        final menuRepo = FakeWeeklyMenuRepository();
        addTearDown(householdRepo.dispose);
        addTearDown(recipeRepo.dispose);
        addTearDown(menuRepo.dispose);

        final assign = AssignDishToSlotUseCase(
          weeklyMenuRepository: menuRepo,
          householdRepository: householdRepo,
          recipeRepository: recipeRepo,
          idGenerator: SequentialIdGenerator(),
          now: () => fixedTime,
        );

        // Asignar una receta de desayuno a la cena debe permitirse (C1.1).
        const dinnerSlot = MealSlot(DayOfWeek.friday, MealSlotType.dinner);
        final first = await assign.execute(
          householdId: householdId,
          slot: dinnerSlot,
          recipeId: recipeId,
          multiplier: Multiplier.single,
          assignedMemberIds: {memberA},
        );
        final second = await assign.execute(
          householdId: householdId,
          slot: dinnerSlot,
          recipeId: recipeId,
          multiplier: Multiplier.half,
          assignedMemberIds: {memberB},
        );

        expect(
          first,
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );
        expect(
          second,
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );

        final menu =
            (await menuRepo.getActiveMenu(householdId)
                    as Success<ActiveWeeklyMenu, InfrastructureFailure>)
                .value;
        expect(menu.assignmentsFor(dinnerSlot).length, 2);
      },
    );

    test(
      'valida EmptyAssignedMembers, AssignedMemberNotInHousehold, RecipeNotFoundForAssignment e infra',
      () async {
        final householdRepo = FakeHouseholdRepository(
          initialHouseholds: [buildHousehold()],
        );
        final recipeRepo = FakeRecipeRepository(
          initialRecipes: [buildRecipe()],
        );
        final menuRepo = FakeWeeklyMenuRepository();
        addTearDown(householdRepo.dispose);
        addTearDown(recipeRepo.dispose);
        addTearDown(menuRepo.dispose);

        final assign = AssignDishToSlotUseCase(
          weeklyMenuRepository: menuRepo,
          householdRepository: householdRepo,
          recipeRepository: recipeRepo,
          idGenerator: SequentialIdGenerator(),
          now: () => fixedTime,
        );
        final remove = RemoveDishAssignmentUseCase(
          weeklyMenuRepository: menuRepo,
        );
        const slot = MealSlot(DayOfWeek.monday, MealSlotType.lunch);

        final emptyMembers = await assign.execute(
          householdId: householdId,
          slot: slot,
          recipeId: recipeId,
          assignedMemberIds: const {},
        );
        expect(
          ((emptyMembers
                          as Failure<
                            DishAssignment,
                            AppFailure<WeeklyMenuFailure>
                          >)
                      .error
                  as BusinessFailure<WeeklyMenuFailure>)
              .failure,
          isA<EmptyAssignedMembers>(),
        );

        final invalidMember = await assign.execute(
          householdId: householdId,
          slot: slot,
          recipeId: recipeId,
          assignedMemberIds: {outsider},
        );
        expect(
          ((invalidMember
                          as Failure<
                            DishAssignment,
                            AppFailure<WeeklyMenuFailure>
                          >)
                      .error
                  as BusinessFailure<WeeklyMenuFailure>)
              .failure,
          isA<AssignedMemberNotInHousehold>(),
        );

        final missingRecipe = await assign.execute(
          householdId: householdId,
          slot: slot,
          recipeId: missingRecipeId,
          assignedMemberIds: {memberA},
        );
        expect(
          ((missingRecipe
                          as Failure<
                            DishAssignment,
                            AppFailure<WeeklyMenuFailure>
                          >)
                      .error
                  as BusinessFailure<WeeklyMenuFailure>)
              .failure,
          isA<RecipeNotFoundForAssignment>(),
        );

        householdRepo.nextReadFailure = const NetworkUnavailable();
        final householdInfra = await assign.execute(
          householdId: householdId,
          slot: slot,
          recipeId: recipeId,
          assignedMemberIds: {memberA},
        );
        expect(
          ((householdInfra
                          as Failure<
                            DishAssignment,
                            AppFailure<WeeklyMenuFailure>
                          >)
                      .error
                  as InfraFailure<WeeklyMenuFailure>)
              .failure,
          isA<NetworkUnavailable>(),
        );
        householdRepo.nextReadFailure = null;

        recipeRepo.nextReadFailure = const OperationTimedOut();
        final recipeInfra = await assign.execute(
          householdId: householdId,
          slot: slot,
          recipeId: recipeId,
          assignedMemberIds: {memberA},
        );
        expect(
          ((recipeInfra
                          as Failure<
                            DishAssignment,
                            AppFailure<WeeklyMenuFailure>
                          >)
                      .error
                  as InfraFailure<WeeklyMenuFailure>)
              .failure,
          isA<OperationTimedOut>(),
        );
        recipeRepo.nextReadFailure = null;

        final notFoundRemove = await remove.execute(
          householdId: householdId,
          assignmentId: const AssignmentId('non-existent'),
        );
        expect(
          ((notFoundRemove as Failure<Unit, AppFailure<WeeklyMenuFailure>>)
                      .error
                  as BusinessFailure<WeeklyMenuFailure>)
              .failure,
          isA<AssignmentNotFound>(),
        );

        menuRepo.nextWriteFailure = const NetworkUnavailable();
        final removeInfra = await remove.execute(
          householdId: householdId,
          assignmentId: const AssignmentId('non-existent'),
        );
        expect(
          ((removeInfra as Failure<Unit, AppFailure<WeeklyMenuFailure>>).error
                  as InfraFailure<WeeklyMenuFailure>)
              .failure,
          isA<NetworkUnavailable>(),
        );
      },
    );

    test(
      'WeeklyMenuRecipeUsageQuery emite sin duplicados consecutivos y propaga fallos de infra',
      () async {
        final menuRepo = FakeWeeklyMenuRepository();
        addTearDown(menuRepo.dispose);
        final usageQuery = WeeklyMenuRecipeUsageQuery(
          weeklyMenuRepository: menuRepo,
        );

        final emissions =
            usageQuery
                .watchIsRecipeInActiveMenu(
                  householdId: householdId,
                  recipeId: recipeId,
                )
                .take(3)
                .toList();

        final a1 =
            (DishAssignment.create(
                      id: const AssignmentId('a-1'),
                      householdId: householdId,
                      slot: const MealSlot(
                        DayOfWeek.monday,
                        MealSlotType.lunch,
                      ),
                      recipeId: recipeId,
                      multiplier: Multiplier.single,
                      assignedMemberIds: {memberA},
                      createdAt: fixedTime,
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;
        final a2 =
            (DishAssignment.create(
                      id: const AssignmentId('a-2'),
                      householdId: householdId,
                      slot: const MealSlot(
                        DayOfWeek.tuesday,
                        MealSlotType.lunch,
                      ),
                      recipeId: recipeId,
                      multiplier: Multiplier.doubleBatch,
                      assignedMemberIds: {memberB},
                      createdAt: fixedTime,
                    )
                    as Success<DishAssignment, WeeklyMenuFailure>)
                .value;

        await Future<void>.delayed(Duration.zero);
        await menuRepo.addDishAssignment(a1);
        await Future<void>.delayed(Duration.zero);
        await menuRepo.addDishAssignment(a2);
        await Future<void>.delayed(Duration.zero);
        await menuRepo.removeDishAssignment(
          householdId: householdId,
          assignmentId: a1.id,
        );
        await Future<void>.delayed(Duration.zero);
        await menuRepo.removeDishAssignment(
          householdId: householdId,
          assignmentId: a2.id,
        );

        expect(await emissions, [false, true, false]);

        menuRepo.nextReadFailure = const NetworkUnavailable();
        final infraFail = await usageQuery.isRecipeInActiveMenu(
          householdId: householdId,
          recipeId: recipeId,
        );
        expect(infraFail, isA<Failure<bool, InfrastructureFailure>>());
        expect(
          (infraFail as Failure<bool, InfrastructureFailure>).error,
          isA<NetworkUnavailable>(),
        );
      },
    );

    test(
      'FakeWeeklyMenuCyclePort registra llamadas y emite estado reactivo',
      () async {
        final cyclePort = FakeWeeklyMenuCyclePort();
        addTearDown(cyclePort.dispose);

        final streamFuture =
            cyclePort.watchHasGeneratedMenuItems(householdId).take(2).toList();
        await Future<void>.delayed(Duration.zero);
        expect(
          await cyclePort.generateShoppingList(householdId),
          isA<Success<Unit, InfrastructureFailure>>(),
        );
        expect(
          await cyclePort.startNewWeeklyMenu(householdId),
          isA<Success<Unit, InfrastructureFailure>>(),
        );

        expect(await streamFuture, [false, true]);
        expect(cyclePort.generateCalls, [householdId]);
        expect(cyclePort.startNewMenuCalls, [householdId]);

        cyclePort.nextFailure = const NetworkUnavailable();
        expect(
          await cyclePort.generateShoppingList(householdId),
          isA<Failure<Unit, InfrastructureFailure>>(),
        );
      },
    );
  });
}
