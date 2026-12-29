import '../../helpers/gherkin_runner.dart';
import '../../steps/recipes_steps.dart';

void main() {
  final registry = StepRegistry();
  registerRecipesSteps(registry);
  runFeatureFile('test/features/cu02_crear_receta.feature', registry);
}
