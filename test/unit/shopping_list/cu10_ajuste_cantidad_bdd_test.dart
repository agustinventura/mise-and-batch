import '../../helpers/gherkin_runner.dart';
import '../../steps/shopping_list_steps.dart';

void main() {
  final registry = StepRegistry();
  registerShoppingListSteps(registry);
  runFeatureFile('test/features/cu10_ajuste_cantidad.feature', registry);
}
