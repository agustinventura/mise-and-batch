import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';

final class AddFreeShoppingItemUseCase {
  AddFreeShoppingItemUseCase({
    required ShoppingListRepositoryPort shoppingListRepository,
    required IdGeneratorPort idGenerator,
    DateTime Function()? now,
  }) : _shoppingListRepository = shoppingListRepository,
       _idGenerator = idGenerator,
       _now = now ?? _defaultNow;

  final ShoppingListRepositoryPort _shoppingListRepository;
  final IdGeneratorPort _idGenerator;
  final DateTime Function() _now;

  static DateTime _defaultNow() => DateTime.now().toUtc();

  Future<Result<FreeShoppingItem, AppFailure<ShoppingListFailure>>> execute({
    required HouseholdId householdId,
    required String rawText,
  }) async {
    final itemResult = FreeShoppingItem.create(
      id: ShoppingItemId(_idGenerator.generateUuid()),
      householdId: householdId,
      displayName: rawText,
      isPurchased: false,
      createdAt: _now(),
    );

    return switch (itemResult) {
      Failure<FreeShoppingItem, ShoppingListFailure>(error: final failure) =>
        Failure(BusinessFailure(failure)),
      Success<FreeShoppingItem, ShoppingListFailure>(value: final item) =>
        switch (await _shoppingListRepository.addFreeItem(item)) {
          Success<FreeShoppingItem, InfrastructureFailure>(
            value: final saved,
          ) =>
            Success(saved),
          Failure<FreeShoppingItem, InfrastructureFailure>(
            error: final failure,
          ) =>
            Failure(InfraFailure(failure)),
        },
    };
  }
}
