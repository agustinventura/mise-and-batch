import '../../helpers/gherkin_runner.dart';
import '../../steps/weekly_menu_steps.dart';

void main() {
  final registry = StepRegistry();
  registerWeeklyMenuSteps(registry);
  runFeatureFile('test/features/cu05_desasignar_menu.feature', registry);
}
