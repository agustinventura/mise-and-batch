import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

abstract interface class WeeklyMenuRepositoryPort {
  Stream<ActiveWeeklyMenu> watchActiveMenu(HouseholdId householdId);
  Future<Result<ActiveWeeklyMenu, InfrastructureFailure>> getActiveMenu(
    HouseholdId householdId,
  );
  Future<Result<DishAssignment, AppFailure<WeeklyMenuFailure>>>
  addDishAssignment(DishAssignment assignment);
  Future<Result<Unit, AppFailure<WeeklyMenuFailure>>> removeDishAssignment({
    required HouseholdId householdId,
    required AssignmentId assignmentId,
  });
}
