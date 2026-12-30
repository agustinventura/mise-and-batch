import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/household/application/get_active_profile_use_case.dart';
import 'package:mise_and_batch/src/household/application/select_active_profile_use_case.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_failure.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/recipes/application/create_recipe_use_case.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

import '../helpers/fakes/fake_active_profile_store.dart';
import '../helpers/fakes/fake_household_repository.dart';
import '../helpers/fakes/fake_recipe_repository.dart';
import '../helpers/fakes/sequential_id_generator.dart';
import '../helpers/gherkin_runner.dart';

const HouseholdId _defaultHouseholdId = HouseholdId(
  '11111111-1111-4111-8111-111111111111',
);

void registerHouseholdSteps(StepRegistry registry) {
  registry
    ..dado(r'^un hogar con los perfiles fijos "([^"]+)" y "([^"]+)"$', (
      ctx,
      match,
      _,
    ) {
      final memberA = Member(
        id: const MemberId('22222222-2222-4222-8222-222222222221'),
        householdId: _defaultHouseholdId,
        displayName: match.group(1)!,
      );
      final memberB = Member(
        id: const MemberId('22222222-2222-4222-8222-222222222222'),
        householdId: _defaultHouseholdId,
        displayName: match.group(2)!,
      );
      final household = Household(
        id: _defaultHouseholdId,
        name: 'Casa Test',
        members: [memberA, memberB],
      );
      final householdRepo = FakeHouseholdRepository(
        initialHouseholds: [household],
      );
      final profileStore = FakeActiveProfileStore();
      final recipeRepo = FakeRecipeRepository();
      addTearDown(householdRepo.dispose);
      addTearDown(recipeRepo.dispose);

      ctx.write('household', household);
      ctx.write('householdRepo', householdRepo);
      ctx.write('profileStore', profileStore);
      ctx.write('recipeRepo', recipeRepo);
      ctx.write('idGenerator', SequentialIdGenerator());
    })
    ..dado(r'^el dispositivo aún no tiene un perfil seleccionado$', (
      ctx,
      _,
      _,
    ) async {
      final store = ctx.read<FakeActiveProfileStore>('profileStore');
      await store.clearActiveMemberId();
    })
    ..dado(r'^existe la receta compartida "([^"]+)" en el catálogo$', (
      ctx,
      match,
      _,
    ) async {
      final createRecipe = CreateRecipeUseCase(
        recipeRepository: ctx.read<FakeRecipeRepository>('recipeRepo'),
        idGenerator: ctx.read<SequentialIdGenerator>('idGenerator'),
        now: () => DateTime.utc(2026, 12, 29, 12),
      );
      final result = await createRecipe.execute(
        householdId: _defaultHouseholdId,
        title: match.group(1)!,
        mealSlots: const {MealSlotType.lunch},
        ingredients: const [
          RecipeIngredientInput(
            name: 'Patata',
            unit: CanonicalUnit.grams,
            rawQuantity: '500',
          ),
        ],
      );
      expect(result, isA<Success<Recipe, AppFailure<RecipeFailure>>>());
    })
    ..dado(r'^el dispositivo está operando como "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final household = ctx.read<Household>('household');
      final member = household.members.firstWhere(
        (m) => m.displayName == match.group(1)!,
      );
      final selectUseCase = SelectActiveProfileUseCase(
        householdRepository: ctx.read<FakeHouseholdRepository>('householdRepo'),
        activeProfileStore: ctx.read<FakeActiveProfileStore>('profileStore'),
      );
      final result = await selectUseCase.execute(
        householdId: household.id,
        memberId: member.id,
      );
      expect(result, isA<Success<Member, AppFailure<HouseholdFailure>>>());
    })
    ..cuando(r'^el usuario elige el perfil "([^"]+)"$', (ctx, match, _) async {
      final household = ctx.read<Household>('household');
      final member = household.members.firstWhere(
        (m) => m.displayName == match.group(1)!,
      );
      final selectUseCase = SelectActiveProfileUseCase(
        householdRepository: ctx.read<FakeHouseholdRepository>('householdRepo'),
        activeProfileStore: ctx.read<FakeActiveProfileStore>('profileStore'),
      );
      final result = await selectUseCase.execute(
        householdId: household.id,
        memberId: member.id,
      );
      expect(result, isA<Success<Member, AppFailure<HouseholdFailure>>>());
    })
    ..cuando(r'^el usuario cambia el perfil activo a "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final household = ctx.read<Household>('household');
      final member = household.members.firstWhere(
        (m) => m.displayName == match.group(1)!,
      );
      final selectUseCase = SelectActiveProfileUseCase(
        householdRepository: ctx.read<FakeHouseholdRepository>('householdRepo'),
        activeProfileStore: ctx.read<FakeActiveProfileStore>('profileStore'),
      );
      final result = await selectUseCase.execute(
        householdId: household.id,
        memberId: member.id,
      );
      expect(result, isA<Success<Member, AppFailure<HouseholdFailure>>>());
    })
    ..entonces(r'^el perfil activo del dispositivo es "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final getActive = GetActiveProfileUseCase(
        householdRepository: ctx.read<FakeHouseholdRepository>('householdRepo'),
        activeProfileStore: ctx.read<FakeActiveProfileStore>('profileStore'),
      );
      final result = await getActive.execute(_defaultHouseholdId);
      expect(result, isA<Success<Member?, InfrastructureFailure>>());
      final activeMember =
          (result as Success<Member?, InfrastructureFailure>).value;
      expect(activeMember?.displayName, match.group(1)!);
    })
    ..entonces(
      r'^al reabrir la aplicación el perfil activo sigue siendo "([^"]+)"$',
      (ctx, match, _) async {
        // Simula reapertura creando un nuevo GetActiveProfileUseCase sobre el mismo almacén persistente.
        final reopenedGetActive = GetActiveProfileUseCase(
          householdRepository: ctx.read<FakeHouseholdRepository>(
            'householdRepo',
          ),
          activeProfileStore: ctx.read<FakeActiveProfileStore>('profileStore'),
        );
        final result = await reopenedGetActive.execute(_defaultHouseholdId);
        expect(result, isA<Success<Member?, InfrastructureFailure>>());
        final activeMember =
            (result as Success<Member?, InfrastructureFailure>).value;
        expect(activeMember?.displayName, match.group(1)!);
      },
    )
    ..entonces(r'^el catálogo compartido conserva la receta "([^"]+)"$', (
      ctx,
      match,
      _,
    ) async {
      final recipeRepo = ctx.read<FakeRecipeRepository>('recipeRepo');
      final result = await recipeRepo.getRecipes(_defaultHouseholdId);
      expect(result, isA<Success<List<Recipe>, InfrastructureFailure>>());
      final recipes =
          (result as Success<List<Recipe>, InfrastructureFailure>).value;
      expect(recipes.any((r) => r.title == match.group(1)!), isTrue);
    });
}
