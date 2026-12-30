import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

final class RemoveDishAssignmentUseCase {
  const RemoveDishAssignmentUseCase({
    required WeeklyMenuRepositoryPort weeklyMenuRepository,
  }) : _weeklyMenuRepository = weeklyMenuRepository;

  final WeeklyMenuRepositoryPort _weeklyMenuRepository;

  Future<Result<Unit, AppFailure<WeeklyMenuFailure>>> execute({
    required HouseholdId householdId,
    required AssignmentId assignmentId,
  }) => _weeklyMenuRepository.removeDishAssignment(
    householdId: householdId,
    assignmentId: assignmentId,
  );
}
