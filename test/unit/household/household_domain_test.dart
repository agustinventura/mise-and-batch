import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/application/get_active_profile_use_case.dart';
import 'package:mise_and_batch/src/household/application/select_active_profile_use_case.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_failure.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

import '../../helpers/fakes/fake_active_profile_store.dart';
import '../../helpers/fakes/fake_household_repository.dart';

void main() {
  const householdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const memberA = MemberId('22222222-2222-4222-8222-222222222221');
  const memberB = MemberId('22222222-2222-4222-8222-222222222222');
  const memberC = MemberId('22222222-2222-4222-8222-222222222223');
  const outsider = MemberId('99999999-9999-4999-8999-999999999999');

  Household buildHousehold({int memberCount = 3}) {
    final allMembers = [
      Member(id: memberA, householdId: householdId, displayName: 'Agustín'),
      Member(id: memberB, householdId: householdId, displayName: 'María'),
      Member(id: memberC, householdId: householdId, displayName: 'Invitado'),
    ];
    return Household(
      id: householdId,
      name: 'Casa Real',
      members: allMembers.take(memberCount).toList(),
    );
  }

  group('Household y Member (modelo 1:N)', () {
    test('soporta 2 y 3+ miembros en relación 1:N real', () {
      final two = buildHousehold(memberCount: 2);
      final three = buildHousehold(memberCount: 3);

      expect(two.members.length, 2);
      expect(three.members.length, 3);
      expect(three.containsMember(memberC), isTrue);
      expect(three.containsMember(outsider), isFalse);
      expect(three.findMember(memberB)?.displayName, 'María');
      expect(() => three.members.clear(), throwsUnsupportedError);
    });

    test('valida invariantes de nombre no vacío y pertenencia al hogar', () {
      expect(
        () => Member(id: memberA, householdId: householdId, displayName: '  '),
        throwsArgumentError,
      );
      expect(
        () => Household(id: householdId, name: 'Casa', members: const []),
        throwsArgumentError,
      );
      expect(
        () => Household(
          id: householdId,
          name: '   ',
          members: [
            Member(id: memberA, householdId: householdId, displayName: 'A'),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => Household(
          id: householdId,
          name: 'Casa',
          members: [
            Member(
              id: outsider,
              householdId: const HouseholdId(
                '99999999-9999-4999-8999-999999999999',
              ),
              displayName: 'Ajeno',
            ),
          ],
        ),
        throwsArgumentError,
      );
    });
  });

  group('Casos de uso de perfil activo', () {
    test(
      'SelectActiveProfileUseCase rechaza un miembro ajeno al hogar',
      () async {
        final repo = FakeHouseholdRepository(
          initialHouseholds: [buildHousehold(memberCount: 2)],
        );
        addTearDown(repo.dispose);
        final store = FakeActiveProfileStore();
        final useCase = SelectActiveProfileUseCase(
          householdRepository: repo,
          activeProfileStore: store,
        );

        final result = await useCase.execute(
          householdId: householdId,
          memberId: outsider,
        );
        expect(result, isA<Failure<Member, AppFailure<HouseholdFailure>>>());
        final error =
            (result as Failure<Member, AppFailure<HouseholdFailure>>).error;
        expect(error, isA<BusinessFailure<HouseholdFailure>>());
        expect(
          (error as BusinessFailure<HouseholdFailure>).failure,
          isA<MemberNotInHousehold>(),
        );
        expect(
          ((await store.readActiveMemberId())
                  as Success<MemberId?, InfrastructureFailure>)
              .value,
          isNull,
        );
      },
    );

    test(
      'GetActiveProfileUseCase devuelve null si el MemberId ya no pertenece al hogar',
      () async {
        final repo = FakeHouseholdRepository(
          initialHouseholds: [buildHousehold(memberCount: 2)],
        );
        addTearDown(repo.dispose);
        final store = FakeActiveProfileStore(initialMemberId: memberC);
        final useCase = GetActiveProfileUseCase(
          householdRepository: repo,
          activeProfileStore: store,
        );

        final result = await useCase.execute(householdId);
        expect(result, isA<Success<Member?, InfrastructureFailure>>());
        expect(
          (result as Success<Member?, InfrastructureFailure>).value,
          isNull,
        );
      },
    );

    test(
      'propaga fallos de infraestructura de repositorio y almacenamiento local',
      () async {
        final repo = FakeHouseholdRepository(
          initialHouseholds: [buildHousehold(memberCount: 2)],
        );
        addTearDown(repo.dispose);
        final store = FakeActiveProfileStore();
        final selectUseCase = SelectActiveProfileUseCase(
          householdRepository: repo,
          activeProfileStore: store,
        );
        final getUseCase = GetActiveProfileUseCase(
          householdRepository: repo,
          activeProfileStore: store,
        );

        repo.nextReadFailure = const NetworkUnavailable();
        final readFail = await selectUseCase.execute(
          householdId: householdId,
          memberId: memberA,
        );
        expect(
          (readFail as Failure<Member, AppFailure<HouseholdFailure>>).error,
          isA<InfraFailure<HouseholdFailure>>(),
        );

        repo.nextReadFailure = null;
        store.nextWriteFailure = const LocalStorageFailure();
        final writeFail = await selectUseCase.execute(
          householdId: householdId,
          memberId: memberA,
        );
        expect(
          ((writeFail as Failure<Member, AppFailure<HouseholdFailure>>).error
                  as InfraFailure<HouseholdFailure>)
              .failure,
          isA<LocalStorageFailure>(),
        );

        store.nextReadFailure = const LocalStorageFailure();
        final getFail = await getUseCase.execute(householdId);
        expect(
          (getFail as Failure<Member?, InfrastructureFailure>).error,
          isA<LocalStorageFailure>(),
        );
      },
    );
  });
}
