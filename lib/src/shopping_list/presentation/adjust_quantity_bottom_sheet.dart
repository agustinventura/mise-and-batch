import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_failure.dart';
import 'package:mise_and_batch/src/shopping_list/domain/shopping_list_item.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/providers.dart';
import 'package:mise_and_batch/src/shopping_list/presentation/shopping_list_formatters.dart';

Future<void> showAdjustQuantityBottomSheet({
  required BuildContext context,
  required MenuShoppingItem item,
  required void Function(String message) onExternalFailure,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder:
        (sheetContext) => AdjustQuantityBottomSheet(
          item: item,
          onExternalFailure: onExternalFailure,
        ),
  );
}

class AdjustQuantityBottomSheet extends ConsumerStatefulWidget {
  const AdjustQuantityBottomSheet({
    super.key,
    required this.item,
    required this.onExternalFailure,
  });

  final MenuShoppingItem item;
  final void Function(String message) onExternalFailure;

  @override
  ConsumerState<AdjustQuantityBottomSheet> createState() =>
      _AdjustQuantityBottomSheetState();
}

class _AdjustQuantityBottomSheetState
    extends ConsumerState<AdjustQuantityBottomSheet> {
  late final TextEditingController _controller;
  late CanonicalUnit _selectedUnit;
  String? _inlineError;
  String? _infraError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.item.quantity?.formatClean() ?? '',
    );
    _selectedUnit = widget.item.unit;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) {
      return;
    }

    setState(() {
      _isSaving = true;
      _inlineError = null;
      _infraError = null;
    });

    final householdId = ref.read(shoppingListHouseholdIdProvider);
    final result = await ref
        .read(adjustPendingMenuItemQuantityUseCaseProvider)
        .execute(
          householdId: householdId,
          itemId: widget.item.id,
          rawQuantity: _controller.text,
          requestedUnit: _selectedUnit,
        );

    if (!mounted) {
      return;
    }

    switch (result) {
      case Success<MenuShoppingItem, AppFailure<ShoppingListFailure>>():
        Navigator.of(context).pop();
      case Failure<MenuShoppingItem, AppFailure<ShoppingListFailure>>(
        error: final appFailure,
      ):
        switch (appFailure) {
          case BusinessFailure<ShoppingListFailure>(
            failure: final domainFailure,
          ):
            if (domainFailure is CannotAdjustPurchasedItem ||
                domainFailure is ShoppingItemNotFound) {
              Navigator.of(context).pop();
              widget.onExternalFailure(
                formatShoppingListDomainFailureMessage(domainFailure),
              );
              return;
            }
            setState(() {
              _isSaving = false;
              _inlineError = formatShoppingListDomainFailureMessage(
                domainFailure,
              );
            });
          case InfraFailure<ShoppingListFailure>():
            setState(() {
              _isSaving = false;
              _infraError = formatShoppingListFailureMessage(appFailure);
            });
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final compatibleUnits = widget.item.unit.compatibleUnits;
    final hasUnitChoice = compatibleUnits.length > 1;
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Ajustar cantidad', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              widget.item.displayName,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('adjust_quantity_field'),
              controller: _controller,
              enabled: !_isSaving,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => unawaited(_submit()),
              decoration: InputDecoration(
                labelText: 'Cantidad necesaria',
                errorText: _inlineError,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            if (hasUnitChoice)
              SegmentedButton<CanonicalUnit>(
                key: const ValueKey('adjust_unit_selector'),
                segments: [
                  for (final unit in compatibleUnits)
                    ButtonSegment<CanonicalUnit>(
                      value: unit,
                      label: Text(shoppingUnitShortLabel(unit)),
                    ),
                ],
                selected: {_selectedUnit},
                onSelectionChanged:
                    _isSaving
                        ? null
                        : (selection) {
                          setState(() {
                            _selectedUnit = selection.first;
                          });
                        },
              )
            else
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Unidad',
                  border: OutlineInputBorder(),
                ),
                child: Text(
                  shoppingUnitLongLabel(
                    widget.item.unit,
                    quantity: widget.item.quantity,
                  ),
                ),
              ),
            if (_infraError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _infraError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _isSaving ? null : () => unawaited(_submit()),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('save_quantity_adjustment_button'),
              onPressed: _isSaving ? null : () => unawaited(_submit()),
              child:
                  _isSaving
                      ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
