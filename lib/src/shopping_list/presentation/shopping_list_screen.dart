import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_ids.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/adjust_quantity_bottom_sheet.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/shopping_list_formatters.dart';

class ShoppingListScreen extends ConsumerStatefulWidget {
  const ShoppingListScreen({super.key, this.appBarActions = const []});

  final List<Widget> appBarActions;

  @override
  ConsumerState<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends ConsumerState<ShoppingListScreen> {
  final TextEditingController _freeItemController = TextEditingController();
  final Set<ShoppingItemId> _togglingItemIds = {};
  final Set<ShoppingItemId> _deletingItemIds = {};
  String? _freeItemError;
  bool _isAddingFreeItem = false;

  @override
  void dispose() {
    _freeItemController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, {VoidCallback? onRetry}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action:
            onRetry != null
                ? SnackBarAction(label: 'Reintentar', onPressed: onRetry)
                : null,
      ),
    );
  }

  Future<void> _addFreeItem() async {
    if (_isAddingFreeItem) {
      return;
    }

    setState(() {
      _isAddingFreeItem = true;
      _freeItemError = null;
    });

    final householdId = ref.read(shoppingListHouseholdIdProvider);
    final result = await ref
        .read(addFreeShoppingItemUseCaseProvider)
        .execute(householdId: householdId, rawText: _freeItemController.text);

    if (!mounted) {
      return;
    }

    setState(() {
      _isAddingFreeItem = false;
    });

    switch (result) {
      case Success<FreeShoppingItem, AppFailure<ShoppingListFailure>>():
        _freeItemController.clear();
      case Failure<FreeShoppingItem, AppFailure<ShoppingListFailure>>(
        error: final appFailure,
      ):
        if (appFailure is BusinessFailure<ShoppingListFailure>) {
          setState(() {
            _freeItemError = formatShoppingListDomainFailureMessage(
              appFailure.failure,
            );
          });
        } else {
          _showSnackBar(
            formatShoppingListFailureMessage(appFailure),
            onRetry: () => unawaited(_addFreeItem()),
          );
        }
    }
  }

  Future<void> _toggleItem(ShoppingListItem item) async {
    if (_togglingItemIds.contains(item.id)) {
      return;
    }

    setState(() {
      _togglingItemIds.add(item.id);
    });

    final householdId = ref.read(shoppingListHouseholdIdProvider);
    final result = await ref
        .read(toggleShoppingItemPurchasedUseCaseProvider)
        .execute(
          householdId: householdId,
          itemId: item.id,
          isPurchased: !item.isPurchased,
        );

    if (!mounted) {
      return;
    }

    setState(() {
      _togglingItemIds.remove(item.id);
    });

    if (result case Failure<Unit, AppFailure<ShoppingListFailure>>(
      error: final appFailure,
    )) {
      _showSnackBar(
        formatShoppingListFailureMessage(appFailure),
        onRetry:
            appFailure is InfraFailure<ShoppingListFailure>
                ? () => unawaited(_toggleItem(item))
                : null,
      );
    }
  }

  Future<void> _deleteFreeItem(FreeShoppingItem item) async {
    if (_deletingItemIds.contains(item.id)) {
      return;
    }

    setState(() {
      _deletingItemIds.add(item.id);
    });

    final householdId = ref.read(shoppingListHouseholdIdProvider);
    final result = await ref
        .read(deleteFreeShoppingItemUseCaseProvider)
        .execute(householdId: householdId, itemId: item.id);

    if (!mounted) {
      return;
    }

    setState(() {
      _deletingItemIds.remove(item.id);
    });

    if (result case Failure<Unit, AppFailure<ShoppingListFailure>>(
      error: final appFailure,
    )) {
      _showSnackBar(
        formatShoppingListFailureMessage(appFailure),
        onRetry:
            appFailure is InfraFailure<ShoppingListFailure>
                ? () => unawaited(_deleteFreeItem(item))
                : null,
      );
    }
  }

  Future<void> _openAdjustSheet(MenuShoppingItem item) async {
    await showAdjustQuantityBottomSheet(
      context: context,
      item: item,
      onExternalFailure: _showSnackBar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final listAsync = ref.watch(shoppingListStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lista de la compra'),
        actions: widget.appBarActions,
      ),
      body: Column(
        children: [
          const SyncStatusBanner(),
          _FreeItemInputBar(
            controller: _freeItemController,
            errorText: _freeItemError,
            isSubmitting: _isAddingFreeItem,
            onChanged: (_) {
              if (_freeItemError != null) {
                setState(() {
                  _freeItemError = null;
                });
              }
            },
            onSubmit: () => unawaited(_addFreeItem()),
          ),
          const Divider(height: 1),
          Expanded(child: _buildListBody(context, listAsync)),
        ],
      ),
    );
  }

  Widget _buildListBody(
    BuildContext context,
    AsyncValue<ShoppingList> listAsync,
  ) {
    if (listAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (listAsync.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'No se pudo cargar la lista de la compra.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => ref.invalidate(shoppingListStreamProvider),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    final list = listAsync.valueOrNull;
    if (list == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (list.items.isEmpty) {
      final theme = Theme.of(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shopping_cart_outlined,
                size: 56,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(
                'Tu lista está vacía',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Genera la lista desde el menú semanal o añade un producto libre arriba.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final pending = list.pendingItems;
    final purchased = list.purchasedItems;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _SectionHeader(
          key: const ValueKey('pending_section_header'),
          label: 'Pendientes (${pending.length})',
        ),
        if (pending.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              'No quedan productos pendientes.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (var i = 0; i < pending.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 56, endIndent: 16),
            _ShoppingListItemTile(
              key: ValueKey('shopping_item_${pending[i].id.value}'),
              item: pending[i],
              isToggling: _togglingItemIds.contains(pending[i].id),
              isDeleting: _deletingItemIds.contains(pending[i].id),
              onToggle: () => unawaited(_toggleItem(pending[i])),
              onAdjust:
                  pending[i] is MenuShoppingItem &&
                          (pending[i] as MenuShoppingItem).canAdjustQuantity
                      ? () => unawaited(
                        _openAdjustSheet(pending[i] as MenuShoppingItem),
                      )
                      : null,
              onDelete:
                  pending[i] is FreeShoppingItem
                      ? () => unawaited(
                        _deleteFreeItem(pending[i] as FreeShoppingItem),
                      )
                      : null,
            ),
          ],
        if (purchased.isNotEmpty) ...[
          const Divider(height: 24),
          _SectionHeader(
            key: const ValueKey('purchased_section_header'),
            label: 'Comprados (${purchased.length})',
          ),
          for (var i = 0; i < purchased.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 56, endIndent: 16),
            _ShoppingListItemTile(
              key: ValueKey('shopping_item_${purchased[i].id.value}'),
              item: purchased[i],
              isToggling: _togglingItemIds.contains(purchased[i].id),
              isDeleting: _deletingItemIds.contains(purchased[i].id),
              onToggle: () => unawaited(_toggleItem(purchased[i])),
              onAdjust: null,
              onDelete:
                  purchased[i] is FreeShoppingItem
                      ? () => unawaited(
                        _deleteFreeItem(purchased[i] as FreeShoppingItem),
                      )
                      : null,
            ),
          ],
        ],
      ],
    );
  }
}

class _FreeItemInputBar extends StatelessWidget {
  const _FreeItemInputBar({
    required this.controller,
    required this.errorText,
    required this.isSubmitting,
    required this.onChanged,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final String? errorText;
  final bool isSubmitting;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('free_item_input'),
              controller: controller,
              enabled: !isSubmitting,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onChanged: onChanged,
              onSubmitted: (_) => onSubmit(),
              decoration: InputDecoration(
                hintText: 'Añadir básico o producto suelto...',
                errorText: errorText,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 48,
            height: 48,
            child: Tooltip(
              message: 'Añadir producto libre',
              child: FilledButton(
                key: const ValueKey('add_free_item_button'),
                style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: isSubmitting ? null : onSubmit,
                child:
                    isSubmitting
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.add),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ShoppingListItemTile extends StatelessWidget {
  const _ShoppingListItemTile({
    super.key,
    required this.item,
    required this.isToggling,
    required this.isDeleting,
    required this.onToggle,
    required this.onAdjust,
    required this.onDelete,
  });

  final ShoppingListItem item;
  final bool isToggling;
  final bool isDeleting;
  final VoidCallback onToggle;
  final VoidCallback? onAdjust;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPurchased = item.isPurchased;
    final mutedColor = theme.colorScheme.onSurfaceVariant;

    final subtitle = switch (item) {
      MenuShoppingItem menuItem => formatMenuShoppingItemQuantity(menuItem),
      FreeShoppingItem _ => 'Producto libre',
    };

    return InkWell(
      onTap: isToggling || isDeleting ? null : onToggle,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child:
                    isToggling
                        ? const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                        : Checkbox(
                          key: ValueKey('toggle_item_${item.id.value}'),
                          value: isPurchased,
                          onChanged: isDeleting ? null : (_) => onToggle(),
                        ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.displayName,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight:
                            isPurchased ? FontWeight.normal : FontWeight.w500,
                        decoration:
                            isPurchased ? TextDecoration.lineThrough : null,
                        color: isPurchased ? mutedColor : null,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            isPurchased ? FontWeight.normal : FontWeight.w500,
                        decoration:
                            isPurchased ? TextDecoration.lineThrough : null,
                        color:
                            !isPurchased && item is MenuShoppingItem
                                ? theme.colorScheme.primary
                                : mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (onAdjust != null)
                IconButton(
                  key: ValueKey('adjust_item_${item.id.value}'),
                  tooltip: 'Ajustar cantidad de ${item.displayName}',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: isToggling ? null : onAdjust,
                ),
              if (onDelete != null)
                IconButton(
                  key: ValueKey('delete_free_item_${item.id.value}'),
                  tooltip: 'Eliminar ${item.displayName}',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon:
                      isDeleting
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Icon(Icons.delete_outline),
                  onPressed: isToggling || isDeleting ? null : onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
