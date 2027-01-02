import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/application/add_free_shopping_item_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/adjust_pending_menu_item_quantity_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/delete_free_shopping_item_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/application/toggle_shopping_item_purchased_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';

final shoppingListHouseholdIdProvider = Provider<HouseholdId>(
  (ref) =>
      throw UnimplementedError(
        'Override shoppingListHouseholdIdProvider in root',
      ),
);

final shoppingListRepositoryPortProvider = Provider<ShoppingListRepositoryPort>(
  (ref) =>
      throw UnimplementedError(
        'Override shoppingListRepositoryPortProvider in root',
      ),
);

final shoppingListStreamProvider = StreamProvider<ShoppingList>((ref) {
  final householdId = ref.watch(shoppingListHouseholdIdProvider);
  final repository = ref.watch(shoppingListRepositoryPortProvider);
  return repository.watchShoppingList(householdId);
});

final addFreeShoppingItemUseCaseProvider = Provider<AddFreeShoppingItemUseCase>(
  (ref) => AddFreeShoppingItemUseCase(
    shoppingListRepository: ref.watch(shoppingListRepositoryPortProvider),
    idGenerator: ref.watch(idGeneratorPortProvider),
  ),
);

final deleteFreeShoppingItemUseCaseProvider =
    Provider<DeleteFreeShoppingItemUseCase>(
      (ref) => DeleteFreeShoppingItemUseCase(
        shoppingListRepository: ref.watch(shoppingListRepositoryPortProvider),
      ),
    );

final toggleShoppingItemPurchasedUseCaseProvider =
    Provider<ToggleShoppingItemPurchasedUseCase>(
      (ref) => ToggleShoppingItemPurchasedUseCase(
        shoppingListRepository: ref.watch(shoppingListRepositoryPortProvider),
      ),
    );

final adjustPendingMenuItemQuantityUseCaseProvider =
    Provider<AdjustPendingMenuItemQuantityUseCase>(
      (ref) => AdjustPendingMenuItemQuantityUseCase(
        shoppingListRepository: ref.watch(shoppingListRepositoryPortProvider),
      ),
    );
