import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';

final class ActiveWeeklyMenu {
  ActiveWeeklyMenu({
    required this.householdId,
    List<DishAssignment> assignments = const [],
  }) : assignments = List<DishAssignment>.unmodifiable(assignments) {
    for (final assignment in this.assignments) {
      if (assignment.householdId != householdId) {
        throw ArgumentError(
          'La asignación ${assignment.id} no pertenece al hogar $householdId.',
        );
      }
    }
  }

  final HouseholdId householdId;
  final List<DishAssignment> assignments;

  List<DishAssignment> assignmentsFor(MealSlot slot) {
    final matching =
        assignments.where((a) => a.slot == slot).toList()..sort((a, b) {
          final byCreatedAt = a.createdAt.compareTo(b.createdAt);
          if (byCreatedAt != 0) return byCreatedAt;
          return a.id.value.compareTo(b.id.value);
        });
    return List<DishAssignment>.unmodifiable(matching);
  }

  bool isRecipeInUse(RecipeId recipeId) =>
      assignments.any((assignment) => assignment.recipeId == recipeId);

  bool isSharedByAll(DishAssignment assignment, Household household) =>
      household.members.every(
        (member) => assignment.assignedMemberIds.contains(member.id),
      );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ActiveWeeklyMenu) return false;
    if (other.householdId != householdId ||
        other.assignments.length != assignments.length) {
      return false;
    }
    for (var i = 0; i < assignments.length; i++) {
      if (other.assignments[i] != assignments[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(householdId, Object.hashAll(assignments));

  @override
  String toString() =>
      'ActiveWeeklyMenu($householdId, assignments: ${assignments.length})';
}
