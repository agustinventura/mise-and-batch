import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';

final class ConsolidatedIngredient {
  const ConsolidatedIngredient({
    required this.displayName,
    required this.unit,
    required this.quantity,
  });

  final String displayName;
  final CanonicalUnit unit;
  final Quantity? quantity;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConsolidatedIngredient &&
          other.displayName == displayName &&
          other.unit == unit &&
          other.quantity == quantity);

  @override
  int get hashCode => Object.hash(displayName, unit, quantity);

  @override
  String toString() =>
      'ConsolidatedIngredient("$displayName", $unit, $quantity)';
}

final class _AccumulationBucket {
  _AccumulationBucket({
    required this.displayName,
    required this.family,
    required this.baseUnit,
    required this.accumulatedBaseScaled,
  });

  final String displayName;
  final UnitFamily family;
  final CanonicalUnit baseUnit;
  int accumulatedBaseScaled;
}

final class ConsolidationEngine {
  const ConsolidationEngine();

  List<ConsolidatedIngredient> consolidate({
    required ActiveWeeklyMenu menu,
    required List<Recipe> recipes,
  }) {
    final recipesById = <RecipeId, Recipe>{
      for (final recipe in recipes) recipe.id: recipe,
    };

    final sortedAssignments = List<DishAssignment>.of(menu.assignments)
      ..sort((a, b) {
        final bySlot = a.slot.compareTo(b.slot);
        if (bySlot != 0) return bySlot;
        final byCreatedAt = a.createdAt.compareTo(b.createdAt);
        if (byCreatedAt != 0) return byCreatedAt;
        return a.id.value.compareTo(b.id.value);
      });

    final buckets = <(String, UnitFamily), _AccumulationBucket>{};

    for (final assignment in sortedAssignments) {
      final recipe = recipesById[assignment.recipeId];
      if (recipe == null) {
        continue;
      }

      final sortedIngredients = List<RecipeIngredient>.of(recipe.ingredients)
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

      for (final ingredient in sortedIngredients) {
        final trimmedName = ingredient.name.trim();
        final key = (trimmedName.toLowerCase(), ingredient.unit.family);
        final existing = buckets[key];

        if (ingredient.unit == CanonicalUnit.toTaste) {
          if (existing == null) {
            buckets[key] = _AccumulationBucket(
              displayName: trimmedName,
              family: UnitFamily.toTaste,
              baseUnit: CanonicalUnit.toTaste,
              accumulatedBaseScaled: 0,
            );
          }
          continue;
        }

        final scaled = ingredient.quantity!.scaleByTenths(
          assignment.multiplier.tenths,
        );
        final baseScaled = _toBaseScaled(scaled, ingredient.unit);
        final baseUnit = _baseUnitFor(ingredient.unit);

        if (existing == null) {
          buckets[key] = _AccumulationBucket(
            displayName: trimmedName,
            family: ingredient.unit.family,
            baseUnit: baseUnit,
            accumulatedBaseScaled: baseScaled,
          );
        } else {
          existing.accumulatedBaseScaled += baseScaled;
        }
      }
    }

    final result = <ConsolidatedIngredient>[];
    for (final bucket in buckets.values) {
      if (bucket.family == UnitFamily.toTaste) {
        result.add(
          ConsolidatedIngredient(
            displayName: bucket.displayName,
            unit: CanonicalUnit.toTaste,
            quantity: null,
          ),
        );
        continue;
      }

      final measured = _fromBaseScaled(
        bucket.accumulatedBaseScaled,
        bucket.family,
        bucket.baseUnit,
      );
      result.add(
        ConsolidatedIngredient(
          displayName: bucket.displayName,
          unit: measured.unit,
          quantity: measured.quantity,
        ),
      );
    }

    result.sort((a, b) {
      final byName = a.displayName.toLowerCase().compareTo(
        b.displayName.toLowerCase(),
      );
      if (byName != 0) return byName;
      return a.unit.index.compareTo(b.unit.index);
    });

    return List<ConsolidatedIngredient>.unmodifiable(result);
  }

  int _toBaseScaled(Quantity quantity, CanonicalUnit unit) {
    return switch (unit) {
      CanonicalUnit.kilograms ||
      CanonicalUnit.liters => quantity.scaledTenThousandths * 1000,
      CanonicalUnit.grams ||
      CanonicalUnit.milliliters ||
      CanonicalUnit.units ||
      CanonicalUnit.tablespoons => quantity.scaledTenThousandths,
      CanonicalUnit.toTaste =>
        throw ArgumentError.value(unit, 'unit', 'al_gusto no tiene cantidad.'),
    };
  }

  CanonicalUnit _baseUnitFor(CanonicalUnit unit) {
    return switch (unit.family) {
      UnitFamily.weight => CanonicalUnit.grams,
      UnitFamily.volume => CanonicalUnit.milliliters,
      UnitFamily.units => CanonicalUnit.units,
      UnitFamily.tablespoons => CanonicalUnit.tablespoons,
      UnitFamily.toTaste => CanonicalUnit.toTaste,
    };
  }

  MeasuredQuantity _fromBaseScaled(
    int baseScaled,
    UnitFamily family,
    CanonicalUnit baseUnit,
  ) {
    const thresholdScaled = 1000 * Quantity.scale;

    if ((family == UnitFamily.weight || family == UnitFamily.volume) &&
        baseScaled >= thresholdScaled) {
      final largeUnit =
          family == UnitFamily.weight
              ? CanonicalUnit.kilograms
              : CanonicalUnit.liters;
      final qtyResult = Quantity.fromScaled(baseScaled ~/ 1000);
      return switch (qtyResult) {
        Success<Quantity, QuantityFailure>(value: final quantity) =>
          MeasuredQuantity(quantity: quantity, unit: largeUnit),
        Failure<Quantity, QuantityFailure>() =>
          throw StateError('La consolidación excede NUMERIC(12, 4).'),
      };
    }

    final qtyResult = Quantity.fromScaled(baseScaled);
    return switch (qtyResult) {
      Success<Quantity, QuantityFailure>(value: final quantity) =>
        MeasuredQuantity(quantity: quantity, unit: baseUnit),
      Failure<Quantity, QuantityFailure>() =>
        throw StateError('La consolidación produjo una cantidad inválida.'),
    };
  }
}
