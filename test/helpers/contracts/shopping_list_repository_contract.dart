import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

Quantity _qty(String raw) =>
    (Quantity.parse(raw) as Success<Quantity, QuantityFailure>).value;

MenuShoppingItem _menuItem({
  required String id,
  required HouseholdId householdId,
  required String name,
  required CanonicalUnit unit,
  String? rawQuantity,
  bool isPurchased = false,
}) {
  final result = MenuShoppingItem.create(
    id: ShoppingItemId(id),
    householdId: householdId,
    displayName: name,
    unit: unit,
    quantity: rawQuantity == null ? null : _qty(rawQuantity),
    isPurchased: isPurchased,
    createdAt: DateTime.utc(2026, 12, 30, 12),
  );
  return (result as Success<MenuShoppingItem, ShoppingListFailure>).value;
}

FreeShoppingItem _freeItem({
  required String id,
  required HouseholdId householdId,
  required String name,
  bool isPurchased = false,
}) {
  final result = FreeShoppingItem.create(
    id: ShoppingItemId(id),
    householdId: householdId,
    displayName: name,
    isPurchased: isPurchased,
    createdAt: DateTime.utc(2026, 12, 30, 12),
  );
  return (result as Success<FreeShoppingItem, ShoppingListFailure>).value;
}

