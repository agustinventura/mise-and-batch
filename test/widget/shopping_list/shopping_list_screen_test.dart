import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/shopping_list_screen.dart';

import '../../helpers/fakes/fake_shopping_list_repository.dart';
import '../../helpers/fakes/fake_sync_status_port.dart';
import '../../helpers/fakes/sequential_id_generator.dart';

const HouseholdId _householdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);

Quantity _qty(String raw) =>
    (Quantity.parse(raw) as Success<Quantity, QuantityFailure>).value;

MenuShoppingItem _menuItem({
  required String id,
  required String name,
  required CanonicalUnit unit,
  String? rawQuantity,
  bool isPurchased = false,
}) {
  final result = MenuShoppingItem.create(
    id: ShoppingItemId(id),
    householdId: _householdId,
    displayName: name,
    unit: unit,
    quantity: rawQuantity == null ? null : _qty(rawQuantity),
    isPurchased: isPurchased,
    createdAt: DateTime.utc(2026, 12, 31, 10),
  );
  return (result as Success<MenuShoppingItem, ShoppingListFailure>).value;
}

FreeShoppingItem _freeItem({
  required String id,
  required String name,
  bool isPurchased = false,
}) {
  final result = FreeShoppingItem.create(
    id: ShoppingItemId(id),
    householdId: _householdId,
    displayName: name,
    isPurchased: isPurchased,
    createdAt: DateTime.utc(2026, 12, 31, 10),
  );
  return (result as Success<FreeShoppingItem, ShoppingListFailure>).value;
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required FakeShoppingListRepository repository,
  required FakeSyncStatusPort syncStatus,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        shoppingListHouseholdIdProvider.overrideWithValue(_householdId),
        shoppingListRepositoryPortProvider.overrideWithValue(repository),
        syncStatusPortProvider.overrideWithValue(syncStatus),
        idGeneratorPortProvider.overrideWithValue(SequentialIdGenerator()),
      ],
      child: const MaterialApp(home: ShoppingListScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'CU-07.1 / CU-07.2 / CU-07.3: alta rápida, no fusión con menú y borrado de ítem libre',
    (tester) async {
      final milkMenu = _menuItem(
        id: 'm-milk',
        name: 'Leche',
        unit: CanonicalUnit.liters,
        rawQuantity: '1',
      );
      final repository = FakeShoppingListRepository(initialItems: [milkMenu]);
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await syncStatus.dispose();
      });

      await _pumpScreen(tester, repository: repository, syncStatus: syncStatus);

      // Validación vacía
      await tester.tap(find.byKey(const ValueKey('add_free_item_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Escribe el nombre del producto antes de añadirlo.'),
        findsOneWidget,
      );

      // Alta de ítem libre homónimo a ítem de menú
      await tester.enterText(
        find.byKey(const ValueKey('free_item_input')),
        'Leche',
      );
      await tester.tap(find.byKey(const ValueKey('add_free_item_button')));
      await tester.pumpAndSettle();

      expect(find.text('Pendientes (2)'), findsOneWidget);
      expect(find.text('1 litro'), findsOneWidget);
      expect(find.text('Producto libre'), findsOneWidget);

      // Borrar el ítem libre deja intacto el ítem de menú
      await tester.tap(find.byTooltip('Eliminar Leche'));
      await tester.pumpAndSettle();
      expect(find.text('Pendientes (1)'), findsOneWidget);
      expect(find.text('Producto libre'), findsNothing);
      expect(find.text('1 litro'), findsOneWidget);
    },
  );

  testWidgets(
    'CU-08.1: marca y desmarca productos entre Pendientes y Comprados',
    (tester) async {
      final paper = _freeItem(id: 'f-paper', name: 'Papel higiénico');
      final repository = FakeShoppingListRepository(initialItems: [paper]);
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await syncStatus.dispose();
      });

      await _pumpScreen(tester, repository: repository, syncStatus: syncStatus);

      expect(find.text('Pendientes (1)'), findsOneWidget);
      expect(find.text('Comprados (0)'), findsNothing);

      await tester.tap(find.text('Papel higiénico'));
      await tester.pumpAndSettle();
      expect(find.text('Pendientes (0)'), findsOneWidget);
      expect(find.text('Comprados (1)'), findsOneWidget);

      await tester.tap(find.text('Papel higiénico'));
      await tester.pumpAndSettle();
      expect(find.text('Pendientes (1)'), findsOneWidget);
      expect(find.text('Comprados (1)'), findsNothing);
    },
  );

  testWidgets(
    'CU-10.1 / CU-10.2 / CU-10.3: ajuste métrico compatible, rechazo <=0 y bloqueo en al_gusto/comprados',
    (tester) async {
      final rice = _menuItem(
        id: 'm-rice',
        name: 'Arroz',
        unit: CanonicalUnit.kilograms,
        rawQuantity: '1,2',
      );
      final salt = _menuItem(
        id: 'm-salt',
        name: 'Sal',
        unit: CanonicalUnit.toTaste,
      );
      final boughtMilk = _menuItem(
        id: 'm-milk',
        name: 'Leche',
        unit: CanonicalUnit.liters,
        rawQuantity: '1',
        isPurchased: true,
      );

      final repository = FakeShoppingListRepository(
        initialItems: [rice, salt, boughtMilk],
      );
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await syncStatus.dispose();
      });

      await _pumpScreen(tester, repository: repository, syncStatus: syncStatus);

      // Solo Arroz tiene botón de ajuste
      expect(find.byKey(const ValueKey('adjust_item_m-rice')), findsOneWidget);
      expect(find.byKey(const ValueKey('adjust_item_m-salt')), findsNothing);
      expect(find.byKey(const ValueKey('adjust_item_m-milk')), findsNothing);

      // Abrir hoja de ajuste
      await tester.tap(find.byKey(const ValueKey('adjust_item_m-rice')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('adjust_unit_selector')),
        findsOneWidget,
      );

      // Cantidad inválida (0)
      await tester.enterText(
        find.byKey(const ValueKey('adjust_quantity_field')),
        '0',
      );
      await tester.tap(
        find.byKey(const ValueKey('save_quantity_adjustment_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Introduce una cantidad mayor que cero.'),
        findsOneWidget,
      );

      // Cantidad válida 0,8 kg -> se normaliza a 800 gramos
      await tester.enterText(
        find.byKey(const ValueKey('adjust_quantity_field')),
        '0,8',
      );
      await tester.tap(
        find.byKey(const ValueKey('save_quantity_adjustment_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('800 gramos'), findsOneWidget);
    },
  );

  testWidgets(
    'degradación ante falta de red: conserva texto, ofrece Reintentar y muestra SyncStatusBanner',
    (tester) async {
      final repository = FakeShoppingListRepository();
      final syncStatus = FakeSyncStatusPort();
      addTearDown(() async {
        await repository.dispose();
        await syncStatus.dispose();
      });

      await _pumpScreen(tester, repository: repository, syncStatus: syncStatus);

      syncStatus.emit(SyncConnectionState.offline);
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'Sin conexión — puedes consultar los datos, pero los cambios requieren señal',
        ),
        findsOneWidget,
      );

      repository.nextWriteFailure = const NetworkUnavailable();
      await tester.enterText(
        find.byKey(const ValueKey('free_item_input')),
        'Jabón',
      );
      await tester.tap(find.byKey(const ValueKey('add_free_item_button')));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('free_item_input')),
      );
      expect(field.controller?.text, 'Jabón');
      expect(find.text('Reintentar'), findsOneWidget);

      repository.nextWriteFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Jabón'), findsOneWidget);
      final clearedField = tester.widget<TextField>(
        find.byKey(const ValueKey('free_item_input')),
      );
      expect(clearedField.controller?.text, isEmpty);
    },
  );
}
