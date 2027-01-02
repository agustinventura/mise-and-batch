import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';

sealed class ShoppingListFailure {
  const ShoppingListFailure();
}

final class EmptyFreeItemText extends ShoppingListFailure {
  const EmptyFreeItemText();
}

final class CannotAdjustPurchasedItem extends ShoppingListFailure {
  const CannotAdjustPurchasedItem();
}

final class CannotAdjustFreeItem extends ShoppingListFailure {
  const CannotAdjustFreeItem();
}

final class InvalidQuantityAdjustment extends ShoppingListFailure {
  const InvalidQuantityAdjustment(this.cause);

  final QuantityFailure cause;
}

final class CannotDeleteMenuItemAsFree extends ShoppingListFailure {
  const CannotDeleteMenuItemAsFree();
}

final class ShoppingItemNotFound extends ShoppingListFailure {
  const ShoppingItemNotFound(this.itemId);

  final ShoppingItemId itemId;
}
