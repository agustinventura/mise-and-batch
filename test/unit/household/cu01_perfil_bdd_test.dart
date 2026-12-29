import '../../helpers/gherkin_runner.dart';
import '../../steps/household_steps.dart';

void main() {
  final registry = StepRegistry();
  registerHouseholdSteps(registry);
  runFeatureFile('test/features/cu01_perfil.feature', registry);
}
