import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';

enum Multiplier {
  half(tenths: 5, dbValue: '0.5'),
  single(tenths: 10, dbValue: '1.0'),
  doubleBatch(tenths: 20, dbValue: '2.0');

  const Multiplier({required this.tenths, required this.dbValue});

  final int tenths;
  final String dbValue;

  Quantity? scaleIngredientQuantity({
    required CanonicalUnit unit,
    required Quantity? quantity,
  }) {
    if (!unit.isNumeric || quantity == null) {
      return null;
    }
    return quantity.scaleByTenths(tenths);
  }

  static Multiplier? fromDbValue(String value) {
    return switch (value.trim()) {
      '0.5' => Multiplier.half,
      '1.0' || '1' => Multiplier.single,
      '2.0' || '2' => Multiplier.doubleBatch,
      _ => null,
    };
  }
}
