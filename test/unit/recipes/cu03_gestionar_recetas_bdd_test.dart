import '../../helpers/gherkin_runner.dart';
import '../../steps/recipes_steps.dart';
import '../../steps/weekly_menu_steps.dart';

void main() {
  final registry = StepRegistry();
  registerRecipesSteps(registry);
  registerWeeklyMenuRecipeBlockingSteps(registry);
  runFeatureFile('test/features/cu03_gestionar_recetas.feature', registry);
}
