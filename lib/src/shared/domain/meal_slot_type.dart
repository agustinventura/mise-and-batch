enum MealSlotType {
  breakfast('desayuno', 0),
  lunch('almuerzo', 1),
  snack('merienda', 2),
  dinner('cena', 3);

  const MealSlotType(this.dbCode, this.sortIndex);

  final String dbCode;
  final int sortIndex;

  static MealSlotType? fromDbCode(String code) {
    for (final slot in values) {
      if (slot.dbCode == code) {
        return slot;
      }
    }
    return null;
  }
}
