enum UnitFamily { units, weight, volume, tablespoons, toTaste }

enum CanonicalUnit {
  units('unidades', UnitFamily.units),
  grams('gramos', UnitFamily.weight),
  kilograms('kilos', UnitFamily.weight),
  milliliters('mililitros', UnitFamily.volume),
  liters('litros', UnitFamily.volume),
  tablespoons('cucharadas', UnitFamily.tablespoons),
  toTaste('al_gusto', UnitFamily.toTaste);

  const CanonicalUnit(this.dbCode, this.family);

  final String dbCode;
  final UnitFamily family;

  bool get isNumeric => this != CanonicalUnit.toTaste;

  List<CanonicalUnit> get compatibleUnits => switch (family) {
    UnitFamily.weight => const [CanonicalUnit.grams, CanonicalUnit.kilograms],
    UnitFamily.volume => const [
      CanonicalUnit.milliliters,
      CanonicalUnit.liters,
    ],
    _ => [this],
  };

  static CanonicalUnit? fromDbCode(String code) {
    for (final unit in values) {
      if (unit.dbCode == code) return unit;
    }
    return null;
  }
}
