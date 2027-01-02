import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_error_mapper.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/shopping_list/application/ports/shopping_list_repository_port.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseShoppingListRepository
    implements ShoppingListRepositoryPort {
  SupabaseShoppingListRepository({
    required SupabaseClient client,
    required SupabaseSyncStatusController syncStatusController,
    required DiagnosticLogger logger,
    this.onActiveMenuReset,
    Duration timeout = const Duration(seconds: 6),
  }) : _client = client,
       _syncStatusController = syncStatusController,
       _logger = logger,
       _timeout = timeout;

  static const String _module = 'shopping_list';
  static const String _selectColumns =
      'id, household_id, origin, display_name, quantity, canonical_unit, '
      'is_purchased, created_at';
  static int _channelSequence = 0;

  final SupabaseClient _client;
  final SupabaseSyncStatusController _syncStatusController;
  final DiagnosticLogger _logger;
  final void Function(HouseholdId householdId)? onActiveMenuReset;
  final Duration _timeout;

  final Map<String, Set<void Function()>> _reconcilersByHousehold = {};
  final Map<String, Set<Future<void>>> _pendingInitialFetches = {};

  @override
  Future<Result<ShoppingList, InfrastructureFailure>> getShoppingList(
    HouseholdId householdId,
  ) async {
    try {
      final rows = await _client
          .from('shopping_list_items')
          .select(_selectColumns)
          .eq('household_id', householdId.value)
          .timeout(_timeout);

      final items = rows.map(_mapRow).toList()..sort(ShoppingList.compareItems);
      return Success(ShoppingList(householdId: householdId, items: items));
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'getShoppingList',
        ),
      );
    }
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> replacePendingMenuItems({
    required HouseholdId householdId,
    required List<MenuShoppingItem> newPendingItems,
  }) async {
    await _awaitPendingInitialFetches(householdId);
    try {
      final payload = [
        for (final item in newPendingItems)
          <String, Object?>{
            'id': item.id.value,
            'display_name': item.displayName,
            'canonical_unit': item.unit.dbCode,
            'quantity': item.quantity?.toSqlDecimalString(),
          },
      ];

      await _client
          .rpc<void>(
            'replace_pending_menu_items',
            params: {'p_household_id': householdId.value, 'p_items': payload},
          )
          .timeout(_timeout);

      _notifyReconcilers(householdId);
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'replacePendingMenuItems',
        ),
      );
    }
  }

  @override
  Future<Result<FreeShoppingItem, InfrastructureFailure>> addFreeItem(
    FreeShoppingItem item,
  ) async {
    await _awaitPendingInitialFetches(item.householdId);
    try {
      await _client
          .from('shopping_list_items')
          .insert({
            'id': item.id.value,
            'household_id': item.householdId.value,
            'origin': 'free',
            'display_name': item.displayName,
            'canonical_unit': null,
            'quantity': null,
            'is_purchased': false,
          })
          .timeout(_timeout);

      _notifyReconcilers(item.householdId);
      return Success(item);
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'addFreeItem',
        ),
      );
    }
  }

  @override
  Future<Result<Unit, AppFailure<ShoppingListFailure>>> deleteFreeItem({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
  }) async {
    await _awaitPendingInitialFetches(householdId);
    try {
      final deletedRows = await _client
          .from('shopping_list_items')
          .delete()
          .eq('id', itemId.value)
          .eq('household_id', householdId.value)
          .eq('origin', 'free')
          .select('id')
          .timeout(_timeout);

      if (deletedRows.isEmpty) {
        final existing = await _client
            .from('shopping_list_items')
            .select('origin')
            .eq('id', itemId.value)
            .eq('household_id', householdId.value)
            .maybeSingle()
            .timeout(_timeout);
        if (existing != null && existing['origin'] == 'menu') {
          return const Failure(BusinessFailure(CannotDeleteMenuItemAsFree()));
        }
        return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
      }

      _notifyReconcilers(householdId);
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'deleteFreeItem',
          ),
        ),
      );
    }
  }

  @override
  Future<Result<Unit, AppFailure<ShoppingListFailure>>> setItemPurchased({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required bool isPurchased,
  }) async {
    await _awaitPendingInitialFetches(householdId);
    try {
      final updatedRows = await _client
          .from('shopping_list_items')
          .update({'is_purchased': isPurchased})
          .eq('id', itemId.value)
          .eq('household_id', householdId.value)
          .select('id')
          .timeout(_timeout);

      if (updatedRows.isEmpty) {
        return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
      }

      _notifyReconcilers(householdId);
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'setItemPurchased',
          ),
        ),
      );
    }
  }

  @override
  Future<Result<Unit, AppFailure<ShoppingListFailure>>>
  adjustPendingMenuItemQuantity({
    required HouseholdId householdId,
    required ShoppingItemId itemId,
    required Quantity newQuantity,
    required CanonicalUnit newUnit,
  }) async {
    await _awaitPendingInitialFetches(householdId);
    if (!newUnit.isNumeric) {
      return const Failure(
        BusinessFailure(
          InvalidQuantityAdjustment(QuantityNotAllowedForToTaste()),
        ),
      );
    }
    try {
      final updatedRows = await _client
          .from('shopping_list_items')
          .update({
            'quantity': newQuantity.toSqlDecimalString(),
            'canonical_unit': newUnit.dbCode,
          })
          .eq('id', itemId.value)
          .eq('household_id', householdId.value)
          .eq('origin', 'menu')
          .eq('is_purchased', false)
          .neq('canonical_unit', 'al_gusto')
          .select('id')
          .timeout(_timeout);

      if (updatedRows.isEmpty) {
        final existing = await _client
            .from('shopping_list_items')
            .select('origin, is_purchased, canonical_unit')
            .eq('id', itemId.value)
            .eq('household_id', householdId.value)
            .maybeSingle()
            .timeout(_timeout);
        if (existing == null) {
          return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
        }
        if (existing['origin'] == 'free') {
          return const Failure(BusinessFailure(CannotAdjustFreeItem()));
        }
        if (existing['is_purchased'] == true) {
          return const Failure(BusinessFailure(CannotAdjustPurchasedItem()));
        }
        if (existing['canonical_unit'] == 'al_gusto') {
          return const Failure(
            BusinessFailure(
              InvalidQuantityAdjustment(QuantityNotAllowedForToTaste()),
            ),
          );
        }
        return Failure(BusinessFailure(ShoppingItemNotFound(itemId)));
      }

      _notifyReconcilers(householdId);
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'adjustPendingMenuItemQuantity',
          ),
        ),
      );
    }
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> resetActiveMenuAndClearPurchased(
    HouseholdId householdId,
  ) async {
    await _awaitPendingInitialFetches(householdId);
    try {
      await _client
          .rpc<void>(
            'reset_active_menu_and_clear_purchased',
            params: {'p_household_id': householdId.value},
          )
          .timeout(_timeout);

      onActiveMenuReset?.call(householdId);
      _notifyReconcilers(householdId);
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'resetActiveMenuAndClearPurchased',
        ),
      );
    }
  }

  @override
  Stream<ShoppingList> watchShoppingList(HouseholdId householdId) {
    late final StreamController<ShoppingList> controller;
    RealtimeChannel? channel;
    final itemsById = <String, ShoppingListItem>{};
    var cancelled = false;
    var hasSubscribedOnce = false;
    var hasLoadedInitial = false;
    var isRefreshing = false;
    var refreshPending = false;
    ShoppingList? lastEmitted;

    void emitCurrentState() {
      if (cancelled || controller.isClosed) {
        return;
      }
      final items = itemsById.values.toList()..sort(ShoppingList.compareItems);
      final next = ShoppingList(householdId: householdId, items: items);
      if (lastEmitted == null || lastEmitted != next) {
        lastEmitted = next;
        controller.add(next);
      }
    }

    Future<void> refreshSnapshot() async {
      if (cancelled) {
        return;
      }
      if (isRefreshing) {
        refreshPending = true;
        return;
      }
      isRefreshing = true;
      try {
        do {
          refreshPending = false;
          final result = await getShoppingList(householdId);
          if (cancelled || controller.isClosed) {
            return;
          }
          if (result is Success<ShoppingList, InfrastructureFailure>) {
            itemsById
              ..clear()
              ..addEntries(
                result.value.items.map((item) => MapEntry(item.id.value, item)),
              );
            hasLoadedInitial = true;
            emitCurrentState();
          }
        } while (refreshPending && !cancelled && !controller.isClosed);
      } finally {
        isRefreshing = false;
      }
    }

    void triggerImmediateReconcile() {
      if (cancelled || controller.isClosed) {
        return;
      }
      unawaited(refreshSnapshot());
    }

    void applyRealtimeChange(PostgresChangePayload payload) {
      if (cancelled || controller.isClosed) {
        return;
      }
      if (!hasLoadedInitial) {
        unawaited(refreshSnapshot());
        return;
      }
      try {
        switch (payload.eventType) {
          case PostgresChangeEvent.insert:
          case PostgresChangeEvent.update:
            final mapped = _mapRow(payload.newRecord);
            if (mapped.householdId == householdId) {
              itemsById[mapped.id.value] = mapped;
              emitCurrentState();
            }
          case PostgresChangeEvent.delete:
            final deletedId = payload.oldRecord['id'];
            if (deletedId is String && itemsById.remove(deletedId) != null) {
              emitCurrentState();
            } else {
              unawaited(refreshSnapshot());
            }
          case PostgresChangeEvent.all:
            unawaited(refreshSnapshot());
        }
      } catch (error, stackTrace) {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'watchShoppingList.applyRealtimeChange',
          code: error.runtimeType.toString(),
          message: error.toString(),
          error: error,
          stackTrace: stackTrace,
        );
        unawaited(refreshSnapshot());
      }
    }

    Future<void> detachChannel() async {
      final activeChannel = channel;
      channel = null;
      if (activeChannel != null) {
        try {
          await _client.removeChannel(activeChannel);
        } catch (error, stackTrace) {
          _logger.log(
            level: DiagnosticLevel.warning,
            module: _module,
            operation: 'watchShoppingList.removeChannel',
            code: error.runtimeType.toString(),
            message: error.toString(),
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    }

    controller = StreamController<ShoppingList>(
      onListen: () {
        final key = householdId.value;
        final initialFetch = refreshSnapshot();
        _pendingInitialFetches.putIfAbsent(key, () => {}).add(initialFetch);
        unawaited(
          initialFetch.whenComplete(() {
            final set = _pendingInitialFetches[key];
            set?.remove(initialFetch);
            if (set != null && set.isEmpty) {
              _pendingInitialFetches.remove(key);
            }
          }),
        );

        _reconcilersByHousehold
            .putIfAbsent(key, () => {})
            .add(triggerImmediateReconcile);

        final filter = PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'household_id',
          value: key,
        );

        channel = _client
            .channel('shopping_list:$key:${_channelSequence++}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'shopping_list_items',
              filter: filter,
              callback: applyRealtimeChange,
            )
            .subscribe((status, error) {
              if (cancelled) {
                return;
              }
              _syncStatusController.updateFromRealtimeStatus(status);
              if (error != null) {
                _logger.log(
                  level: DiagnosticLevel.warning,
                  module: _module,
                  operation: 'watchShoppingList.realtimeStatus',
                  code: status.name,
                  message: error.toString(),
                  error: error,
                );
              }
              if (status == RealtimeSubscribeStatus.subscribed) {
                if (hasSubscribedOnce ||
                    (lastEmitted == null && !isRefreshing)) {
                  unawaited(refreshSnapshot());
                }
                hasSubscribedOnce = true;
              }
            });
      },
      onCancel: () async {
        cancelled = true;
        final key = householdId.value;
        final reconcilers = _reconcilersByHousehold[key];
        reconcilers?.remove(triggerImmediateReconcile);
        if (reconcilers != null && reconcilers.isEmpty) {
          _reconcilersByHousehold.remove(key);
        }
        await detachChannel();
        if (!controller.isClosed) {
          unawaited(controller.close());
        }
      },
    );

    return controller.stream;
  }

  Future<void> _awaitPendingInitialFetches(HouseholdId householdId) async {
    final pending = _pendingInitialFetches[householdId.value];
    if (pending == null || pending.isEmpty) {
      return;
    }
    await Future.wait(List<Future<void>>.of(pending));
  }

  void _notifyReconcilers(HouseholdId householdId) {
    final reconcilers = _reconcilersByHousehold[householdId.value];
    if (reconcilers == null || reconcilers.isEmpty) {
      return;
    }
    for (final reconcile in List<void Function()>.of(reconcilers)) {
      reconcile();
    }
  }

  ShoppingListItem _mapRow(Map<String, Object?> row) {
    final id = ShoppingItemId(_readString(row, 'id'));
    final householdId = HouseholdId(_readString(row, 'household_id'));
    final origin = _readString(row, 'origin');
    final displayName = _readString(row, 'display_name');
    final isPurchased = row['is_purchased'] == true;
    final createdAt = DateTime.parse(_readString(row, 'created_at')).toUtc();

    if (origin == 'free') {
      final result = FreeShoppingItem.create(
        id: id,
        householdId: householdId,
        displayName: displayName,
        isPurchased: isPurchased,
        createdAt: createdAt,
      );
      return switch (result) {
        Success<FreeShoppingItem, ShoppingListFailure>(value: final item) =>
          item,
        Failure<FreeShoppingItem, ShoppingListFailure>(error: final failure) =>
          throw FormatException('Ítem libre inválido en BD ($id): $failure'),
      };
    }

    if (origin == 'menu') {
      final unitCode = _readString(row, 'canonical_unit');
      final unit = CanonicalUnit.fromDbCode(unitCode);
      if (unit == null) {
        throw FormatException('Unidad canónica desconocida: "$unitCode".');
      }

      Quantity? quantity;
      final rawQuantity = row['quantity'];
      if (rawQuantity != null) {
        final parsed = Quantity.parse(rawQuantity.toString());
        quantity = switch (parsed) {
          Success<Quantity, QuantityFailure>(value: final qty) => qty,
          Failure<Quantity, QuantityFailure>(error: final failure) =>
            throw FormatException(
              'Cantidad inválida en BD ($id): "$rawQuantity" ($failure)',
            ),
        };
      }

      final result = MenuShoppingItem.create(
        id: id,
        householdId: householdId,
        displayName: displayName,
        unit: unit,
        quantity: quantity,
        isPurchased: isPurchased,
        createdAt: createdAt,
      );
      return switch (result) {
        Success<MenuShoppingItem, ShoppingListFailure>(value: final item) =>
          item,
        Failure<MenuShoppingItem, ShoppingListFailure>(error: final failure) =>
          throw FormatException('Ítem de menú inválido en BD ($id): $failure'),
      };
    }

    throw FormatException('Origen desconocido en shopping_list_items: $origin');
  }

  String _readString(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is String) {
      return value;
    }
    throw FormatException(
      'Campo "$key" ausente o inválido en shopping_list_items.',
    );
  }
}
