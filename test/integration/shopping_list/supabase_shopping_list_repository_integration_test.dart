@Tags(['integration'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/shopping_list/infrastructure/supabase_shopping_list_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/contracts/shopping_list_repository_contract.dart';
import '../../helpers/fakes/fake_diagnostic_logger.dart';

Quantity _qty(String raw) =>
    (Quantity.parse(raw) as Success<Quantity, QuantityFailure>).value;

FreeShoppingItem _freeItem(String id, HouseholdId householdId, String name) {
  final result = FreeShoppingItem.create(
    id: ShoppingItemId(id),
    householdId: householdId,
    displayName: name,
    createdAt: DateTime.utc(2026, 12, 31, 12),
  );
  return (result as Success<FreeShoppingItem, ShoppingListFailure>).value;
}

MenuShoppingItem _menuItem(
  String id,
  HouseholdId householdId,
  String name,
  CanonicalUnit unit,
  String? rawQuantity,
) {
  final result = MenuShoppingItem.create(
    id: ShoppingItemId(id),
    householdId: householdId,
    displayName: name,
    unit: unit,
    quantity: rawQuantity == null ? null : _qty(rawQuantity),
    createdAt: DateTime.utc(2026, 12, 31, 12),
  );
  return (result as Success<MenuShoppingItem, ShoppingListFailure>).value;
}

Future<void> _cleanLocalData(
  SupabaseClient client,
  HouseholdId householdId,
) async {
  await client
      .from('shopping_list_items')
      .delete()
      .eq('household_id', householdId.value);
  await client
      .from('dish_assignments')
      .delete()
      .eq('household_id', householdId.value);
  await client.from('recipes').delete().eq('household_id', householdId.value);
}

void main() {
  const localHouseholdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const memberAId = MemberId('22222222-2222-4222-8222-222222222221');
  const otherHouseholdId = HouseholdId('99999999-9999-4999-8999-999999999999');
  const otherEmail = 'rls-other@miseandbatch.local';
  const otherPassword = 'local-rls-other-pass-2026';

  late AppConfig config;

  setUpAll(() {
    final configResult = AppConfig.fromEnvironment();
    expect(configResult, isA<Success<AppConfig, String>>());
    config = (configResult as Success<AppConfig, String>).value;
  });

  Future<
    ({
      SupabaseClient client,
      SupabaseSyncStatusController syncController,
      FakeDiagnosticLogger logger,
      SupabaseShoppingListRepository repository,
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
    final repository = SupabaseShoppingListRepository(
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

  runShoppingListRepositoryContractTests(
    description: 'SupabaseShoppingListRepository',
    setUpHarness: () async {
      final h = await createAuthenticatedHarness(
        email: config.bootstrapTechEmail,
        password: config.bootstrapTechPassword,
      );
      await _cleanLocalData(h.client, localHouseholdId);
      return (
        repository: h.repository,
        householdId: localHouseholdId,
        dispose: () async {
          await _cleanLocalData(h.client, localHouseholdId);
          await h.dispose();
        },
      );
    },
  );

  group('SupabaseShoppingListRepository integración BD, Realtime y RLS (Nivel 3)', () {
    test(
      'resetActiveMenuAndClearPurchased vacía dish_assignments en BD y limpia solo comprados',
      () async {
        final h = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        await _cleanLocalData(h.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalData(h.client, localHouseholdId);
          await h.dispose();
        });

        const recipeId = RecipeId('00000000-0000-4000-8000-000000000701');
        await h.client.rpc<void>(
          'save_recipe_with_ingredients',
          params: {
            'p_id': recipeId.value,
            'p_household_id': localHouseholdId.value,
            'p_title': 'Receta ciclo',
            'p_instructions': '',
            'p_meal_slots': const ['almuerzo'],
            'p_ingredients': const [
              {
                'id': '00000000-0000-4000-8000-000000000711',
                'name': 'Arroz',
                'canonical_unit': 'gramos',
                'quantity': '300.0000',
              },
            ],
          },
        );
        await h.client.rpc<void>(
          'add_dish_assignment_with_members',
          params: {
            'p_id': '00000000-0000-4000-8000-000000000721',
            'p_household_id': localHouseholdId.value,
            'p_day_of_week': 1,
            'p_meal_slot': 'almuerzo',
            'p_recipe_id': recipeId.value,
            'p_multiplier': '1.0',
            'p_member_ids': [memberAId.value],
          },
        );

        final boughtMenu = _menuItem(
          '00000000-0000-4000-8000-000000000731',
          localHouseholdId,
          'Arroz',
          CanonicalUnit.grams,
          '300',
        );
        final pendingFree = _freeItem(
          '00000000-0000-4000-8000-000000000732',
          localHouseholdId,
          'Papel',
        );
        await h.repository.replacePendingMenuItems(
          householdId: localHouseholdId,
          newPendingItems: [boughtMenu],
        );
        await h.repository.addFreeItem(pendingFree);
        await h.repository.setItemPurchased(
          householdId: localHouseholdId,
          itemId: boughtMenu.id,
          isPurchased: true,
        );

        expect(
          await h.repository.resetActiveMenuAndClearPurchased(localHouseholdId),
          isA<Success<Unit, InfrastructureFailure>>(),
        );

        final assignmentsLeft = await h.client
            .from('dish_assignments')
            .select('id')
            .eq('household_id', localHouseholdId.value);
        expect(assignmentsLeft, isEmpty);

        final afterList =
            (await h.repository.getShoppingList(localHouseholdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        expect(afterList.items.map((e) => e.id).toList(), [pendingFree.id]);
      },
    );

    test(
      'CU-08.2: tachado simultáneo en 2 clientes conserva ambos marcados y sincroniza Realtime',
      () async {
        final clientA = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
          initialSyncState: SyncConnectionState.reconnecting,
        );
        final clientB = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
          initialSyncState: SyncConnectionState.reconnecting,
        );
        await _cleanLocalData(clientA.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalData(clientA.client, localHouseholdId);
          await clientB.dispose();
          await clientA.dispose();
        });

        final tomatoes = _freeItem(
          '00000000-0000-4000-8000-000000000801',
          localHouseholdId,
          'Tomates',
        );
        final paper = _freeItem(
          '00000000-0000-4000-8000-000000000802',
          localHouseholdId,
          'Papel higiénico',
        );
        await clientA.repository.addFreeItem(tomatoes);
        await clientA.repository.addFreeItem(paper);

        final aBothPurchased = Completer<void>();
        final bBothPurchased = Completer<void>();
        final aInitial = Completer<void>();
        final bInitial = Completer<void>();

        final aConnected = clientA.syncController
            .watchConnectionState()
            .firstWhere((s) => s == SyncConnectionState.connected)
            .timeout(const Duration(seconds: 6));
        final bConnected = clientB.syncController
            .watchConnectionState()
            .firstWhere((s) => s == SyncConnectionState.connected)
            .timeout(const Duration(seconds: 6));

        final subA = clientA.repository
            .watchShoppingList(localHouseholdId)
            .listen((list) {
              if (!aInitial.isCompleted && list.items.length == 2) {
                aInitial.complete();
              }
              if (!aBothPurchased.isCompleted &&
                  list.purchasedItems.length == 2) {
                aBothPurchased.complete();
              }
            });
        final subB = clientB.repository
            .watchShoppingList(localHouseholdId)
            .listen((list) {
              if (!bInitial.isCompleted && list.items.length == 2) {
                bInitial.complete();
              }
              if (!bBothPurchased.isCompleted &&
                  list.purchasedItems.length == 2) {
                bBothPurchased.complete();
              }
            });
        addTearDown(() async {
          await subA.cancel();
          await subB.cancel();
        });

        await Future.wait([
          aConnected,
          bConnected,
          aInitial.future.timeout(const Duration(seconds: 6)),
          bInitial.future.timeout(const Duration(seconds: 6)),
        ]);

        final results = await Future.wait([
          clientA.repository.setItemPurchased(
            householdId: localHouseholdId,
            itemId: tomatoes.id,
            isPurchased: true,
          ),
          clientB.repository.setItemPurchased(
            householdId: localHouseholdId,
            itemId: paper.id,
            isPurchased: true,
          ),
        ]);
        for (final r in results) {
          expect(r, isA<Success<Unit, AppFailure<ShoppingListFailure>>>());
        }

        await Future.wait([
          aBothPurchased.future.timeout(const Duration(seconds: 6)),
          bBothPurchased.future.timeout(const Duration(seconds: 6)),
        ]);
      },
    );

    test(
      'guarda concurrente: ajustar ítem marcado como comprado en otro cliente devuelve CannotAdjustPurchasedItem',
      () async {
        final clientA = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        final clientB = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        await _cleanLocalData(clientA.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalData(clientA.client, localHouseholdId);
          await clientB.dispose();
          await clientA.dispose();
        });

        final rice = _menuItem(
          '00000000-0000-4000-8000-000000000811',
          localHouseholdId,
          'Arroz',
          CanonicalUnit.kilograms,
          '1.2',
        );
        await clientA.repository.replacePendingMenuItems(
          householdId: localHouseholdId,
          newPendingItems: [rice],
        );
        await clientB.repository.setItemPurchased(
          householdId: localHouseholdId,
          itemId: rice.id,
          isPurchased: true,
        );

        final result = await clientA.repository.adjustPendingMenuItemQuantity(
          householdId: localHouseholdId,
          itemId: rice.id,
          newQuantity: _qty('800'),
          newUnit: CanonicalUnit.grams,
        );
        expect(
          ((result as Failure<Unit, AppFailure<ShoppingListFailure>>).error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<CannotAdjustPurchasedItem>(),
        );
      },
    );

    test(
      'restricciones SQL CHECK (23514) y aislamiento RLS bloquean datos y accesos inválidos',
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
        addTearDown(() async {
          await _cleanLocalData(primary.client, localHouseholdId);
          await secondary.dispose();
          await primary.dispose();
        });

        // CHECK 23514: ítem libre con unidad o cantidad
        await expectLater(
          primary.client.from('shopping_list_items').insert({
            'household_id': localHouseholdId.value,
            'origin': 'free',
            'display_name': 'Papel',
            'canonical_unit': 'unidades',
            'quantity': '1.0000',
          }),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '23514'),
          ),
        );

        // CHECK 23514: ítem menú al_gusto con cantidad
        await expectLater(
          primary.client.from('shopping_list_items').insert({
            'household_id': localHouseholdId.value,
            'origin': 'menu',
            'display_name': 'Sal',
            'canonical_unit': 'al_gusto',
            'quantity': '1.0000',
          }),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '23514'),
          ),
        );

        // CHECK 23514: ítem menú numérico con cantidad <= 0
        await expectLater(
          primary.client.from('shopping_list_items').insert({
            'household_id': localHouseholdId.value,
            'origin': 'menu',
            'display_name': 'Harina',
            'canonical_unit': 'gramos',
            'quantity': '0.0000',
          }),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '23514'),
          ),
        );

        // Aislamiento RLS contra hogar secundario
        final item = _freeItem(
          '00000000-0000-4000-8000-000000000821',
          localHouseholdId,
          'Detergente privado',
        );
        await primary.repository.addFreeItem(item);

        final secondaryReadsPrimary = await secondary.repository
            .getShoppingList(localHouseholdId);
        expect(
          (secondaryReadsPrimary
                  as Success<ShoppingList, InfrastructureFailure>)
              .value
              .items,
          isEmpty,
        );

        final primaryReadsOther = await primary.repository.getShoppingList(
          otherHouseholdId,
        );
        expect(
          (primaryReadsOther as Success<ShoppingList, InfrastructureFailure>)
              .value
              .items,
          isEmpty,
        );

        final secondaryWrite = await secondary.repository.addFreeItem(
          _freeItem(
            '00000000-0000-4000-8000-000000000822',
            localHouseholdId,
            'Intruso',
          ),
        );
        expect(
          ((secondaryWrite as Failure<FreeShoppingItem, InfrastructureFailure>)
                      .error
                  as SyncOperationFailed)
              .code,
          '42501',
        );

        final secondaryDelete = await secondary.repository.deleteFreeItem(
          householdId: localHouseholdId,
          itemId: item.id,
        );
        expect(
          ((secondaryDelete as Failure<Unit, AppFailure<ShoppingListFailure>>)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<ShoppingItemNotFound>(),
        );
      },
    );
  });
}
