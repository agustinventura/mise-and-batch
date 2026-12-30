import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/household/presentation/profile_select_screen.dart';
import 'package:mise_and_batch/src/household/presentation/providers.dart';
import 'package:mise_and_batch/src/household/presentation/switch_profile_bottom_sheet.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_catalog_screen.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_detail_screen.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_form_screen.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';

const String kHomeRoute = '/recipes';

final class _RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final refreshNotifier = _RouterRefreshNotifier();

  ref.listen<AsyncValue<Member?>>(
    activeProfileProvider,
    (_, _) => refreshNotifier.notify(),
  );

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final profileAsync = ref.read(activeProfileProvider);
      final location = state.matchedLocation;

      if (profileAsync.isLoading || profileAsync.hasError) {
        return location == '/loading' ? null : '/loading';
      }

      final activeProfile = profileAsync.valueOrNull;
      if (activeProfile == null) {
        return location == '/profile-select' ? null : '/profile-select';
      }

      if (location == '/' ||
          location == '/loading' ||
          location == '/profile-select') {
        return kHomeRoute;
      }

      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => kHomeRoute),
      GoRoute(
        path: '/loading',
        builder: (context, state) => const _ProfileBootstrapGateScreen(),
      ),
      GoRoute(
        path: '/profile-select',
        builder:
            (context, state) => ProfileSelectScreen(
              onProfileSelected: () => context.go(kHomeRoute),
            ),
      ),
      StatefulShellRoute.indexedStack(
        builder:
            (context, state, navigationShell) =>
                _MainAppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/menu',
                builder:
                    (context, state) => _MilestonePlaceholderScreen(
                      title: 'Menú semanal',
                      icon: Icons.calendar_view_week_outlined,
                      heading: 'Tablero semanal (Hito 0.2)',
                      description:
                          'La planificación semanal 7×4 estará disponible en el siguiente hito.',
                      onGoToRecipes: () => context.go('/recipes'),
                    ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/shopping-list',
                builder:
                    (context, state) => _MilestonePlaceholderScreen(
                      title: 'Lista de la compra',
                      icon: Icons.shopping_cart_outlined,
                      heading: 'Lista única (Hito 0.3)',
                      description:
                          'La consolidación y lista compartida llegarán en el Hito 0.3.',
                      onGoToRecipes: () => context.go('/recipes'),
                    ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recipes',
                builder:
                    (context, state) => RecipeCatalogScreen(
                      appBarActions: const [ActiveProfileChip()],
                      onCreateRecipe:
                          () => unawaited(context.push('/recipes/new')),
                      onOpenRecipe:
                          (id) =>
                              unawaited(context.push('/recipes/${id.value}')),
                    ),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: rootNavigatorKey,
                    builder:
                        (context, state) => RecipeFormScreen(
                          onSaved: (_) {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/recipes');
                            }
                          },
                        ),
                  ),
                  GoRoute(
                    path: ':recipeId',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) {
                      final id = RecipeId(state.pathParameters['recipeId']!);
                      return RecipeDetailScreen(
                        recipeId: id,
                        onEditRecipe:
                            (recipeId) => unawaited(
                              context.push('/recipes/${recipeId.value}/edit'),
                            ),
                        onDeleted: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/recipes');
                          }
                        },
                      );
                    },
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: rootNavigatorKey,
                        builder: (context, state) {
                          final id = RecipeId(
                            state.pathParameters['recipeId']!,
                          );
                          return RecipeFormScreen(
                            recipeId: id,
                            onSaved: (_) {
                              if (context.canPop()) {
                                context.pop();
                              } else {
                                context.go('/recipes/${id.value}');
                              }
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
});

class _ProfileBootstrapGateScreen extends ConsumerWidget {
  const _ProfileBootstrapGateScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(activeProfileProvider);
    final theme = Theme.of(context);

    if (profileAsync.hasError) {
      final error = profileAsync.error;
      final message =
          error is InfrastructureFailure
              ? formatInfrastructureFailureMessage(error)
              : 'No se pudo cargar el perfil del hogar.';
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 48,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => ref.invalidate(activeProfileProvider),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class _MainAppShell extends StatelessWidget {
  const _MainAppShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_view_week_outlined),
            selectedIcon: Icon(Icons.calendar_view_week),
            label: 'Menú',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_cart_outlined),
            selectedIcon: Icon(Icons.shopping_cart),
            label: 'Lista',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Recetas',
          ),
        ],
      ),
    );
  }
}

class _MilestonePlaceholderScreen extends StatelessWidget {
  const _MilestonePlaceholderScreen({
    required this.title,
    required this.icon,
    required this.heading,
    required this.description,
    required this.onGoToRecipes,
  });

  final String title;
  final IconData icon;
  final String heading;
  final String description;
  final VoidCallback onGoToRecipes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: const [ActiveProfileChip()]),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 56, color: theme.colorScheme.primary),
                    const SizedBox(height: 16),
                    Text(
                      heading,
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      onPressed: onGoToRecipes,
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('Ir a Recetas'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
