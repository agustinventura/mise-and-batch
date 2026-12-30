import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';

GoRouter buildAppRouter() {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const ScaffoldingHomeScreen(),
      ),
    ],
  );
}

class ScaffoldingHomeScreen extends ConsumerWidget {
  const ScaffoldingHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final port = ref.watch(syncStatusPortProvider);
    final syncState =
        ref.watch(syncConnectionStateProvider).valueOrNull ?? port.currentState;
    final stateLabel = switch (syncState) {
      SyncConnectionState.connected => 'Conectado',
      SyncConnectionState.reconnecting => 'Reconectando',
      SyncConnectionState.offline => 'Sin conexión',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Mise and Batch')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.restaurant_menu,
                      size: 56,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Mise and Batch — Slice 0 listo',
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Estado de sincronización: $stateLabel',
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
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
