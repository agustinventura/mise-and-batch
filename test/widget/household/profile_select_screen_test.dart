import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/household/presentation/profile_select_screen.dart';
import 'package:mise_and_batch/src/household/presentation/providers.dart';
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

Household _buildTwoMemberHousehold() {
  return Household(
    id: _householdId,
    name: 'Casa Centro',
    members: [
      Member(
        id: _memberAId,
        householdId: _householdId,
        displayName: 'Miembro A',
      ),
      Member(
        id: _memberBId,
        householdId: _householdId,
        displayName: 'Miembro B',
      ),
    ],
  );
}

Household _buildThreeMemberHousehold() {
  return Household(
    id: _householdId,
    name: 'Casa Compartida',
    members: [
      Member(
        id: _memberAId,
        householdId: _householdId,
        displayName: '  álvaro',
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

final class _FlakyStreamHouseholdRepository implements HouseholdRepositoryPort {
  _FlakyStreamHouseholdRepository(this._household);

  final Household _household;
  bool shouldFailWatch = true;

  @override
  Future<Result<Household, InfrastructureFailure>> getHousehold(
    HouseholdId householdId,
  ) async {
    return Success(_household);
  }

  @override
  Stream<Household> watchHousehold(HouseholdId householdId) async* {
    if (shouldFailWatch) {
      throw const NetworkUnavailable();
    }
    yield _household;
  }
}

final class _DelayedActiveProfileStore implements ActiveProfileStorePort {
  final Completer<Result<Unit, InfrastructureFailure>> writeCompleter =
      Completer<Result<Unit, InfrastructureFailure>>();
  int writeCalls = 0;
  MemberId? storedId;

  @override
  Future<Result<Unit, InfrastructureFailure>> clearActiveMemberId() async {
    storedId = null;
    return const Success(Unit.value);
  }

  @override
  Future<Result<MemberId?, InfrastructureFailure>> readActiveMemberId() async {
    return Success(storedId);
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> writeActiveMemberId(
    MemberId memberId,
  ) {
    writeCalls++;
    storedId = memberId;
    return writeCompleter.future;
  }
}

void main() {
  testWidgets(
    'renderiza hogar con 2 miembros, tarjetas >= 64 dp y sin campos de login',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildTwoMemberHousehold()],
      );
      addTearDown(householdRepo.dispose);
      final profileStore = FakeActiveProfileStore();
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
          child: const MaterialApp(home: ProfileSelectScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('¿Quién está usando este teléfono?'), findsOneWidget);
      expect(find.text('Miembro A'), findsOneWidget);
      expect(find.text('Miembro B'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextFormField), findsNothing);

      final cardASize = tester.getSize(
        find.byKey(const ValueKey('profile-card-member-a')),
      );
      final cardBSize = tester.getSize(
        find.byKey(const ValueKey('profile-card-member-b')),
      );
      expect(cardASize.height, greaterThanOrEqualTo(64));
      expect(cardBSize.height, greaterThanOrEqualTo(64));
    },
  );

  testWidgets('renderiza dinámicamente hogar con 3 miembros (1:N)', (
    tester,
  ) async {
    final householdRepo = FakeHouseholdRepository(
      initialHouseholds: [_buildThreeMemberHousehold()],
    );
    addTearDown(householdRepo.dispose);
    final profileStore = FakeActiveProfileStore();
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
        child: const MaterialApp(home: ProfileSelectScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('álvaro'), findsOneWidget);
    expect(find.text('Á'), findsOneWidget);
    expect(find.text('Miembro B'), findsOneWidget);
    expect(find.text('Miembro C'), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('profile-card-member-c')))
          .height,
      greaterThanOrEqualTo(64),
    );
  });

  testWidgets(
    'CU-01.1: selecciona perfil, guarda en store, invoca callback y persiste al recrear ProviderScope',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildTwoMemberHousehold()],
      );
      addTearDown(householdRepo.dispose);
      final profileStore = FakeActiveProfileStore();
      final syncPort = FakeSyncStatusPort();
      addTearDown(syncPort.dispose);
      var callbackCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeHouseholdIdProvider.overrideWithValue(_householdId),
            householdRepositoryPortProvider.overrideWithValue(householdRepo),
            activeProfileStorePortProvider.overrideWithValue(profileStore),
            syncStatusPortProvider.overrideWithValue(syncPort),
          ],
          child: MaterialApp(
            home: ProfileSelectScreen(onProfileSelected: () => callbackCount++),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('profile-card-member-a')));
      await tester.pumpAndSettle();

      expect(callbackCount, 1);
      final storedAfterTap = await profileStore.readActiveMemberId();
      expect(storedAfterTap, isA<Success<MemberId?, InfrastructureFailure>>());
      expect(
        (storedAfterTap as Success<MemberId?, InfrastructureFailure>).value,
        _memberAId,
      );

      // Simular reapertura recreando un nuevo ProviderScope sobre el mismo store.
      final container = ProviderContainer(
        overrides: [
          activeHouseholdIdProvider.overrideWithValue(_householdId),
          householdRepositoryPortProvider.overrideWithValue(householdRepo),
          activeProfileStorePortProvider.overrideWithValue(profileStore),
          syncStatusPortProvider.overrideWithValue(syncPort),
        ],
      );
      addTearDown(container.dispose);

      final restoredMember = await container.read(activeProfileProvider.future);
      expect(restoredMember?.id, _memberAId);
      expect(restoredMember?.displayName, 'Miembro A');
    },
  );

  testWidgets(
    'LocalStorageFailure muestra SnackBar con Reintentar y recupera al reintentar',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildTwoMemberHousehold()],
      );
      addTearDown(householdRepo.dispose);
      final profileStore =
          FakeActiveProfileStore()
            ..nextWriteFailure = const LocalStorageFailure();
      final syncPort = FakeSyncStatusPort();
      addTearDown(syncPort.dispose);
      var callbackCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeHouseholdIdProvider.overrideWithValue(_householdId),
            householdRepositoryPortProvider.overrideWithValue(householdRepo),
            activeProfileStorePortProvider.overrideWithValue(profileStore),
            syncStatusPortProvider.overrideWithValue(syncPort),
          ],
          child: MaterialApp(
            home: ProfileSelectScreen(onProfileSelected: () => callbackCount++),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('profile-card-member-b')));
      await tester.pumpAndSettle();

      expect(callbackCount, 0);
      expect(
        find.text('No se pudo guardar el perfil en este dispositivo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);

      profileStore.nextWriteFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(callbackCount, 1);
      final stored = await profileStore.readActiveMemberId();
      expect(
        (stored as Success<MemberId?, InfrastructureFailure>).value,
        _memberBId,
      );
    },
  );

  testWidgets(
    'evita doble toque mientras guarda y muestra indicador de progreso',
    (tester) async {
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [_buildTwoMemberHousehold()],
      );
      addTearDown(householdRepo.dispose);
      final delayedStore = _DelayedActiveProfileStore();
      final syncPort = FakeSyncStatusPort();
      addTearDown(syncPort.dispose);
      var callbackCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeHouseholdIdProvider.overrideWithValue(_householdId),
            householdRepositoryPortProvider.overrideWithValue(householdRepo),
            activeProfileStorePortProvider.overrideWithValue(delayedStore),
            syncStatusPortProvider.overrideWithValue(syncPort),
          ],
          child: MaterialApp(
            home: ProfileSelectScreen(onProfileSelected: () => callbackCount++),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('profile-card-member-a')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('profile-card-member-b')));
      await tester.pump();
      expect(delayedStore.writeCalls, 1);

      delayedStore.writeCompleter.complete(const Success(Unit.value));
      await tester.pumpAndSettle();
      expect(callbackCount, 1);
    },
  );

  testWidgets(
    'muestra estado de error de householdStreamProvider con botón Reintentar',
    (tester) async {
      final flakyRepo = _FlakyStreamHouseholdRepository(
        _buildTwoMemberHousehold(),
      );
      final profileStore = FakeActiveProfileStore();
      final syncPort = FakeSyncStatusPort();
      addTearDown(syncPort.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeHouseholdIdProvider.overrideWithValue(_householdId),
            householdRepositoryPortProvider.overrideWithValue(flakyRepo),
            activeProfileStorePortProvider.overrideWithValue(profileStore),
            syncStatusPortProvider.overrideWithValue(syncPort),
          ],
          child: const MaterialApp(home: ProfileSelectScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Sin conexión. Comprueba tu cobertura e inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);

      flakyRepo.shouldFailWatch = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Miembro A'), findsOneWidget);
      expect(find.text('Miembro B'), findsOneWidget);
    },
  );
}
