import '../../helpers/gherkin_runner.dart';
import '../../steps/shopping_list_steps.dart';

void main() {
  final registry = StepRegistry();
  registerShoppingListSteps(registry);
  runFeatureFile('test/features/cu07_items_libres.feature', registry);
}
