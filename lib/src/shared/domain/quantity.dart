import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final RegExp _quantityPattern = RegExp(r'^([+-])?(\d+)(?:[.,](\d+))?$');

final class Quantity implements Comparable<Quantity> {
  const Quantity._(this.scaledTenThousandths);

  static const int scale = 10000;
  static const int maxIntegerPart = 99999999;
  static const int maxScaledTenThousandths = 999999999999;

  final int scaledTenThousandths;

  static Result<Quantity, QuantityFailure> fromScaled(int scaled) {
    if (scaled <= 0) {
      return const Failure(NonPositiveQuantity());
    }
    if (scaled > maxScaledTenThousandths) {
      return const Failure(InvalidQuantityFormat());
    }
    return Success(Quantity._(scaled));
  }

  static Result<Quantity, QuantityFailure> parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const Failure(InvalidQuantityFormat());
    }

    final match = _quantityPattern.firstMatch(trimmed);
    if (match == null) {
      return const Failure(InvalidQuantityFormat());
    }

    final sign = match.group(1);
    final integerText = match.group(2)!;
    final fractionText = match.group(3) ?? '';

    if (fractionText.length > 4) {
      return const Failure(InvalidQuantityFormat());
    }

    if (sign == '-') {
      return const Failure(NonPositiveQuantity());
    }

    final normalizedInt = integerText.replaceFirst(RegExp(r'^0+'), '');
    if (normalizedInt.length > 8) {
      return const Failure(InvalidQuantityFormat());
    }

    final intPart = normalizedInt.isEmpty ? 0 : int.parse(normalizedInt);
    final fracPart =
        fractionText.isEmpty ? 0 : int.parse(fractionText.padRight(4, '0'));
    final scaled = intPart * scale + fracPart;

    return fromScaled(scaled);
  }

  Quantity scaleByTenths(int tenths) {
    if (tenths <= 0) {
      throw ArgumentError.value(tenths, 'tenths', 'Debe ser mayor que cero.');
    }
    final scaled = (scaledTenThousandths * tenths) ~/ 10;
    final clamped = scaled > 0 ? scaled : 1;
    if (clamped > maxScaledTenThousandths) {
      throw StateError('El escalado excede NUMERIC(12, 4).');
    }
    return Quantity._(clamped);
  }

  Quantity add(Quantity other) {
    final sum = scaledTenThousandths + other.scaledTenThousandths;
    if (sum > maxScaledTenThousandths) {
      throw StateError('La suma excede NUMERIC(12, 4).');
    }
    return Quantity._(sum);
  }

  Quantity operator +(Quantity other) => add(other);

  String toSqlDecimalString() {
    final intPart = scaledTenThousandths ~/ scale;
    final fracPart = (scaledTenThousandths % scale).toString().padLeft(4, '0');
    return '$intPart.$fracPart';
  }

  String formatClean({String decimalSeparator = ','}) {
    if (scaledTenThousandths >= 100) {
      final hundredths = scaledTenThousandths ~/ 100;
      final intPart = hundredths ~/ 100;
      final fracPart = hundredths % 100;
      if (fracPart == 0) {
        return '$intPart';
      }
      final trimmedFrac = fracPart
          .toString()
          .padLeft(2, '0')
          .replaceFirst(RegExp(r'0+$'), '');
      return '$intPart$decimalSeparator$trimmedFrac';
    }

    final trimmedFrac = scaledTenThousandths
        .toString()
        .padLeft(4, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '0$decimalSeparator$trimmedFrac';
  }

  @override
  int compareTo(Quantity other) =>
      scaledTenThousandths.compareTo(other.scaledTenThousandths);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Quantity && other.scaledTenThousandths == scaledTenThousandths);

  @override
  int get hashCode => scaledTenThousandths.hashCode;

  @override
  String toString() => 'Quantity(${toSqlDecimalString()})';
}

final class MeasuredQuantity {
  const MeasuredQuantity({required this.quantity, required this.unit});

  final Quantity quantity;
  final CanonicalUnit unit;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MeasuredQuantity &&
          other.quantity == quantity &&
          other.unit == unit);

  @override
  int get hashCode => Object.hash(quantity, unit);

  @override
  String toString() => 'MeasuredQuantity($quantity, $unit)';
}

MeasuredQuantity normalizeMetric(Quantity quantity, CanonicalUnit unit) {
  if (!unit.isNumeric) {
    throw ArgumentError.value(
      unit,
      'unit',
      'No se puede normalizar la unidad al_gusto.',
    );
  }

  return switch (unit.family) {
    UnitFamily.weight => _normalizeBaseThousand(
      quantity: quantity,
      isLargeUnit: unit == CanonicalUnit.kilograms,
      smallUnit: CanonicalUnit.grams,
      largeUnit: CanonicalUnit.kilograms,
    ),
    UnitFamily.volume => _normalizeBaseThousand(
      quantity: quantity,
      isLargeUnit: unit == CanonicalUnit.liters,
      smallUnit: CanonicalUnit.milliliters,
      largeUnit: CanonicalUnit.liters,
    ),
    UnitFamily.units ||
    UnitFamily.tablespoons => MeasuredQuantity(quantity: quantity, unit: unit),
    UnitFamily.toTaste =>
      throw StateError('Inalcanzable: toTaste ya validado.'),
  };
}

MeasuredQuantity _normalizeBaseThousand({
  required Quantity quantity,
  required bool isLargeUnit,
  required CanonicalUnit smallUnit,
  required CanonicalUnit largeUnit,
}) {
  const thresholdScaled = 1000 * Quantity.scale;
  final baseScaled =
      isLargeUnit
          ? quantity.scaledTenThousandths * 1000
          : quantity.scaledTenThousandths;

  if (baseScaled >= thresholdScaled) {
    final result = Quantity.fromScaled(baseScaled ~/ 1000);
    if (result is Success<Quantity, QuantityFailure>) {
      return MeasuredQuantity(quantity: result.value, unit: largeUnit);
    }
    throw StateError('La normalización métrica excede NUMERIC(12, 4).');
  }

  final result = Quantity.fromScaled(baseScaled);
  if (result is Success<Quantity, QuantityFailure>) {
    return MeasuredQuantity(quantity: result.value, unit: smallUnit);
  }
  throw StateError('La normalización métrica produjo un valor inválido.');
}
