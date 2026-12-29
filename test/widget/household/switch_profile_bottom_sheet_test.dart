import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/household/presentation/providers.dart';
import 'package:mise_and_batch/src/household/presentation/switch_profile_bottom_sheet.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';

import '../../helpers/fakes/fake_active_profile_store.dart';
import '../../helpers/fakes/fake_household_repository.dart';
import '../../helpers/fakes/fake_sync_status_port.dart';

const _householdId = HouseholdId('household-1');
const _memberAId = MemberId('member-a');
const _memberBId = MemberId('member-b');
const _memberCId = MemberId('member-c');

Household _buildThreeMemberHousehold({String firstMemberName = 'Miembro A'}) {
  return Household(
    id: _householdId,
    name: 'Casa Compartida',
    members: [
      Member(
        id: _memberAId,
        householdId: _householdId,
        displayName: firstMemberName,
      ),
      Member(
        id: _memberBId,
        householdId: _householdId,
        displayName: 'Miembro B',
      ),
      Member(
        id: _memberCId,
        householdId: _householdId,
        displayName: 'Miembro C',
      ),
    ],
  );
}

void main() {
  testWidgets('ActiveProfileChip garantiza área táctil mínima de 48x48 dp', (
    tester,
  ) async {
    final householdRepo = FakeHouseholdRepository(
      initialHouseholds: [_buildThreeMemberHousehold(firstMemberName: 'A')],
    );
    addTearDown(householdRepo.dispose);
    final profileStore = FakeActiveProfileStore(initialMemberId: _memberAId);
    final syncPort = FakeSyncStatusPort();
    addTearDown(syncPort.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeHouseholdIdProvider.overrideWithValue(_householdId),
          householdRepositoryPortProvider.overrideWithValue(householdRepo),
          activeProfileStorePortProvider.overrideWithValue(profileStore),
          syncStatusPortProvider.overrideWithValue(syncPort),
        ],
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: const Text('Menú'),
              actions: const [ActiveProfileChip()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chipSize = tester.getSize(find.byType(ActiveProfileChip));
    expect(chipSize.width, greaterThanOrEqualTo(48));
    expect(chipSize.height, greaterThanOrEqualTo(48));
  });

  testWidgets(
    'CU-01.2: abre hoja con 3 miembros (1:N), marca activo, cambia de A a B, cierra hoja y actualiza chip y store',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildThreeMemberHousehold()],
      );
      addTearDown(householdRepo.dispose);
      final profileStore = FakeActiveProfileStore(initialMemberId: _memberAId);
      final syncPort = FakeSyncStatusPort();
      addTearDown(syncPort.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeHouseholdIdProvider.overrideWithValue(_householdId),
            householdRepositoryPortProvider.overrideWithValue(householdRepo),
            activeProfileStorePortProvider.overrideWithValue(profileStore),
            syncStatusPortProvider.overrideWithValue(syncPort),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                title: const Text('Menú'),
                actions: const [ActiveProfileChip()],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(ActiveProfileChip),
          matching: find.text('Miembro A'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byType(ActiveProfileChip));
      await tester.pumpAndSettle();

      expect(find.byType(SwitchProfileBottomSheet), findsOneWidget);
      expect(
        find.byKey(const ValueKey('switch-profile-item-member-a')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('switch-profile-item-member-b')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('switch-profile-item-member-c')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('switch-profile-item-member-a')),
          matching: find.byIcon(Icons.check_circle),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .getSize(find.byKey(const ValueKey('switch-profile-item-member-b')))
            .height,
        greaterThanOrEqualTo(56),
      );

      await tester.tap(
        find.byKey(const ValueKey('switch-profile-item-member-b')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SwitchProfileBottomSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ActiveProfileChip),
          matching: find.text('Miembro B'),
        ),
        findsOneWidget,
      );

      final stored = await profileStore.readActiveMemberId();
      expect(
        (stored as Success<MemberId?, InfrastructureFailure>).value,
        _memberBId,
      );
    },
  );

  testWidgets('tocar el mismo miembro activo cierra la hoja sin error', (
    tester,
  ) async {
    final householdRepo = FakeHouseholdRepository(
      initialHouseholds: [_buildThreeMemberHousehold()],
    );
    addTearDown(householdRepo.dispose);
    final profileStore = FakeActiveProfileStore(initialMemberId: _memberAId)
      ..nextWriteFailure = const LocalStorageFailure();
    final syncPort = FakeSyncStatusPort();
    addTearDown(syncPort.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeHouseholdIdProvider.overrideWithValue(_householdId),
          householdRepositoryPortProvider.overrideWithValue(householdRepo),
          activeProfileStorePortProvider.overrideWithValue(profileStore),
          syncStatusPortProvider.overrideWithValue(syncPort),
        ],
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: const Text('Menú'),
              actions: const [ActiveProfileChip()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ActiveProfileChip));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('switch-profile-item-member-a')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SwitchProfileBottomSheet), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ActiveProfileChip),
        matching: find.text('Miembro A'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'LocalStorageFailure al cambiar preserva perfil previo y permite Reintentar',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildThreeMemberHousehold()],
      );
      addTearDown(householdRepo.dispose);
      final profileStore = FakeActiveProfileStore(initialMemberId: _memberAId)
        ..nextWriteFailure = const LocalStorageFailure();
      final syncPort = FakeSyncStatusPort();
      addTearDown(syncPort.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeHouseholdIdProvider.overrideWithValue(_householdId),
            householdRepositoryPortProvider.overrideWithValue(householdRepo),
            activeProfileStorePortProvider.overrideWithValue(profileStore),
            syncStatusPortProvider.overrideWithValue(syncPort),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                title: const Text('Menú'),
                actions: const [ActiveProfileChip()],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ActiveProfileChip));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('switch-profile-item-member-c')),
      );
      await tester.pumpAndSettle();

      // La hoja permanece abierta, el perfil previo sigue activo y hay Reintentar.
      expect(find.byType(SwitchProfileBottomSheet), findsOneWidget);
      expect(
        find.text('No se pudo guardar el perfil en este dispositivo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('switch-profile-item-member-a')),
          matching: find.byIcon(Icons.check_circle),
        ),
        findsOneWidget,
      );
      final storedAfterFailure = await profileStore.readActiveMemberId();
      expect(
        (storedAfterFailure as Success<MemberId?, InfrastructureFailure>).value,
        _memberAId,
      );

      // Limpia el fallo y reintenta desde el botón de la hoja.
      profileStore.nextWriteFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.byType(SwitchProfileBottomSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ActiveProfileChip),
          matching: find.text('Miembro C'),
        ),
        findsOneWidget,
      );
      final storedAfterRetry = await profileStore.readActiveMemberId();
      expect(
        (storedAfterRetry as Success<MemberId?, InfrastructureFailure>).value,
        _memberCId,
      );
    },
  );
}
