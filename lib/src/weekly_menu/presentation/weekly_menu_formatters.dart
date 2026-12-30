import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';

String dayOfWeekLabel(DayOfWeek day) {
  return switch (day) {
    DayOfWeek.monday => 'Lunes',
    DayOfWeek.tuesday => 'Martes',
    DayOfWeek.wednesday => 'Miércoles',
    DayOfWeek.thursday => 'Jueves',
    DayOfWeek.friday => 'Viernes',
    DayOfWeek.saturday => 'Sábado',
    DayOfWeek.sunday => 'Domingo',
  };
}

String dayOfWeekShortChipLabel(DayOfWeek day) {
  return switch (day) {
    DayOfWeek.monday => 'L',
    DayOfWeek.tuesday => 'M',
    DayOfWeek.wednesday => 'X',
    DayOfWeek.thursday => 'J',
    DayOfWeek.friday => 'V',
    DayOfWeek.saturday => 'S',
    DayOfWeek.sunday => 'D',
  };
}

String multiplierLabel(Multiplier multiplier) {
  return switch (multiplier) {
    Multiplier.half => '0,5x',
    Multiplier.single => '1x',
    Multiplier.doubleBatch => '2x',
  };
}

String formatAssignedMembersLabel(
  DishAssignment assignment,
  Household household,
) {
  final includesAll = household.members.every(
    (member) => assignment.assignedMemberIds.contains(member.id),
  );
  if (includesAll) {
    return 'Todos';
  }
  final orderedNames = [
    for (final member in household.members)
      if (assignment.assignedMemberIds.contains(member.id)) member.displayName,
  ];
  return orderedNames.join(', ');
}

String formatWeeklyMenuDomainFailureMessage(WeeklyMenuFailure failure) {
  return switch (failure) {
    EmptyAssignedMembers _ => 'Selecciona al menos un miembro del hogar.',
    AssignedMemberNotInHousehold _ =>
      'Uno de los miembros seleccionados ya no pertenece al hogar.',
    RecipeNotFoundForAssignment _ =>
      'La receta seleccionada ya no está disponible en el catálogo.',
    AssignmentNotFound _ => 'Este plato ya no está en el menú semanal.',
  };
}

String formatWeeklyMenuFailureMessage(AppFailure<WeeklyMenuFailure> failure) {
  return switch (failure) {
    BusinessFailure<WeeklyMenuFailure>(failure: final domainFailure) =>
      formatWeeklyMenuDomainFailureMessage(domainFailure),
    InfraFailure<WeeklyMenuFailure>(failure: final infraFailure) =>
      formatInfrastructureFailureMessage(infraFailure),
  };
}
