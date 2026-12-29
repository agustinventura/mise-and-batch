import 'package:mise_and_batch/src/household/domain/household_ids.dart';

import '../../helpers/contracts/recipe_repository_contract.dart';
import '../../helpers/fakes/fake_recipe_repository.dart';

void main() {
  runRecipeRepositoryContractTests(
    description: 'FakeRecipeRepository',
    setUpHarness: () async {
      final repo = FakeRecipeRepository();
      return (
        repository: repo,
        householdId: const HouseholdId('11111111-1111-4111-8111-111111111111'),
        dispose: repo.dispose,
      );
    },
  );
}
