import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

DishAssignment _buildAssignment({
  required AssignmentId id,
  required HouseholdId householdId,
  required MealSlot slot,
  required RecipeId recipeId,
  required Multiplier multiplier,
  required Set<MemberId> memberIds,
  required DateTime createdAt,
}) {
  final result = DishAssignment.create(
    id: id,
    householdId: householdId,
    slot: slot,
    recipeId: recipeId,
    multiplier: multiplier,
    assignedMemberIds: memberIds,
    createdAt: createdAt,
  );
  return (result as Success<DishAssignment, WeeklyMenuFailure>).value;
}

void runWeeklyMenuRepositoryContractTests({
  required String description,
  required Future<
    ({
      WeeklyMenuRepositoryPort repository,
      RecipeUsageQueryPort usageQuery,
      HouseholdId householdId,
      MemberId memberAId,
      MemberId memberBId,
      RecipeId recipeAId,
      RecipeId recipeBId,
      Future<void> Function() dispose,
    })
  >
  Function()
  setUpHarness,
}) {
  group('Contrato WeeklyMenuRepositoryPort ($description)', () {
    test(
      'inicia vacío, apila múltiples/repetidas recetas con multiplicadores y retira selectivamente',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final initial = await harness.repository.getActiveMenu(
          harness.householdId,
        );
        expect(
          initial,
          isA<Success<ActiveWeeklyMenu, InfrastructureFailure>>(),
        );
        expect(
          (initial as Success<ActiveWeeklyMenu, InfrastructureFailure>)
              .value
              .assignments,
          isEmpty,
        );

        const breakfastTue = MealSlot(
          DayOfWeek.tuesday,
          MealSlotType.breakfast,
        );
        const dinnerWed = MealSlot(DayOfWeek.wednesday, MealSlotType.dinner);
        final t1 = DateTime.utc(2026, 12, 30, 8, 0);
        final t2 = DateTime.utc(2026, 12, 30, 8, 1);
        final t3 = DateTime.utc(2026, 12, 30, 8, 2);

        final a1 = _buildAssignment(
          id: const AssignmentId('00000000-0000-4000-8000-000000000201'),
          householdId: harness.householdId,
          slot: breakfastTue,
          recipeId: harness.recipeAId,
          multiplier: Multiplier.single,
          memberIds: {harness.memberAId},
          createdAt: t1,
        );
        final a2 = _buildAssignment(
          id: const AssignmentId('00000000-0000-4000-8000-000000000202'),
          householdId: harness.householdId,
          slot: breakfastTue,
          recipeId: harness.recipeAId,
          multiplier: Multiplier.half,
          memberIds: {harness.memberBId},
          createdAt: t2,
        );
        final a3 = _buildAssignment(
          id: const AssignmentId('00000000-0000-4000-8000-000000000203'),
          householdId: harness.householdId,
          slot: dinnerWed,
          recipeId: harness.recipeBId,
          multiplier: Multiplier.doubleBatch,
          memberIds: {harness.memberAId, harness.memberBId},
          createdAt: t3,
        );

        expect(
          await harness.repository.addDishAssignment(a1),
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );
        expect(
          await harness.repository.addDishAssignment(a2),
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );
        expect(
          await harness.repository.addDishAssignment(a3),
          isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
        );

        final menu =
            (await harness.repository.getActiveMenu(harness.householdId)
                    as Success<ActiveWeeklyMenu, InfrastructureFailure>)
                .value;

        final tueItems = menu.assignmentsFor(breakfastTue);
        expect(tueItems.map((e) => e.id).toList(), [a1.id, a2.id]);
        expect(tueItems.map((e) => e.multiplier).toList(), [
          Multiplier.single,
          Multiplier.half,
        ]);
        expect(tueItems.first.assignedMemberIds, {harness.memberAId});
        expect(tueItems.last.assignedMemberIds, {harness.memberBId});

        final wedItems = menu.assignmentsFor(dinnerWed);
        expect(wedItems.length, 1);
        expect(wedItems.single.multiplier, Multiplier.doubleBatch);
        expect(wedItems.single.assignedMemberIds, {
          harness.memberAId,
          harness.memberBId,
        });

        expect(
          await harness.repository.removeDishAssignment(
            householdId: harness.householdId,
            assignmentId: a2.id,
          ),
          isA<Success<Unit, AppFailure<WeeklyMenuFailure>>>(),
        );

        final afterRemove =
            (await harness.repository.getActiveMenu(harness.householdId)
                    as Success<ActiveWeeklyMenu, InfrastructureFailure>)
                .value;
        expect(afterRemove.assignmentsFor(breakfastTue).map((e) => e.id), [
          a1.id,
        ]);
        expect(afterRemove.assignmentsFor(dinnerWed).map((e) => e.id), [a3.id]);
      },
    );

    test(
      'watchActiveMenu emite instantánea inicial y cambios al añadir y retirar',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        const slot = MealSlot(DayOfWeek.monday, MealSlotType.lunch);
        final assignment = _buildAssignment(
          id: const AssignmentId('00000000-0000-4000-8000-000000000210'),
          householdId: harness.householdId,
          slot: slot,
          recipeId: harness.recipeAId,
          multiplier: Multiplier.single,
          memberIds: {harness.memberAId, harness.memberBId},
          createdAt: DateTime.utc(2026, 12, 30, 12),
        );

        final streamFuture =
            harness.repository
                .watchActiveMenu(harness.householdId)
                .take(3)
                .toList();

        await Future<void>.delayed(Duration.zero);
        await harness.repository.addDishAssignment(assignment);
        await Future<void>.delayed(Duration.zero);
        await harness.repository.removeDishAssignment(
          householdId: harness.householdId,
          assignmentId: assignment.id,
        );

        final emissions = await streamFuture;
        expect(emissions[0].assignments, isEmpty);
        expect(emissions[1].assignments.map((a) => a.id), [assignment.id]);
        expect(emissions[2].assignments, isEmpty);
      },
    );

    test(
      'removeDishAssignment devuelve AssignmentNotFound si no existe',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final result = await harness.repository.removeDishAssignment(
          householdId: harness.householdId,
          assignmentId: const AssignmentId(
            '00000000-0000-4000-8000-000000000999',
          ),
        );
        expect(result, isA<Failure<Unit, AppFailure<WeeklyMenuFailure>>>());
        final error =
            (result as Failure<Unit, AppFailure<WeeklyMenuFailure>>).error;
        expect(error, isA<BusinessFailure<WeeklyMenuFailure>>());
        expect(
          (error as BusinessFailure<WeeklyMenuFailure>).failure,
          isA<AssignmentNotFound>(),
        );
      },
    );

    test(
      'RecipeUsageQueryPort refleja false -> true -> true -> false con múltiples asignaciones',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final initialUsage = await harness.usageQuery.isRecipeInActiveMenu(
          householdId: harness.householdId,
          recipeId: harness.recipeAId,
        );
        expect(
          (initialUsage as Success<bool, InfrastructureFailure>).value,
          isFalse,
        );

        final usageStream =
            harness.usageQuery
                .watchIsRecipeInActiveMenu(
                  householdId: harness.householdId,
                  recipeId: harness.recipeAId,
                )
                .take(3)
                .toList();

        final a1 = _buildAssignment(
          id: const AssignmentId('00000000-0000-4000-8000-000000000221'),
          householdId: harness.householdId,
          slot: const MealSlot(DayOfWeek.monday, MealSlotType.lunch),
          recipeId: harness.recipeAId,
          multiplier: Multiplier.single,
          memberIds: {harness.memberAId},
          createdAt: DateTime.utc(2026, 12, 30, 12, 0),
        );
        final a2 = _buildAssignment(
          id: const AssignmentId('00000000-0000-4000-8000-000000000222'),
          householdId: harness.householdId,
          slot: const MealSlot(DayOfWeek.thursday, MealSlotType.dinner),
          recipeId: harness.recipeAId,
          multiplier: Multiplier.doubleBatch,
          memberIds: {harness.memberAId, harness.memberBId},
          createdAt: DateTime.utc(2026, 12, 30, 12, 1),
        );

        await Future<void>.delayed(Duration.zero);
        await harness.repository.addDishAssignment(a1);
        await Future<void>.delayed(Duration.zero);
        await harness.repository.addDishAssignment(a2);
        await Future<void>.delayed(Duration.zero);
        await harness.repository.removeDishAssignment(
          householdId: harness.householdId,
          assignmentId: a1.id,
        );
        await Future<void>.delayed(Duration.zero);

        final stillInUse = await harness.usageQuery.isRecipeInActiveMenu(
          householdId: harness.householdId,
          recipeId: harness.recipeAId,
        );
        expect(
          (stillInUse as Success<bool, InfrastructureFailure>).value,
          isTrue,
        );

        await harness.repository.removeDishAssignment(
          householdId: harness.householdId,
          assignmentId: a2.id,
        );

        final finalUsage = await harness.usageQuery.isRecipeInActiveMenu(
          householdId: harness.householdId,
          recipeId: harness.recipeAId,
        );
        expect(
          (finalUsage as Success<bool, InfrastructureFailure>).value,
          isFalse,
        );

        expect(await usageStream, [false, true, false]);
      },
    );
  });
}
