import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

Quantity _mustParse(String raw) {
  final result = Quantity.parse(raw);
  expect(result, isA<Success<Quantity, QuantityFailure>>());
  return (result as Success<Quantity, QuantityFailure>).value;
}

QuantityFailure _mustFail(String raw) {
  final result = Quantity.parse(raw);
  expect(result, isA<Failure<Quantity, QuantityFailure>>());
  return (result as Failure<Quantity, QuantityFailure>).error;
}

void main() {
  group('Quantity', () {
    test('parsea enteros y decimales con coma o punto tras trim', () {
      expect(_mustParse(' 500 ').toSqlDecimalString(), '500.0000');
      expect(_mustParse('1,5').toSqlDecimalString(), '1.5000');
      expect(_mustParse('0.25').toSqlDecimalString(), '0.2500');
      expect(_mustParse('+2,125').toSqlDecimalString(), '2.1250');
      expect(_mustParse('0,0001').toSqlDecimalString(), '0.0001');
    });

    test('rechaza formatos inválidos, más de 4 decimales y desbordamiento', () {
      expect(_mustFail(''), isA<InvalidQuantityFormat>());
      expect(_mustFail('   '), isA<InvalidQuantityFormat>());
      expect(_mustFail('abc'), isA<InvalidQuantityFormat>());
      expect(_mustFail('1,2,3'), isA<InvalidQuantityFormat>());
      expect(_mustFail('1.23456'), isA<InvalidQuantityFormat>());
      expect(_mustFail('100000000'), isA<InvalidQuantityFormat>());
    });

    test('rechaza cero y valores negativos con NonPositiveQuantity', () {
      expect(_mustFail('0'), isA<NonPositiveQuantity>());
      expect(_mustFail('0,0000'), isA<NonPositiveQuantity>());
      expect(_mustFail('-0'), isA<NonPositiveQuantity>());
      expect(_mustFail('-1'), isA<NonPositiveQuantity>());
      expect(_mustFail('-0,5'), isA<NonPositiveQuantity>());
    });

    test(
      'mantiene aritmética decimal exacta sin errores de punto flotante',
      () {
        final sum = _mustParse('0,1') + _mustParse('0,2');
        expect(sum, _mustParse('0,3'));
        expect(sum.toSqlDecimalString(), '0.3000');
        expect(sum.formatClean(), '0,3');

        final diffCheck = _mustParse('0,8') + _mustParse('0,4');
        expect(diffCheck, _mustParse('1,2'));
      },
    );

    test('escala por décimas exactas y formatea sin redondear al alza', () {
      final scaled = _mustParse('0,25').scaleByTenths(5);
      expect(scaled.toSqlDecimalString(), '0.1250');
      expect(scaled.formatClean(), '0,12');

      expect(_mustParse('1').scaleByTenths(5).formatClean(), '0,5');
      expect(_mustParse('3').scaleByTenths(5).formatClean(), '1,5');
      expect(_mustParse('2').scaleByTenths(10).formatClean(), '2');
      expect(_mustParse('0,625').scaleByTenths(20).formatClean(), '1,25');
      expect(_mustParse('2').formatClean(decimalSeparator: '.'), '2');
      expect(_mustParse('1,5').formatClean(decimalSeparator: '.'), '1.5');
    });

    test('conserva decimales exactos para valores < 0,01 sin mostrar 0', () {
      final tiny = _mustParse('0,01').scaleByTenths(5);
      expect(tiny.toSqlDecimalString(), '0.0050');
      expect(tiny.formatClean(), '0,005');
      expect(_mustParse('0,0001').formatClean(), '0,0001');
    });

    test('fromScaled aplica límites de NUMERIC(12, 4)', () {
      expect(Quantity.fromScaled(0), isA<Failure<Quantity, QuantityFailure>>());
      expect(
        Quantity.fromScaled(-5),
        isA<Failure<Quantity, QuantityFailure>>(),
      );
      expect(
        Quantity.fromScaled(Quantity.maxScaledTenThousandths + 1),
        isA<Failure<Quantity, QuantityFailure>>(),
      );
      expect(
        Quantity.fromScaled(Quantity.maxScaledTenThousandths),
        isA<Success<Quantity, QuantityFailure>>(),
      );
    });
  });

  group('normalizeMetric', () {
    test(
      'convierte peso entre gramos y kilos en el umbral exacto de 1000 g',
      () {
        final below = normalizeMetric(_mustParse('999'), CanonicalUnit.grams);
        expect(below.unit, CanonicalUnit.grams);
        expect(below.quantity.formatClean(), '999');

        final exact = normalizeMetric(_mustParse('1000'), CanonicalUnit.grams);
        expect(exact.unit, CanonicalUnit.kilograms);
        expect(exact.quantity.formatClean(), '1');

        final above = normalizeMetric(_mustParse('1250'), CanonicalUnit.grams);
        expect(above.unit, CanonicalUnit.kilograms);
        expect(above.quantity.formatClean(), '1,25');

        final fromKg = normalizeMetric(
          _mustParse('0,8'),
          CanonicalUnit.kilograms,
        );
        expect(fromKg.unit, CanonicalUnit.grams);
        expect(fromKg.quantity.formatClean(), '800');
      },
    );

    test(
      'convierte volumen entre mililitros y litros en el umbral de 1000 ml',
      () {
        final below = normalizeMetric(
          _mustParse('999'),
          CanonicalUnit.milliliters,
        );
        expect(below.unit, CanonicalUnit.milliliters);
        expect(below.quantity.formatClean(), '999');

        final exact = normalizeMetric(
          _mustParse('1000'),
          CanonicalUnit.milliliters,
        );
        expect(exact.unit, CanonicalUnit.liters);
        expect(exact.quantity.formatClean(), '1');

        final fromLiters = normalizeMetric(
          _mustParse('0,75'),
          CanonicalUnit.liters,
        );
        expect(fromLiters.unit, CanonicalUnit.milliliters);
        expect(fromLiters.quantity.formatClean(), '750');
      },
    );

    test(
      'mantiene unidades y cucharadas sin conversión y rechaza al_gusto',
      () {
        expect(
          normalizeMetric(_mustParse('1500'), CanonicalUnit.units),
          MeasuredQuantity(
            quantity: _mustParse('1500'),
            unit: CanonicalUnit.units,
          ),
        );
        expect(
          normalizeMetric(_mustParse('1200'), CanonicalUnit.tablespoons),
          MeasuredQuantity(
            quantity: _mustParse('1200'),
            unit: CanonicalUnit.tablespoons,
          ),
        );
        expect(
          () => normalizeMetric(_mustParse('1'), CanonicalUnit.toTaste),
          throwsArgumentError,
        );
      },
    );
  });
}
