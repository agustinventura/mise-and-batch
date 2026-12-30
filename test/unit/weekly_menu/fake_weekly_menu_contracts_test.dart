import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';

import '../../helpers/contracts/weekly_menu_repository_contract.dart';
import '../../helpers/fakes/fake_weekly_menu_repository.dart';

void main() {
  runWeeklyMenuRepositoryContractTests(
    description: 'FakeWeeklyMenuRepository',
    setUpHarness: () async {
      final repo = FakeWeeklyMenuRepository();
      return (
        repository: repo,
        usageQuery: repo,
        householdId: const HouseholdId('11111111-1111-4111-8111-111111111111'),
        memberAId: const MemberId('22222222-2222-4222-8222-222222222221'),
        memberBId: const MemberId('22222222-2222-4222-8222-222222222222'),
        recipeAId: const RecipeId('00000000-0000-4000-8000-000000000010'),
        recipeBId: const RecipeId('00000000-0000-4000-8000-000000000011'),
        dispose: repo.dispose,
      );
    },
  );
}
