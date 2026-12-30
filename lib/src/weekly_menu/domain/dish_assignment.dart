import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

final class DishAssignment {
  DishAssignment._({
    required this.id,
    required this.householdId,
    required this.slot,
    required this.recipeId,
    required this.multiplier,
    required Set<MemberId> assignedMemberIds,
    required this.createdAt,
  }) : assignedMemberIds = Set<MemberId>.unmodifiable(assignedMemberIds);

  final AssignmentId id;
  final HouseholdId householdId;
  final MealSlot slot;
  final RecipeId recipeId;
  final Multiplier multiplier;
  final Set<MemberId> assignedMemberIds;
  final DateTime createdAt;

  static Result<DishAssignment, WeeklyMenuFailure> create({
    required AssignmentId id,
    required HouseholdId householdId,
    required MealSlot slot,
    required RecipeId recipeId,
    required Multiplier multiplier,
    required Set<MemberId> assignedMemberIds,
    required DateTime createdAt,
  }) {
    if (assignedMemberIds.isEmpty) {
      return const Failure(EmptyAssignedMembers());
    }

    final sortedMembers =
        assignedMemberIds.toList()..sort((a, b) => a.value.compareTo(b.value));

    return Success(
      DishAssignment._(
        id: id,
        householdId: householdId,
        slot: slot,
        recipeId: recipeId,
        multiplier: multiplier,
        assignedMemberIds: Set<MemberId>.of(sortedMembers),
        createdAt: createdAt.toUtc(),
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DishAssignment) return false;
    return other.id == id &&
        other.householdId == householdId &&
        other.slot == slot &&
        other.recipeId == recipeId &&
        other.multiplier == multiplier &&
        other.createdAt == createdAt &&
        other.assignedMemberIds.length == assignedMemberIds.length &&
        other.assignedMemberIds.containsAll(assignedMemberIds);
  }

  @override
  int get hashCode => Object.hash(
    id,
    householdId,
    slot,
    recipeId,
    multiplier,
    Object.hashAllUnordered(assignedMemberIds),
    createdAt,
  );

  @override
  String toString() =>
      'DishAssignment($id, $householdId, $slot, $recipeId, ${multiplier.dbValue}x, members: ${assignedMemberIds.length})';
}
