import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

final class RecipeIngredientInput {
  const RecipeIngredientInput({
    this.id,
    required this.name,
    required this.unit,
    this.rawQuantity,
  });

  final RecipeIngredientId? id;
  final String name;
  final CanonicalUnit unit;
  final String? rawQuantity;
}

final class RecipeIngredient {
  RecipeIngredient._({
    required this.id,
    required this.name,
    required this.unit,
    required this.quantity,
    required this.sortOrder,
  });

  final RecipeIngredientId id;
  final String name;
  final CanonicalUnit unit;
  final Quantity? quantity;
  final int sortOrder;

  static Result<RecipeIngredient, RecipeFailure> create({
    required RecipeIngredientId id,
    required int ingredientIndex,
    required String name,
    required CanonicalUnit unit,
    String? rawQuantity,
    required int sortOrder,
  }) {
    if (sortOrder < 0) {
      throw ArgumentError.value(
        sortOrder,
        'sortOrder',
        'El orden no puede ser negativo.',
      );
    }

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      return Failure(EmptyIngredientName(ingredientIndex));
    }

    if (unit == CanonicalUnit.toTaste) {
      if (rawQuantity != null && rawQuantity.trim().isNotEmpty) {
        return Failure(
          InvalidIngredientQuantity(
            ingredientIndex: ingredientIndex,
            cause: const QuantityNotAllowedForToTaste(),
          ),
        );
      }
      return Success(
        RecipeIngredient._(
          id: id,
          name: trimmedName,
          unit: unit,
          quantity: null,
          sortOrder: sortOrder,
        ),
      );
    }

    if (rawQuantity == null || rawQuantity.trim().isEmpty) {
      return Failure(
        InvalidIngredientQuantity(
          ingredientIndex: ingredientIndex,
          cause: const InvalidQuantityFormat(),
        ),
      );
    }

    final parsedQuantity = Quantity.parse(rawQuantity);
    return switch (parsedQuantity) {
      Failure<Quantity, QuantityFailure>(error: final cause) => Failure(
        InvalidIngredientQuantity(
          ingredientIndex: ingredientIndex,
          cause: cause,
        ),
      ),
      Success<Quantity, QuantityFailure>(value: final quantity) => Success(
        RecipeIngredient._(
          id: id,
          name: trimmedName,
          unit: unit,
          quantity: quantity,
          sortOrder: sortOrder,
        ),
      ),
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RecipeIngredient &&
          other.id == id &&
          other.name == name &&
          other.unit == unit &&
          other.quantity == quantity &&
          other.sortOrder == sortOrder);

  @override
  int get hashCode => Object.hash(id, name, unit, quantity, sortOrder);

  @override
  String toString() =>
      'RecipeIngredient($id, "$name", $unit, $quantity, order: $sortOrder)';
}
