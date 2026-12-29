import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';

sealed class QuantityFailure {
  const QuantityFailure();
}

final class InvalidQuantityFormat extends QuantityFailure {
  const InvalidQuantityFormat();
}

final class NonPositiveQuantity extends QuantityFailure {
  const NonPositiveQuantity();
}

final class QuantityNotAllowedForToTaste extends QuantityFailure {
  const QuantityNotAllowedForToTaste();
}

final class IncompatibleUnitAdjustment extends QuantityFailure {
  const IncompatibleUnitAdjustment({
    required this.currentUnit,
    required this.requestedUnit,
  });

  final CanonicalUnit currentUnit;
  final CanonicalUnit requestedUnit;
}
