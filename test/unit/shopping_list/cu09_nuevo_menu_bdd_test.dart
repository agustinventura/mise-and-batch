import '../../helpers/gherkin_runner.dart';
import '../../steps/shopping_list_steps.dart';

void main() {
  final registry = StepRegistry();
  registerShoppingListSteps(registry);
  runFeatureFile('test/features/cu09_nuevo_menu.feature', registry);
}
