import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';

final class AssignDishToSlotUseCase {
  AssignDishToSlotUseCase({
    required WeeklyMenuRepositoryPort weeklyMenuRepository,
    required HouseholdRepositoryPort householdRepository,
    required RecipeRepositoryPort recipeRepository,
    required IdGeneratorPort idGenerator,
    DateTime Function()? now,
  }) : _weeklyMenuRepository = weeklyMenuRepository,
       _householdRepository = householdRepository,
       _recipeRepository = recipeRepository,
       _idGenerator = idGenerator,
       _now = now ?? _defaultNow;

  final WeeklyMenuRepositoryPort _weeklyMenuRepository;
  final HouseholdRepositoryPort _householdRepository;
  final RecipeRepositoryPort _recipeRepository;
  final IdGeneratorPort _idGenerator;
  final DateTime Function() _now;

  static DateTime _defaultNow() => DateTime.now().toUtc();

  Future<Result<DishAssignment, AppFailure<WeeklyMenuFailure>>> execute({
    required HouseholdId householdId,
    required MealSlot slot,
    required RecipeId recipeId,
    Multiplier multiplier = Multiplier.single,
    required Set<MemberId> assignedMemberIds,
  }) async {
    if (assignedMemberIds.isEmpty) {
      return const Failure(BusinessFailure(EmptyAssignedMembers()));
    }

    final householdResult = await _householdRepository.getHousehold(
      householdId,
    );
    switch (householdResult) {
      case Failure<Household, InfrastructureFailure>(error: final failure):
        return Failure(InfraFailure(failure));
      case Success<Household, InfrastructureFailure>(value: final household):
        for (final memberId in assignedMemberIds) {
          if (!household.containsMember(memberId)) {
            return Failure(
              BusinessFailure(AssignedMemberNotInHousehold(memberId)),
            );
          }
        }
    }

    final recipesResult = await _recipeRepository.getRecipes(householdId);
    switch (recipesResult) {
      case Failure<List<Recipe>, InfrastructureFailure>(error: final failure):
        return Failure(InfraFailure(failure));
      case Success<List<Recipe>, InfrastructureFailure>(value: final recipes):
        final exists = recipes.any((recipe) => recipe.id == recipeId);
        if (!exists) {
          return Failure(
            BusinessFailure(RecipeNotFoundForAssignment(recipeId)),
          );
        }
    }

    final assignmentResult = DishAssignment.create(
      id: AssignmentId(_idGenerator.generateUuid()),
      householdId: householdId,
      slot: slot,
      recipeId: recipeId,
      multiplier: multiplier,
      assignedMemberIds: assignedMemberIds,
      createdAt: _now(),
    );

    return switch (assignmentResult) {
      Failure<DishAssignment, WeeklyMenuFailure>(error: final failure) =>
        Failure(BusinessFailure(failure)),
      Success<DishAssignment, WeeklyMenuFailure>(value: final assignment) =>
        await _weeklyMenuRepository.addDishAssignment(assignment),
    };
  }
}
