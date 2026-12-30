import '../../helpers/gherkin_runner.dart';
import '../../steps/weekly_menu_steps.dart';

void main() {
  final registry = StepRegistry();
  registerWeeklyMenuSteps(registry);
  runFeatureFile('test/features/cu04_asignar_menu.feature', registry);
}
