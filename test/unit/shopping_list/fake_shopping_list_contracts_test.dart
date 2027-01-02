import 'package:mise_and_batch/src/household/domain/household_ids.dart';

import '../../helpers/contracts/shopping_list_repository_contract.dart';
import '../../helpers/fakes/fake_shopping_list_repository.dart';

void main() {
  runShoppingListRepositoryContractTests(
    description: 'FakeShoppingListRepository',
    setUpHarness: () async {
      final repo = FakeShoppingListRepository();
      return (
        repository: repo,
        householdId: const HouseholdId('11111111-1111-4111-8111-111111111111'),
        dispose: repo.dispose,
      );
    },
  );
}
