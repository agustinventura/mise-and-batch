import '../../helpers/gherkin_runner.dart';
import '../../steps/shopping_list_steps.dart';

void main() {
  final registry = StepRegistry();
  registerShoppingListSteps(registry);
  runFeatureFile('test/features/cu06_consolidacion.feature', registry);
}
