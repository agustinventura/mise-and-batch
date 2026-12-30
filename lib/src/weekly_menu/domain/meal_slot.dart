import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';

enum DayOfWeek {
  monday(1),
  tuesday(2),
  wednesday(3),
  thursday(4),
  friday(5),
  saturday(6),
  sunday(7);

  const DayOfWeek(this.isoNumber);

  final int isoNumber;

  static DayOfWeek? fromIsoNumber(int isoNumber) {
    for (final day in values) {
      if (day.isoNumber == isoNumber) {
        return day;
      }
    }
    return null;
  }
}

final class MealSlot implements Comparable<MealSlot> {
  const MealSlot(this.dayOfWeek, this.slotType);

  final DayOfWeek dayOfWeek;
  final MealSlotType slotType;

  static const List<MealSlot> all = [
    MealSlot(DayOfWeek.monday, MealSlotType.breakfast),
    MealSlot(DayOfWeek.monday, MealSlotType.lunch),
    MealSlot(DayOfWeek.monday, MealSlotType.snack),
    MealSlot(DayOfWeek.monday, MealSlotType.dinner),
    MealSlot(DayOfWeek.tuesday, MealSlotType.breakfast),
    MealSlot(DayOfWeek.tuesday, MealSlotType.lunch),
    MealSlot(DayOfWeek.tuesday, MealSlotType.snack),
    MealSlot(DayOfWeek.tuesday, MealSlotType.dinner),
    MealSlot(DayOfWeek.wednesday, MealSlotType.breakfast),
    MealSlot(DayOfWeek.wednesday, MealSlotType.lunch),
    MealSlot(DayOfWeek.wednesday, MealSlotType.snack),
    MealSlot(DayOfWeek.wednesday, MealSlotType.dinner),
    MealSlot(DayOfWeek.thursday, MealSlotType.breakfast),
    MealSlot(DayOfWeek.thursday, MealSlotType.lunch),
    MealSlot(DayOfWeek.thursday, MealSlotType.snack),
    MealSlot(DayOfWeek.thursday, MealSlotType.dinner),
    MealSlot(DayOfWeek.friday, MealSlotType.breakfast),
    MealSlot(DayOfWeek.friday, MealSlotType.lunch),
    MealSlot(DayOfWeek.friday, MealSlotType.snack),
    MealSlot(DayOfWeek.friday, MealSlotType.dinner),
    MealSlot(DayOfWeek.saturday, MealSlotType.breakfast),
    MealSlot(DayOfWeek.saturday, MealSlotType.lunch),
    MealSlot(DayOfWeek.saturday, MealSlotType.snack),
    MealSlot(DayOfWeek.saturday, MealSlotType.dinner),
    MealSlot(DayOfWeek.sunday, MealSlotType.breakfast),
    MealSlot(DayOfWeek.sunday, MealSlotType.lunch),
    MealSlot(DayOfWeek.sunday, MealSlotType.snack),
    MealSlot(DayOfWeek.sunday, MealSlotType.dinner),
  ];

  @override
  int compareTo(MealSlot other) {
    final byDay = dayOfWeek.isoNumber.compareTo(other.dayOfWeek.isoNumber);
    if (byDay != 0) return byDay;
    return slotType.sortIndex.compareTo(other.slotType.sortIndex);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MealSlot &&
          other.dayOfWeek == dayOfWeek &&
          other.slotType == slotType);

  @override
  int get hashCode => Object.hash(dayOfWeek, slotType);

  @override
  String toString() => 'MealSlot(${dayOfWeek.name}, ${slotType.dbCode})';
}
