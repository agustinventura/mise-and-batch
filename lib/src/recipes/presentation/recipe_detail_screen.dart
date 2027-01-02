import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_failure_formatter.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_unit_formatter.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/meal_slot_formatter.dart';
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';

class RecipeDetailScreen extends ConsumerStatefulWidget {
  const RecipeDetailScreen({
    super.key,
    required this.recipeId,
    required this.onEditRecipe,
    required this.onDeleted,
  });

  final RecipeId recipeId;
  final ValueChanged<RecipeId> onEditRecipe;
  final VoidCallback onDeleted;

  @override
  ConsumerState<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends ConsumerState<RecipeDetailScreen> {
  bool _isDeleting = false;

  Future<void> _confirmAndDelete(Recipe recipe) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Eliminar receta'),
            content: Text(
              '¿Seguro que quieres eliminar «${recipe.title}» del catálogo?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    await _executeDelete(recipe);
  }

  Future<void> _executeDelete(Recipe recipe) async {
    if (_isDeleting) {
      return;
    }
    setState(() => _isDeleting = true);

    final householdId = ref.read(recipesHouseholdIdProvider);
    final result = await ref
        .read(deleteRecipeUseCaseProvider)
        .execute(householdId: householdId, recipeId: recipe.id);

    if (!mounted) {
      return;
    }

    setState(() => _isDeleting = false);

    switch (result) {
      case Success<Unit, AppFailure<RecipeFailure>>():
        widget.onDeleted();
      case Failure<Unit, AppFailure<RecipeFailure>>(error: final appFailure):
        final message = formatRecipeFailureMessage(appFailure);
        final isRetryable = appFailure is InfraFailure<RecipeFailure>;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            action:
                isRetryable
                    ? SnackBarAction(
                      label: 'Reintentar',
                      onPressed: () => unawaited(_executeDelete(recipe)),
                    )
                    : null,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipeAsync = ref.watch(recipeByIdProvider(widget.recipeId));
    final isRecipeInUseAsync = ref.watch(
      isRecipeInActiveMenuProvider(widget.recipeId),
    );
    final recipeTitle = recipeAsync.valueOrNull?.title ?? 'Detalle de receta';

    return Scaffold(
      appBar: AppBar(title: Text(recipeTitle)),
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
                            'No se pudo cargar la receta.',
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
                          RecipeNotFound(widget.recipeId),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                return _RecipeDetailContent(
                  recipe: recipe,
                  isDeleting: _isDeleting,
                  isRecipeInUse: isRecipeInUseAsync.valueOrNull ?? false,
                  onEdit: () => widget.onEditRecipe(recipe.id),
                  onDelete: () => unawaited(_confirmAndDelete(recipe)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RecipeDetailContent extends StatelessWidget {
  const _RecipeDetailContent({
    required this.recipe,
    required this.isDeleting,
    required this.isRecipeInUse,
    required this.onEdit,
    required this.onDelete,
  });

  final Recipe recipe;
  final bool isDeleting;
  final bool isRecipeInUse;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final sortedIngredients = [...recipe.ingredients]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final instructionsText =
        recipe.instructions.trim().isEmpty
            ? 'Sin instrucciones'
            : recipe.instructions.trim();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Text(recipe.title, style: textTheme.headlineSmall),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final slot in recipe.mealSlots)
              Chip(
                key: ValueKey('detail_meal_slot_${slot.dbCode}'),
                label: Text(mealSlotLabel(slot)),
              ),
          ],
        ),
        if (isRecipeInUse) ...[
          const SizedBox(height: 16),
          Container(
            key: const ValueKey('recipe_in_use_banner'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Esta receta está asignada al menú semanal activo. Retírala primero del menú para poder editarla o eliminarla.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text('Ingredientes', style: textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final ingredient in sortedIngredients)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 10),
                  child: Icon(
                    Icons.circle,
                    size: 6,
                    color: colorScheme.primary,
                  ),
                ),
                Expanded(
                  child: Text(
                    formatRecipeIngredient(ingredient),
                    style: textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        Text('Instrucciones', style: textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          instructionsText,
          style: textTheme.bodyLarge?.copyWith(
            height: 1.45,
            color:
                recipe.instructions.trim().isEmpty
                    ? colorScheme.onSurfaceVariant
                    : colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 32),
        SafeArea(
          top: false,
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: (isDeleting || isRecipeInUse) ? null : onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorScheme.error,
                  ),
                  onPressed: (isDeleting || isRecipeInUse) ? null : onDelete,
                  icon:
                      isDeleting
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Icon(Icons.delete_outline),
                  label: const Text('Eliminar'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
