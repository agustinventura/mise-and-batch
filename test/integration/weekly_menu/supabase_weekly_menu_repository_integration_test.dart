@Tags(['integration'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';
import 'package:mise_and_batch/src/weekly_menu/infrastructure/supabase_weekly_menu_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/contracts/weekly_menu_repository_contract.dart';
import '../../helpers/fakes/fake_diagnostic_logger.dart';

DishAssignment _buildAssignment({
  required AssignmentId id,
  required HouseholdId householdId,
  required MealSlot slot,
  required RecipeId recipeId,
  required Multiplier multiplier,
  required Set<MemberId> memberIds,
  DateTime? createdAt,
}) {
  final result = DishAssignment.create(
    id: id,
    householdId: householdId,
    slot: slot,
    recipeId: recipeId,
    multiplier: multiplier,
    assignedMemberIds: memberIds,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 30, 12),
  );
  return (result as Success<DishAssignment, WeeklyMenuFailure>).value;
}

Future<void> _seedRecipe(
  SupabaseClient client, {
  required HouseholdId householdId,
  required RecipeId recipeId,
  required String ingredientId,
  required String title,
}) async {
  await client.rpc<void>(
    'save_recipe_with_ingredients',
    params: {
      'p_id': recipeId.value,
      'p_household_id': householdId.value,
      'p_title': title,
      'p_instructions': '',
      'p_meal_slots': const ['desayuno', 'almuerzo', 'merienda', 'cena'],
      'p_ingredients': [
        {
          'id': ingredientId,
          'name': 'Ingrediente base',
          'canonical_unit': 'gramos',
          'quantity': '100.0000',
        },
      ],
    },
  );
}

Future<void> _cleanLocalData(
  SupabaseClient client,
  HouseholdId householdId,
) async {
  await client
      .from('dish_assignments')
      .delete()
      .eq('household_id', householdId.value);
  await client.from('recipes').delete().eq('household_id', householdId.value);
}

void main() {
  const localHouseholdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const memberAId = MemberId('22222222-2222-4222-8222-222222222221');
  const memberBId = MemberId('22222222-2222-4222-8222-222222222222');
  const recipeAId = RecipeId('00000000-0000-4000-8000-000000000101');
  const recipeBId = RecipeId('00000000-0000-4000-8000-000000000102');
  const ingredientAId = '00000000-0000-4000-8000-000000000111';
  const ingredientBId = '00000000-0000-4000-8000-000000000112';

  const otherHouseholdId = HouseholdId('99999999-9999-4999-8999-999999999999');
  const otherMemberId = MemberId('99999999-9999-4999-8999-999999999991');
  const otherEmail = 'rls-other@miseandbatch.local';
  const otherPassword = 'local-rls-other-pass-2026';

  late AppConfig config;

  setUpAll(() {
    final configResult = AppConfig.fromEnvironment();
    expect(
      configResult,
      isA<Success<AppConfig, String>>(),
      reason:
          'Ejecuta con --dart-define-from-file=config/supabase-credentials.local.json '
          'y --dart-define-from-file=config/bootstrap.local.json',
    );
    config = (configResult as Success<AppConfig, String>).value;
  });

  Future<
    ({
      SupabaseClient client,
      SupabaseSyncStatusController syncController,
      FakeDiagnosticLogger logger,
      SupabaseWeeklyMenuRepository repository,
      Future<void> Function() dispose,
    })
  >
  createAuthenticatedHarness({
    required String email,
    required String password,
    SyncConnectionState initialSyncState = SyncConnectionState.offline,
  }) async {
    final client = SupabaseClient(
      config.supabaseUrl,
      config.supabaseAnonKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.signInWithPassword(email: email, password: password);
    final syncController = SupabaseSyncStatusController(
      initialState: initialSyncState,
    );
    final logger = FakeDiagnosticLogger();
    final repository = SupabaseWeeklyMenuRepository(
      client: client,
      syncStatusController: syncController,
      logger: logger,
    );

    return (
      client: client,
      syncController: syncController,
      logger: logger,
      repository: repository,
      dispose: () async {
        await syncController.dispose();
        await client.dispose();
      },
    );
  }

  runWeeklyMenuRepositoryContractTests(
    description: 'SupabaseWeeklyMenuRepository',
    setUpHarness: () async {
      final h = await createAuthenticatedHarness(
        email: config.bootstrapTechEmail,
        password: config.bootstrapTechPassword,
      );
      await _cleanLocalData(h.client, localHouseholdId);
      await _seedRecipe(
        h.client,
        householdId: localHouseholdId,
        recipeId: recipeAId,
        ingredientId: ingredientAId,
        title: 'Receta A contrato',
      );
      await _seedRecipe(
        h.client,
        householdId: localHouseholdId,
        recipeId: recipeBId,
        ingredientId: ingredientBId,
        title: 'Receta B contrato',
      );
      return (
        repository: h.repository,
        usageQuery: h.repository,
        householdId: localHouseholdId,
        memberAId: memberAId,
        memberBId: memberBId,
        recipeAId: recipeAId,
        recipeBId: recipeBId,
        dispose: () async {
          await _cleanLocalData(h.client, localHouseholdId);
          await h.dispose();
        },
      );
    },
  );

  group(
    'SupabaseWeeklyMenuRepository integración BD, Realtime y RLS (Nivel 3)',
    () {
      test(
        'sincroniza apilado y retiro vía Realtime entre 2 clientes autenticados',
        () async {
          final clientA = await createAuthenticatedHarness(
            email: config.bootstrapTechEmail,
            password: config.bootstrapTechPassword,
            initialSyncState: SyncConnectionState.reconnecting,
          );
          final clientB = await createAuthenticatedHarness(
            email: config.bootstrapTechEmail,
            password: config.bootstrapTechPassword,
          );
          await _cleanLocalData(clientA.client, localHouseholdId);
          await _seedRecipe(
            clientA.client,
            householdId: localHouseholdId,
            recipeId: recipeAId,
            ingredientId: ingredientAId,
            title: 'Receta Realtime',
          );
          addTearDown(() async {
            await _cleanLocalData(clientA.client, localHouseholdId);
            await clientB.dispose();
            await clientA.dispose();
          });

          const slot = MealSlot(DayOfWeek.monday, MealSlotType.lunch);
          const a1Id = AssignmentId('00000000-0000-4000-8000-000000000301');
          const a2Id = AssignmentId('00000000-0000-4000-8000-000000000302');

          final initialMenuArrived = Completer<void>();
          final firstAddArrived = Completer<void>();
          final stackedAddArrived = Completer<void>();
          final partialRemoveArrived = Completer<void>();
          final finalRemoveArrived = Completer<void>();

          final initialUsageFalse = Completer<void>();
          final usageBecameTrue = Completer<void>();
          final usageBecameFalse = Completer<void>();

          final connectedFuture = clientA.syncController
              .watchConnectionState()
              .firstWhere((s) => s == SyncConnectionState.connected)
              .timeout(const Duration(seconds: 6));

          ActiveWeeklyMenu? stackedSnapshot;
          final menuSub = clientA.repository
              .watchActiveMenu(localHouseholdId)
              .listen((menu) {
                if (!initialMenuArrived.isCompleted) {
                  initialMenuArrived.complete();
                } else if (!firstAddArrived.isCompleted &&
                    menu.assignments.length == 1 &&
                    menu.assignments.single.id == a1Id) {
                  firstAddArrived.complete();
                } else if (!stackedAddArrived.isCompleted &&
                    menu.assignments.length == 2) {
                  stackedSnapshot = menu;
                  stackedAddArrived.complete();
                } else if (!partialRemoveArrived.isCompleted &&
                    stackedAddArrived.isCompleted &&
                    menu.assignments.length == 1 &&
                    menu.assignments.single.id == a2Id) {
                  partialRemoveArrived.complete();
                } else if (!finalRemoveArrived.isCompleted &&
                    partialRemoveArrived.isCompleted &&
                    menu.assignments.isEmpty) {
                  finalRemoveArrived.complete();
                }
              });
          addTearDown(menuSub.cancel);

          final usageSub = clientA.repository
              .watchIsRecipeInActiveMenu(
                householdId: localHouseholdId,
                recipeId: recipeAId,
              )
              .listen((inUse) {
                if (!initialUsageFalse.isCompleted && !inUse) {
                  initialUsageFalse.complete();
                } else if (!usageBecameTrue.isCompleted &&
                    initialUsageFalse.isCompleted &&
                    inUse) {
                  usageBecameTrue.complete();
                } else if (!usageBecameFalse.isCompleted &&
                    usageBecameTrue.isCompleted &&
                    !inUse) {
                  usageBecameFalse.complete();
                }
              });
          addTearDown(usageSub.cancel);

          await Future.wait([
            connectedFuture,
            initialMenuArrived.future.timeout(const Duration(seconds: 6)),
            initialUsageFalse.future.timeout(const Duration(seconds: 6)),
          ]);

          final a1 = _buildAssignment(
            id: a1Id,
            householdId: localHouseholdId,
            slot: slot,
            recipeId: recipeAId,
            multiplier: Multiplier.single,
            memberIds: {memberAId},
          );
          final a2 = _buildAssignment(
            id: a2Id,
            householdId: localHouseholdId,
            slot: slot,
            recipeId: recipeAId,
            multiplier: Multiplier.doubleBatch,
            memberIds: {memberAId, memberBId},
          );

          await clientB.repository.addDishAssignment(a1);
          await Future.wait([
            firstAddArrived.future.timeout(const Duration(seconds: 6)),
            usageBecameTrue.future.timeout(const Duration(seconds: 6)),
          ]);

          await clientB.repository.addDishAssignment(a2);
          await stackedAddArrived.future.timeout(const Duration(seconds: 6));

          final stackedItems = stackedSnapshot!.assignmentsFor(slot);
          expect(stackedItems.map((e) => e.id).toSet(), {a1Id, a2Id});
          expect(
            stackedItems.firstWhere((e) => e.id == a2Id).multiplier,
            Multiplier.doubleBatch,
          );
          expect(
            stackedItems.firstWhere((e) => e.id == a2Id).assignedMemberIds,
            {memberAId, memberBId},
          );

          await clientB.repository.removeDishAssignment(
            householdId: localHouseholdId,
            assignmentId: a1Id,
          );
          await partialRemoveArrived.future.timeout(const Duration(seconds: 6));

          await clientB.repository.removeDishAssignment(
            householdId: localHouseholdId,
            assignmentId: a2Id,
          );
          await Future.wait([
            finalRemoveArrived.future.timeout(const Duration(seconds: 6)),
            usageBecameFalse.future.timeout(const Duration(seconds: 6)),
          ]);
        },
      );

      test(
        'validaciones SQL/RPC rechazan miembros vacíos, FKs inválidas y CHECKs',
        () async {
          final h = await createAuthenticatedHarness(
            email: config.bootstrapTechEmail,
            password: config.bootstrapTechPassword,
          );
          await _cleanLocalData(h.client, localHouseholdId);
          await _seedRecipe(
            h.client,
            householdId: localHouseholdId,
            recipeId: recipeAId,
            ingredientId: ingredientAId,
            title: 'Receta validación',
          );
          addTearDown(() async {
            await _cleanLocalData(h.client, localHouseholdId);
            await h.dispose();
          });

          // Dominio impide construir DishAssignment vacío; RPC valida 22023.
          final domainEmpty = DishAssignment.create(
            id: const AssignmentId('00000000-0000-4000-8000-000000000401'),
            householdId: localHouseholdId,
            slot: const MealSlot(DayOfWeek.monday, MealSlotType.lunch),
            recipeId: recipeAId,
            multiplier: Multiplier.single,
            assignedMemberIds: const {},
            createdAt: DateTime.utc(2026, 12, 30, 12),
          );
          expect(
            domainEmpty,
            isA<Failure<DishAssignment, WeeklyMenuFailure>>(),
          );
          expect(
            (domainEmpty as Failure<DishAssignment, WeeklyMenuFailure>).error,
            isA<EmptyAssignedMembers>(),
          );

          await expectLater(
            h.client.rpc<void>(
              'add_dish_assignment_with_members',
              params: {
                'p_id': '00000000-0000-4000-8000-000000000401',
                'p_household_id': localHouseholdId.value,
                'p_day_of_week': 1,
                'p_meal_slot': 'almuerzo',
                'p_recipe_id': recipeAId.value,
                'p_multiplier': '1.0',
                'p_member_ids': const <String>[],
              },
            ),
            throwsA(
              isA<PostgrestException>().having((e) => e.code, 'code', '22023'),
            ),
          );

          // 23503 receta inexistente -> RecipeNotFoundForAssignment.
          const missingRecipeId = RecipeId(
            '00000000-0000-4000-8000-000000000998',
          );
          final missingRecipeResult = await h.repository.addDishAssignment(
            _buildAssignment(
              id: const AssignmentId('00000000-0000-4000-8000-000000000402'),
              householdId: localHouseholdId,
              slot: const MealSlot(DayOfWeek.tuesday, MealSlotType.dinner),
              recipeId: missingRecipeId,
              multiplier: Multiplier.single,
              memberIds: {memberAId},
            ),
          );
          expect(
            missingRecipeResult,
            isA<Failure<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
          );
          final recipeErr =
              (missingRecipeResult
                      as Failure<DishAssignment, AppFailure<WeeklyMenuFailure>>)
                  .error;
          expect(recipeErr, isA<BusinessFailure<WeeklyMenuFailure>>());
          expect(
            (recipeErr as BusinessFailure<WeeklyMenuFailure>).failure,
            isA<RecipeNotFoundForAssignment>().having(
              (f) => f.recipeId,
              'recipeId',
              missingRecipeId,
            ),
          );

          // 23503 miembro ajeno al hogar -> AssignedMemberNotInHousehold.
          final foreignMemberResult = await h.repository.addDishAssignment(
            _buildAssignment(
              id: const AssignmentId('00000000-0000-4000-8000-000000000403'),
              householdId: localHouseholdId,
              slot: const MealSlot(DayOfWeek.wednesday, MealSlotType.breakfast),
              recipeId: recipeAId,
              multiplier: Multiplier.half,
              memberIds: {otherMemberId},
            ),
          );
          expect(
            foreignMemberResult,
            isA<Failure<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
          );
          final memberErr =
              (foreignMemberResult
                      as Failure<DishAssignment, AppFailure<WeeklyMenuFailure>>)
                  .error;
          expect(memberErr, isA<BusinessFailure<WeeklyMenuFailure>>());
          expect(
            (memberErr as BusinessFailure<WeeklyMenuFailure>).failure,
            isA<AssignedMemberNotInHousehold>().having(
              (f) => f.memberId,
              'memberId',
              otherMemberId,
            ),
          );

          // 23514 day_of_week inválido (0 y 8).
          for (final invalidDay in const [0, 8]) {
            await expectLater(
              h.client.rpc<void>(
                'add_dish_assignment_with_members',
                params: {
                  'p_id': '00000000-0000-4000-8000-000000000404',
                  'p_household_id': localHouseholdId.value,
                  'p_day_of_week': invalidDay,
                  'p_meal_slot': 'almuerzo',
                  'p_recipe_id': recipeAId.value,
                  'p_multiplier': '1.0',
                  'p_member_ids': [memberAId.value],
                },
              ),
              throwsA(
                isA<PostgrestException>().having(
                  (e) => e.code,
                  'code',
                  '23514',
                ),
              ),
            );
          }

          // 23514 multiplier inválido (1.5).
          await expectLater(
            h.client.rpc<void>(
              'add_dish_assignment_with_members',
              params: {
                'p_id': '00000000-0000-4000-8000-000000000405',
                'p_household_id': localHouseholdId.value,
                'p_day_of_week': 1,
                'p_meal_slot': 'almuerzo',
                'p_recipe_id': recipeAId.value,
                'p_multiplier': '1.5',
                'p_member_ids': [memberAId.value],
              },
            ),
            throwsA(
              isA<PostgrestException>().having((e) => e.code, 'code', '23514'),
            ),
          );
        },
      );

      test(
        'aislamiento RLS bloquea lectura, escritura y borrado cruzados',
        () async {
          final primary = await createAuthenticatedHarness(
            email: config.bootstrapTechEmail,
            password: config.bootstrapTechPassword,
          );
          final secondary = await createAuthenticatedHarness(
            email: otherEmail,
            password: otherPassword,
          );
          await _cleanLocalData(primary.client, localHouseholdId);
          await _seedRecipe(
            primary.client,
            householdId: localHouseholdId,
            recipeId: recipeAId,
            ingredientId: ingredientAId,
            title: 'Receta privada',
          );
          addTearDown(() async {
            await _cleanLocalData(primary.client, localHouseholdId);
            await secondary.dispose();
            await primary.dispose();
          });

          const assignmentId = AssignmentId(
            '00000000-0000-4000-8000-000000000501',
          );
          final assignment = _buildAssignment(
            id: assignmentId,
            householdId: localHouseholdId,
            slot: const MealSlot(DayOfWeek.friday, MealSlotType.lunch),
            recipeId: recipeAId,
            multiplier: Multiplier.single,
            memberIds: {memberAId},
          );
          expect(
            await primary.repository.addDishAssignment(assignment),
            isA<Success<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
          );

          final secondaryReadsPrimary = await secondary.repository
              .getActiveMenu(localHouseholdId);
          expect(
            (secondaryReadsPrimary
                    as Success<ActiveWeeklyMenu, InfrastructureFailure>)
                .value
                .assignments,
            isEmpty,
          );

          final primaryReadsOther = await primary.repository.getActiveMenu(
            otherHouseholdId,
          );
          expect(
            (primaryReadsOther
                    as Success<ActiveWeeklyMenu, InfrastructureFailure>)
                .value
                .assignments,
            isEmpty,
          );

          final secondaryUsageCheck = await secondary.repository
              .isRecipeInActiveMenu(
                householdId: localHouseholdId,
                recipeId: recipeAId,
              );
          expect(
            (secondaryUsageCheck as Success<bool, InfrastructureFailure>).value,
            isFalse,
          );

          final secondaryAdd = await secondary.repository.addDishAssignment(
            _buildAssignment(
              id: const AssignmentId('00000000-0000-4000-8000-000000000502'),
              householdId: localHouseholdId,
              slot: const MealSlot(DayOfWeek.saturday, MealSlotType.dinner),
              recipeId: recipeAId,
              multiplier: Multiplier.single,
              memberIds: {memberAId},
            ),
          );
          expect(
            secondaryAdd,
            isA<Failure<DishAssignment, AppFailure<WeeklyMenuFailure>>>(),
          );
          final addErr =
              (secondaryAdd
                      as Failure<DishAssignment, AppFailure<WeeklyMenuFailure>>)
                  .error;
          expect(addErr, isA<InfraFailure<WeeklyMenuFailure>>());
          expect(
            (addErr as InfraFailure<WeeklyMenuFailure>).failure,
            isA<SyncOperationFailed>().having((f) => f.code, 'code', '42501'),
          );

          final secondaryDelete = await secondary.repository
              .removeDishAssignment(
                householdId: localHouseholdId,
                assignmentId: assignmentId,
              );
          expect(
            secondaryDelete,
            isA<Failure<Unit, AppFailure<WeeklyMenuFailure>>>(),
          );
          final deleteErr =
              (secondaryDelete as Failure<Unit, AppFailure<WeeklyMenuFailure>>)
                  .error;
          expect(deleteErr, isA<BusinessFailure<WeeklyMenuFailure>>());
          expect(
            (deleteErr as BusinessFailure<WeeklyMenuFailure>).failure,
            isA<AssignmentNotFound>().having(
              (f) => f.assignmentId,
              'assignmentId',
              assignmentId,
            ),
          );

          final stillThere = await primary.repository.getActiveMenu(
            localHouseholdId,
          );
          expect(
            (stillThere as Success<ActiveWeeklyMenu, InfrastructureFailure>)
                .value
                .assignments
                .map((a) => a.id)
                .toList(),
            [assignmentId],
          );
        },
      );
    },
  );
}
