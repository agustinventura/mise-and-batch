import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';

String mealSlotLabel(MealSlotType slot) {
  return switch (slot) {
    MealSlotType.breakfast => 'Desayuno',
    MealSlotType.lunch => 'Almuerzo',
    MealSlotType.snack => 'Merienda',
    MealSlotType.dinner => 'Cena',
  };
}

String formatMealSlotsSummary(Iterable<MealSlotType> slots) {
  final sorted =
      slots.toSet().toList()
        ..sort((a, b) => a.sortIndex.compareTo(b.sortIndex));
  return sorted.map(mealSlotLabel).join(' · ');
}