void runShoppingListRepositoryContractTests({
  required String description,
  required Future<
    ({
      ShoppingListRepositoryPort repository,
      HouseholdId householdId,
      Future<void> Function() dispose,
    })
  >
  Function()
  setUpHarness,
}) {
  group('Contrato ShoppingListRepositoryPort ($description)', () {
    test(
      'inicia vacía, watchShoppingList emite instantánea inicial y cambios reactivos',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final initial = await harness.repository.getShoppingList(
          harness.householdId,
        );
        expect(initial, isA<Success<ShoppingList, InfrastructureFailure>>());
        expect(
          (initial as Success<ShoppingList, InfrastructureFailure>).value.items,
          isEmpty,
        );

        final free = _freeItem(
          id: '00000000-0000-4000-8000-000000000601',
          householdId: harness.householdId,
          name: 'Papel higiénico',
        );

        final streamFuture =
            harness.repository
                .watchShoppingList(harness.householdId)
                .take(3)
                .toList();

        await Future<void>.delayed(Duration.zero);
        await harness.repository.addFreeItem(free);
        await Future<void>.delayed(Duration.zero);
        await harness.repository.setItemPurchased(
          householdId: harness.householdId,
          itemId: free.id,
          isPurchased: true,
        );

        final emissions = await streamFuture;
        expect(emissions[0].items, isEmpty);
        expect(emissions[1].pendingItems.map((e) => e.id), [free.id]);
        expect(emissions[2].purchasedItems.map((e) => e.id), [free.id]);
      },
    );

    test(
      'replacePendingMenuItems depura menú obsoletos (pendientes y comprados), conserva comprados vigentes sin duplicar y respeta libres (C3.1)',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final tomatoBought = _menuItem(
          id: '00000000-0000-4000-8000-000000000611',
          householdId: harness.householdId,
          name: 'Tomate',
          unit: CanonicalUnit.kilograms,
          rawQuantity: '1',
        );
        final onionPending = _menuItem(
          id: '00000000-0000-4000-8000-000000000612',
          householdId: harness.householdId,
          name: 'Cebolla',
          unit: CanonicalUnit.units,
          rawQuantity: '2',
        );
        final pepperBought = _menuItem(
          id: '00000000-0000-4000-8000-000000000613',
          householdId: harness.householdId,
          name: 'Pimiento',
          unit: CanonicalUnit.units,
          rawQuantity: '1',
        );
        final cheeseGramsBought = _menuItem(
          id: '00000000-0000-4000-8000-000000000618',
          householdId: harness.householdId,
          name: 'Queso',
          unit: CanonicalUnit.grams,
          rawQuantity: '200',
        );
        final freePending = _freeItem(
          id: '00000000-0000-4000-8000-000000000614',
          householdId: harness.householdId,
          name: 'Papel higiénico',
        );
        final freeBought = _freeItem(
          id: '00000000-0000-4000-8000-000000000619',
          householdId: harness.householdId,
          name: 'Jabón',
        );

        expect(
          await harness.repository.replacePendingMenuItems(
            householdId: harness.householdId,
            newPendingItems: [
              tomatoBought,
              onionPending,
              pepperBought,
              cheeseGramsBought,
            ],
          ),
          isA<Success<Unit, InfrastructureFailure>>(),
        );
        expect(
          await harness.repository.addFreeItem(freePending),
          isA<Success<FreeShoppingItem, InfrastructureFailure>>(),
        );
        expect(
          await harness.repository.addFreeItem(freeBought),
          isA<Success<FreeShoppingItem, InfrastructureFailure>>(),
        );
        for (final id in [
          tomatoBought.id,
          pepperBought.id,
          cheeseGramsBought.id,
          freeBought.id,
        ]) {
          expect(
            await harness.repository.setItemPurchased(
              householdId: harness.householdId,
              itemId: id,
              isPurchased: true,
            ),
            isA<Success<Unit, AppFailure<ShoppingListFailure>>>(),
          );
        }

        // Nuevo menú:
        // - Tomate en misma familia (gramos vs kilos): comprado sigue sin duplicarse.
        // - Pimiento ausente: comprado obsoleto debe desaparecer.
        // - Cebolla ausente: pendiente obsoleto debe desaparecer.
        // - Queso cambia de magnitud (unidades vs gramos): comprado en gramos desaparece y entra unidades pendiente.
        // - Ajo nuevo: entra pendiente.
        final tomatoNew = _menuItem(
          id: '00000000-0000-4000-8000-000000000616',
          householdId: harness.householdId,
          name: ' tomate ',
          unit: CanonicalUnit.grams,
          rawQuantity: '500',
        );
        final cheeseUnitsNew = _menuItem(
          id: '00000000-0000-4000-8000-000000000617',
          householdId: harness.householdId,
          name: 'Queso',
          unit: CanonicalUnit.units,
          rawQuantity: '2',
        );
        final garlicNew = _menuItem(
          id: '00000000-0000-4000-8000-000000000615',
          householdId: harness.householdId,
          name: 'Ajo',
          unit: CanonicalUnit.units,
          rawQuantity: '3',
        );

        expect(
          await harness.repository.replacePendingMenuItems(
            householdId: harness.householdId,
            newPendingItems: [tomatoNew, cheeseUnitsNew, garlicNew],
          ),
          isA<Success<Unit, InfrastructureFailure>>(),
        );

        final afterRegen =
            (await harness.repository.getShoppingList(harness.householdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        expect(afterRegen.purchasedItems.map((e) => e.id).toSet(), {
          tomatoBought.id,
          freeBought.id,
        });
        expect(afterRegen.pendingItems.map((e) => e.id).toSet(), {
          garlicNew.id,
          cheeseUnitsNew.id,
          freePending.id,
        });

        // Reemplazo vacío limpia todos los ítems de menú (pendientes y comprados)
        // pero conserva ambos libres (pendiente y comprado).
        expect(
          await harness.repository.replacePendingMenuItems(
            householdId: harness.householdId,
            newPendingItems: const [],
          ),
          isA<Success<Unit, InfrastructureFailure>>(),
        );
        final afterEmpty =
            (await harness.repository.getShoppingList(harness.householdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        expect(afterEmpty.purchasedItems.map((e) => e.id).toList(), [
          freeBought.id,
        ]);
        expect(afterEmpty.pendingItems.map((e) => e.id).toList(), [
          freePending.id,
        ]);
      },
    );

    test(
      'deleteFreeItem elimina libres y rechaza ítems de menú o inexistentes',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final menu = _menuItem(
          id: '00000000-0000-4000-8000-000000000621',
          householdId: harness.householdId,
          name: 'Leche',
          unit: CanonicalUnit.liters,
          rawQuantity: '1',
        );
        final free = _freeItem(
          id: '00000000-0000-4000-8000-000000000622',
          householdId: harness.householdId,
          name: 'Leche',
        );
        await harness.repository.replacePendingMenuItems(
          householdId: harness.householdId,
          newPendingItems: [menu],
        );
        await harness.repository.addFreeItem(free);

        final deleteMenuResult = await harness.repository.deleteFreeItem(
          householdId: harness.householdId,
          itemId: menu.id,
        );
        expect(
          ((deleteMenuResult as Failure<Unit, AppFailure<ShoppingListFailure>>)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<CannotDeleteMenuItemAsFree>(),
        );

        final missingResult = await harness.repository.deleteFreeItem(
          householdId: harness.householdId,
          itemId: const ShoppingItemId('00000000-0000-4000-8000-000000000999'),
        );
        expect(
          ((missingResult as Failure<Unit, AppFailure<ShoppingListFailure>>)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<ShoppingItemNotFound>(),
        );

        expect(
          await harness.repository.deleteFreeItem(
            householdId: harness.householdId,
            itemId: free.id,
          ),
          isA<Success<Unit, AppFailure<ShoppingListFailure>>>(),
        );

        final after =
            (await harness.repository.getShoppingList(harness.householdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        expect(after.items.map((e) => e.id).toList(), [menu.id]);
      },
    );

    test(
      'setItemPurchased marca, desmarca y devuelve ShoppingItemNotFound si no existe',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final free = _freeItem(
          id: '00000000-0000-4000-8000-000000000631',
          householdId: harness.householdId,
          name: 'Detergente',
        );
        await harness.repository.addFreeItem(free);

        expect(
          await harness.repository.setItemPurchased(
            householdId: harness.householdId,
            itemId: free.id,
            isPurchased: true,
          ),
          isA<Success<Unit, AppFailure<ShoppingListFailure>>>(),
        );
        var list =
            (await harness.repository.getShoppingList(harness.householdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        expect(list.findById(free.id)?.isPurchased, isTrue);

        expect(
          await harness.repository.setItemPurchased(
            householdId: harness.householdId,
            itemId: free.id,
            isPurchased: false,
          ),
          isA<Success<Unit, AppFailure<ShoppingListFailure>>>(),
        );
        list =
            (await harness.repository.getShoppingList(harness.householdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        expect(list.findById(free.id)?.isPurchased, isFalse);

        final missing = await harness.repository.setItemPurchased(
          householdId: harness.householdId,
          itemId: const ShoppingItemId('00000000-0000-4000-8000-000000000998'),
          isPurchased: true,
        );
        expect(
          ((missing as Failure<Unit, AppFailure<ShoppingListFailure>>).error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<ShoppingItemNotFound>(),
        );
      },
    );

    test(
      'adjustPendingMenuItemQuantity actualiza pendiente numérico y rechaza comprado, libre, al_gusto o inexistente',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final rice = _menuItem(
          id: '00000000-0000-4000-8000-000000000641',
          householdId: harness.householdId,
          name: 'Arroz',
          unit: CanonicalUnit.kilograms,
          rawQuantity: '1.2',
        );
        final salt = _menuItem(
          id: '00000000-0000-4000-8000-000000000642',
          householdId: harness.householdId,
          name: 'Sal',
          unit: CanonicalUnit.toTaste,
        );
        final free = _freeItem(
          id: '00000000-0000-4000-8000-000000000643',
          householdId: harness.householdId,
          name: 'Servilletas',
        );

        await harness.repository.replacePendingMenuItems(
          householdId: harness.householdId,
          newPendingItems: [rice, salt],
        );
        await harness.repository.addFreeItem(free);

        expect(
          await harness.repository.adjustPendingMenuItemQuantity(
            householdId: harness.householdId,
            itemId: rice.id,
            newQuantity: _qty('800'),
            newUnit: CanonicalUnit.grams,
          ),
          isA<Success<Unit, AppFailure<ShoppingListFailure>>>(),
        );
        final afterAdjust =
            (await harness.repository.getShoppingList(harness.householdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        final updatedRice = afterAdjust.findById(rice.id) as MenuShoppingItem;
        expect(updatedRice.unit, CanonicalUnit.grams);
        expect(updatedRice.quantity, _qty('800'));

        final saltAdjust = await harness.repository
            .adjustPendingMenuItemQuantity(
              householdId: harness.householdId,
              itemId: salt.id,
              newQuantity: _qty('10'),
              newUnit: CanonicalUnit.grams,
            );
        expect(
          ((saltAdjust as Failure<Unit, AppFailure<ShoppingListFailure>>).error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<InvalidQuantityAdjustment>(),
        );

        final freeAdjust = await harness.repository
            .adjustPendingMenuItemQuantity(
              householdId: harness.householdId,
              itemId: free.id,
              newQuantity: _qty('2'),
              newUnit: CanonicalUnit.units,
            );
        expect(
          ((freeAdjust as Failure<Unit, AppFailure<ShoppingListFailure>>).error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<CannotAdjustFreeItem>(),
        );

        await harness.repository.setItemPurchased(
          householdId: harness.householdId,
          itemId: rice.id,
          isPurchased: true,
        );
        final purchasedAdjust = await harness.repository
            .adjustPendingMenuItemQuantity(
              householdId: harness.householdId,
              itemId: rice.id,
              newQuantity: _qty('500'),
              newUnit: CanonicalUnit.grams,
            );
        expect(
          ((purchasedAdjust as Failure<Unit, AppFailure<ShoppingListFailure>>)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<CannotAdjustPurchasedItem>(),
        );

        final missingAdjust = await harness.repository
            .adjustPendingMenuItemQuantity(
              householdId: harness.householdId,
              itemId: const ShoppingItemId(
                '00000000-0000-4000-8000-000000000997',
              ),
              newQuantity: _qty('1'),
              newUnit: CanonicalUnit.units,
            );
        expect(
          ((missingAdjust as Failure<Unit, AppFailure<ShoppingListFailure>>)
                      .error
                  as BusinessFailure<ShoppingListFailure>)
              .failure,
          isA<ShoppingItemNotFound>(),
        );
      },
    );

    test(
      'resetActiveMenuAndClearPurchased borra solo comprados (menú y libres) y conserva pendientes',
      () async {
        final harness = await setUpHarness();
        addTearDown(harness.dispose);

        final menuBought1 = _menuItem(
          id: '00000000-0000-4000-8000-000000000651',
          householdId: harness.householdId,
          name: 'Arroz',
          unit: CanonicalUnit.kilograms,
          rawQuantity: '1',
        );
        final menuBought2 = _menuItem(
          id: '00000000-0000-4000-8000-000000000652',
          householdId: harness.householdId,
          name: 'Tomate',
          unit: CanonicalUnit.grams,
          rawQuantity: '500',
        );
        final menuPending = _menuItem(
          id: '00000000-0000-4000-8000-000000000653',
          householdId: harness.householdId,
          name: 'Ajo',
          unit: CanonicalUnit.units,
          rawQuantity: '2',
        );
        final freeBought = _freeItem(
          id: '00000000-0000-4000-8000-000000000654',
          householdId: harness.householdId,
          name: 'Jabón',
        );
        final freePending = _freeItem(
          id: '00000000-0000-4000-8000-000000000655',
          householdId: harness.householdId,
          name: 'Papel higiénico',
        );

        await harness.repository.replacePendingMenuItems(
          householdId: harness.householdId,
          newPendingItems: [menuBought1, menuBought2, menuPending],
        );
        await harness.repository.addFreeItem(freeBought);
        await harness.repository.addFreeItem(freePending);

        await harness.repository.setItemPurchased(
          householdId: harness.householdId,
          itemId: menuBought1.id,
          isPurchased: true,
        );
        await harness.repository.setItemPurchased(
          householdId: harness.householdId,
          itemId: menuBought2.id,
          isPurchased: true,
        );
        await harness.repository.setItemPurchased(
          householdId: harness.householdId,
          itemId: freeBought.id,
          isPurchased: true,
        );

        expect(
          await harness.repository.resetActiveMenuAndClearPurchased(
            harness.householdId,
          ),
          isA<Success<Unit, InfrastructureFailure>>(),
        );

        final after =
            (await harness.repository.getShoppingList(harness.householdId)
                    as Success<ShoppingList, InfrastructureFailure>)
                .value;
        expect(after.purchasedItems, isEmpty);
        expect(after.pendingItems.map((e) => e.id).toSet(), {
          menuPending.id,
          freePending.id,
        });
      },
    );
  });
}
