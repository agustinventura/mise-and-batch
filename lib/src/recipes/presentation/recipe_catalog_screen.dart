import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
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

                final sortedRecipes = _sortAlphabetically(recipes);
                return ListView.separated(
                  itemCount: sortedRecipes.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final recipe = sortedRecipes[index];
                    final count = recipe.ingredients.length;
                    final countLabel =
                        count == 1 ? '1 ingrediente' : '$count ingredientes';
                    return ListTile(
                      key: ValueKey(recipe.id.value),
                      title: Text(recipe.title),
                      subtitle: Text(countLabel),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => onOpenRecipe(recipe.id),
                    );
                  },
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
