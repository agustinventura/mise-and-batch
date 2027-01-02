import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/presentation/meal_slot_formatter.dart';
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';

class RecipeCatalogScreen extends ConsumerWidget {
  const RecipeCatalogScreen({
    super.key,
    required this.onCreateRecipe,
    required this.onOpenRecipe,
    this.appBarActions,
  });

  final VoidCallback onCreateRecipe;
  final ValueChanged<RecipeId> onOpenRecipe;
  final List<Widget>? appBarActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recipesAsync = ref.watch(recipesStreamProvider);
    final selectedFilter = ref.watch(selectedRecipeMealSlotFilterProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Recetas'), actions: appBarActions),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: recipesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error:
                  (error, stackTrace) => _CatalogErrorView(
                    onRetry: () => ref.invalidate(recipesStreamProvider),
                  ),
              data: (recipes) {
                if (recipes.isEmpty) {
                  return const _CatalogEmptyView();
                }

                final countsBySlot = <MealSlotType, int>{
                  for (final slot in MealSlotType.values)
                    slot:
                        recipes
                            .where((recipe) => recipe.mealSlots.contains(slot))
                            .length,
                };
                final filteredRecipes = _sortAlphabetically(
                  selectedFilter == null
                      ? recipes
                      : recipes
                          .where(
                            (recipe) =>
                                recipe.mealSlots.contains(selectedFilter),
                          )
                          .toList(),
                );

                return Column(
                  children: [
                    _MealSlotFilterBar(
                      totalCount: recipes.length,
                      countsBySlot: countsBySlot,
                      selectedFilter: selectedFilter,
                      onFilterSelected: (slot) {
                        ref
                            .read(selectedRecipeMealSlotFilterProvider.notifier)
                            .state = slot;
                      },
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child:
                          filteredRecipes.isEmpty
                              ? _FilteredEmptyView(
                                slot: selectedFilter!,
                                onShowAll: () {
                                  ref
                                      .read(
                                        selectedRecipeMealSlotFilterProvider
                                            .notifier,
                                      )
                                      .state = null;
                                },
                              )
                              : ListView.separated(
                                padding: const EdgeInsets.only(bottom: 88),
                                itemCount: filteredRecipes.length,
                                separatorBuilder:
                                    (_, _) => const Divider(height: 1),
                                itemBuilder: (context, index) {
                                  final recipe = filteredRecipes[index];
                                  final count = recipe.ingredients.length;
                                  final countLabel =
                                      count == 1
                                          ? '1 ingrediente'
                                          : '$count ingredientes';
                                  final mealSlotsLabel = formatMealSlotsSummary(
                                    recipe.mealSlots,
                                  );
                                  return ListTile(
                                    key: ValueKey(recipe.id.value),
                                    minTileHeight: 60,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 4,
                                    ),
                                    title: Text(
                                      recipe.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '$mealSlotsLabel · $countLabel',
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => onOpenRecipe(recipe.id),
                                  );
                                },
                              ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: onCreateRecipe,
        icon: const Icon(Icons.add),
        label: const Text('Nueva receta'),
      ),
    );
  }

  List<Recipe> _sortAlphabetically(List<Recipe> recipes) {
    return [...recipes]..sort((a, b) {
      final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      if (byTitle != 0) return byTitle;
      return a.id.value.compareTo(b.id.value);
    });
  }
}

class _MealSlotFilterBar extends StatelessWidget {
  const _MealSlotFilterBar({
    required this.totalCount,
    required this.countsBySlot,
    required this.selectedFilter,
    required this.onFilterSelected,
  });

  final int totalCount;
  final Map<MealSlotType, int> countsBySlot;
  final MealSlotType? selectedFilter;
  final ValueChanged<MealSlotType?> onFilterSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ChoiceChip(
            key: const ValueKey('recipe_filter_all'),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            label: Text('Todas ($totalCount)'),
            selected: selectedFilter == null,
            onSelected: (_) => onFilterSelected(null),
          ),
          for (final slot in MealSlotType.values) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              key: ValueKey('recipe_filter_${slot.dbCode}'),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              label: Text(
                '${mealSlotLabel(slot)} (${countsBySlot[slot] ?? 0})',
              ),
              selected: selectedFilter == slot,
              onSelected: (_) => onFilterSelected(slot),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilteredEmptyView extends StatelessWidget {
  const _FilteredEmptyView({required this.slot, required this.onShowAll});

  final MealSlotType slot;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.filter_list_off,
              size: 48,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'No hay recetas para ${mealSlotLabel(slot)}',
              style: textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onShowAll,
              child: const Text('Ver todas'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogEmptyView extends StatelessWidget {
  const _CatalogEmptyView();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 56,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Aún no hay recetas',
              style: textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Pulsa «Nueva receta» para añadir tu primera receta al catálogo.',
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogErrorView extends StatelessWidget {
  const _CatalogErrorView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No se pudo cargar el catálogo de recetas.',
              style: textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
