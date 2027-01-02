import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_failure_formatter.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_form_notifier.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_unit_formatter.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/meal_slot_formatter.dart';
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';

class RecipeFormScreen extends ConsumerStatefulWidget {
  const RecipeFormScreen({super.key, this.recipeId, required this.onSaved});

  final RecipeId? recipeId;
  final ValueChanged<Recipe> onSaved;

  @override
  ConsumerState<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

class _RecipeFormScreenState extends ConsumerState<RecipeFormScreen> {
  Recipe? _frozenInitialRecipe;

  @override
  void didUpdateWidget(covariant RecipeFormScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recipeId != widget.recipeId) {
      _frozenInitialRecipe = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipeId = widget.recipeId;
    if (recipeId == null) {
      return _RecipeFormBody(initialRecipe: null, onSaved: widget.onSaved);
    }

    final frozen = _frozenInitialRecipe;
    if (frozen != null) {
      return _RecipeFormBody(initialRecipe: frozen, onSaved: widget.onSaved);
    }

    final recipeAsync = ref.watch(recipeByIdProvider(recipeId));
    return Scaffold(
      appBar: AppBar(title: const Text('Editar receta')),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: recipeAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error:
                  (error, stackTrace) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'No se pudo cargar la receta para editar.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed:
                                () => ref.invalidate(recipesStreamProvider),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  ),
              data: (recipe) {
                if (recipe == null) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        formatRecipeDomainFailureMessage(
                          RecipeNotFound(recipeId),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                _frozenInitialRecipe = recipe;
                return _RecipeFormContent(
                  initialRecipe: recipe,
                  onSaved: widget.onSaved,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RecipeFormBody extends StatelessWidget {
  const _RecipeFormBody({required this.initialRecipe, required this.onSaved});

  final Recipe? initialRecipe;
  final ValueChanged<Recipe> onSaved;

  @override
  Widget build(BuildContext context) {
    final isEditing = initialRecipe != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEditing ? 'Editar receta' : 'Nueva receta')),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: _RecipeFormContent(
              initialRecipe: initialRecipe,
              onSaved: onSaved,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecipeFormContent extends ConsumerStatefulWidget {
  const _RecipeFormContent({
    required this.initialRecipe,
    required this.onSaved,
  });

  final Recipe? initialRecipe;
  final ValueChanged<Recipe> onSaved;

  @override
  ConsumerState<_RecipeFormContent> createState() => _RecipeFormContentState();
}

class _RecipeFormContentState extends ConsumerState<_RecipeFormContent> {
  late final TextEditingController _titleController;
  late final TextEditingController _instructionsController;
  final Map<String, TextEditingController> _nameControllers = {};
  final Map<String, TextEditingController> _quantityControllers = {};

  @override
  void initState() {
    super.initState();
    final initialDraft = ref.read(
      recipeFormNotifierProvider(widget.initialRecipe),
    );
    _titleController = TextEditingController(text: initialDraft.title);
    _instructionsController = TextEditingController(
      text: initialDraft.instructions,
    );
    _syncRowControllers(initialDraft.rows);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _instructionsController.dispose();
    for (final controller in _nameControllers.values) {
      controller.dispose();
    }
    for (final controller in _quantityControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncRowControllers(List<IngredientRowDraft> rows) {
    final activeIds = rows.map((row) => row.localRowId).toSet();

    final removedNameIds =
        _nameControllers.keys.where((id) => !activeIds.contains(id)).toList();
    for (final id in removedNameIds) {
      _nameControllers.remove(id)?.dispose();
    }

    final removedQtyIds =
        _quantityControllers.keys
            .where((id) => !activeIds.contains(id))
            .toList();
    for (final id in removedQtyIds) {
      _quantityControllers.remove(id)?.dispose();
    }

    for (final row in rows) {
      final nameController = _nameControllers.putIfAbsent(
        row.localRowId,
        () => TextEditingController(text: row.name),
      );
      if (nameController.text != row.name) {
        nameController.value = TextEditingValue(
          text: row.name,
          selection: TextSelection.collapsed(offset: row.name.length),
        );
      }

      final quantityController = _quantityControllers.putIfAbsent(
        row.localRowId,
        () => TextEditingController(text: row.quantityText),
      );
      if (quantityController.text != row.quantityText) {
        quantityController.value = TextEditingValue(
          text: row.quantityText,
          selection: TextSelection.collapsed(offset: row.quantityText.length),
        );
      }
    }
  }

  Future<void> _handleSubmit() async {
    final notifier = ref.read(
      recipeFormNotifierProvider(widget.initialRecipe).notifier,
    );
    final result = await notifier.submit();
    if (!mounted) {
      return;
    }
    if (result case Success<Recipe, AppFailure<RecipeFailure>>(
      value: final recipe,
    )) {
      widget.onSaved(recipe);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = recipeFormNotifierProvider(widget.initialRecipe);
    final draft = ref.watch(provider);
    final notifier = ref.read(provider.notifier);

    if (_titleController.text != draft.title) {
      _titleController.value = TextEditingValue(
        text: draft.title,
        selection: TextSelection.collapsed(offset: draft.title.length),
      );
    }
    if (_instructionsController.text != draft.instructions) {
      _instructionsController.value = TextEditingValue(
        text: draft.instructions,
        selection: TextSelection.collapsed(offset: draft.instructions.length),
      );
    }
    _syncRowControllers(draft.rows);

    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        TextField(
          key: const ValueKey('recipe_title_field'),
          controller: _titleController,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Título de la receta',
            errorText: draft.titleError,
            border: const OutlineInputBorder(),
          ),
          onChanged: notifier.updateTitle,
        ),
        const SizedBox(height: 20),
        Text('Franjas de comida', style: textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final slot in MealSlotType.values)
              FilterChip(
                key: ValueKey('recipe_meal_slot_${slot.dbCode}'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: Text(mealSlotLabel(slot)),
                selected: draft.mealSlots.contains(slot),
                onSelected:
                    draft.isSubmitting
                        ? null
                        : (_) => notifier.toggleMealSlot(slot),
              ),
          ],
        ),
        if (draft.mealSlotsError != null) ...[
          const SizedBox(height: 8),
          Text(
            draft.mealSlotsError!,
            style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
          ),
        ],
        const SizedBox(height: 24),
        Text('Ingredientes', style: textTheme.titleMedium),
        if (draft.ingredientsListError != null) ...[
          const SizedBox(height: 8),
          Text(
            draft.ingredientsListError!,
            style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        for (var i = 0; i < draft.rows.length; i++)
          _IngredientRowCard(
            key: ValueKey(draft.rows[i].localRowId),
            row: draft.rows[i],
            nameController: _nameControllers[draft.rows[i].localRowId]!,
            quantityController: _quantityControllers[draft.rows[i].localRowId]!,
            onNameChanged:
                (value) => notifier.updateIngredientName(
                  draft.rows[i].localRowId,
                  value,
                ),
            onUnitChanged: (unit) {
              if (unit != null) {
                notifier.updateIngredientUnit(draft.rows[i].localRowId, unit);
              }
            },
            onQuantityChanged:
                (value) => notifier.updateIngredientQuantity(
                  draft.rows[i].localRowId,
                  value,
                ),
            onRemove:
                () => notifier.removeIngredientRow(draft.rows[i].localRowId),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed:
                draft.isSubmitting ? null : () => notifier.addIngredientRow(),
            icon: const Icon(Icons.add),
            label: const Text('+ Añadir ingrediente'),
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          key: const ValueKey('recipe_instructions_field'),
          controller: _instructionsController,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Instrucciones (opcional)',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
          onChanged: notifier.updateInstructions,
        ),
        if (draft.submitError != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  draft.submitError!,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onErrorContainer,
                  ),
                ),
                if (draft.isRetryableError) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed:
                          draft.isSubmitting
                              ? null
                              : () => unawaited(_handleSubmit()),
                      child: const Text('Reintentar'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed:
              draft.isSubmitting ? null : () => unawaited(_handleSubmit()),
          child:
              draft.isSubmitting
                  ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Text('Guardar receta'),
        ),
      ],
    );
  }
}

class _IngredientRowCard extends StatelessWidget {
  const _IngredientRowCard({
    super.key,
    required this.row,
    required this.nameController,
    required this.quantityController,
    required this.onNameChanged,
    required this.onUnitChanged,
    required this.onQuantityChanged,
    required this.onRemove,
  });

  final IngredientRowDraft row;
  final TextEditingController nameController;
  final TextEditingController quantityController;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<CanonicalUnit?> onUnitChanged;
  final ValueChanged<String> onQuantityChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isToTaste = row.unit == CanonicalUnit.toTaste;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: ValueKey('${row.localRowId}_name'),
                    controller: nameController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Ingrediente',
                      errorText: row.nameError,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: onNameChanged,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: ValueKey('${row.localRowId}_remove'),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  tooltip: 'Eliminar ingrediente',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onRemove,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child:
                      isToTaste
                          ? Container(
                            key: ValueKey('${row.localRowId}_no_quantity'),
                            constraints: const BoxConstraints(minHeight: 56),
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Sin cantidad',
                              style: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                          : TextField(
                            key: ValueKey('${row.localRowId}_quantity'),
                            controller: quantityController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Cantidad',
                              errorText: row.quantityError,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: onQuantityChanged,
                          ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<CanonicalUnit>(
                    key: ValueKey('${row.localRowId}_unit_${row.unit.name}'),
                    initialValue: row.unit,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Unidad',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final unit in CanonicalUnit.values)
                        DropdownMenuItem<CanonicalUnit>(
                          value: unit,
                          child: Text(
                            unitDisplayLabel(unit),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: onUnitChanged,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
