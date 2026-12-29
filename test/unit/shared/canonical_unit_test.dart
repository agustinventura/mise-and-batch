import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';

void main() {
  group('CanonicalUnit', () {
    test('define exactamente las 7 unidades canónicas del Slice 0', () {
      expect(CanonicalUnit.values.length, 7);
      expect(CanonicalUnit.values.map((u) => u.dbCode).toList(), [
        'unidades',
        'gramos',
        'kilos',
        'mililitros',
        'litros',
        'cucharadas',
        'al_gusto',
      ]);
    });

    test(
      'fromDbCode resuelve códigos válidos y devuelve null en desconocidos',
      () {
        for (final unit in CanonicalUnit.values) {
          expect(CanonicalUnit.fromDbCode(unit.dbCode), unit);
        }
        expect(CanonicalUnit.fromDbCode('tazas'), isNull);
        expect(CanonicalUnit.fromDbCode(''), isNull);
      },
    );

    test('isNumeric distingue al_gusto del resto de unidades', () {
      expect(CanonicalUnit.toTaste.isNumeric, isFalse);
      for (final unit in CanonicalUnit.values.where(
        (u) => u != CanonicalUnit.toTaste,
      )) {
        expect(unit.isNumeric, isTrue);
      }
    });

    test('compatibleUnits agrupa correctamente peso y volumen', () {
      expect(CanonicalUnit.grams.compatibleUnits, const [
        CanonicalUnit.grams,
        CanonicalUnit.kilograms,
      ]);
      expect(CanonicalUnit.kilograms.compatibleUnits, const [
        CanonicalUnit.grams,
        CanonicalUnit.kilograms,
      ]);
      expect(CanonicalUnit.milliliters.compatibleUnits, const [
        CanonicalUnit.milliliters,
        CanonicalUnit.liters,
      ]);
      expect(CanonicalUnit.liters.compatibleUnits, const [
        CanonicalUnit.milliliters,
        CanonicalUnit.liters,
      ]);
      expect(CanonicalUnit.units.compatibleUnits, const [CanonicalUnit.units]);
      expect(CanonicalUnit.tablespoons.compatibleUnits, const [
        CanonicalUnit.tablespoons,
      ]);
      expect(CanonicalUnit.toTaste.compatibleUnits, const [
        CanonicalUnit.toTaste,
      ]);
    });
  });
}
