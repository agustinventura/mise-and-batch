import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

sealed class WeeklyMenuFailure {
  const WeeklyMenuFailure();
}

final class EmptyAssignedMembers extends WeeklyMenuFailure {
  const EmptyAssignedMembers();
}

final class AssignedMemberNotInHousehold extends WeeklyMenuFailure {
  const AssignedMemberNotInHousehold(this.memberId);

  final MemberId memberId;
}

final class RecipeNotFoundForAssignment extends WeeklyMenuFailure {
  const RecipeNotFoundForAssignment(this.recipeId);

  final RecipeId recipeId;
}

final class AssignmentNotFound extends WeeklyMenuFailure {
  const AssignmentNotFound(this.assignmentId);

  final AssignmentId assignmentId;
}
