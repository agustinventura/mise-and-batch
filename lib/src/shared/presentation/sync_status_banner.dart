import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';

class SyncStatusBanner extends ConsumerWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final port = ref.watch(syncStatusPortProvider);
    final asyncState = ref.watch(syncConnectionStateProvider);
    final state = asyncState.valueOrNull ?? port.currentState;

    if (state == SyncConnectionState.connected) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    final isReconnecting = state == SyncConnectionState.reconnecting;
    final backgroundColor =
        isReconnecting
            ? colorScheme.secondaryContainer
            : colorScheme.errorContainer;
    final foregroundColor =
        isReconnecting
            ? colorScheme.onSecondaryContainer
            : colorScheme.onErrorContainer;
    final icon = isReconnecting ? Icons.sync : Icons.wifi_off;
    final text =
        isReconnecting
            ? 'Reconectando con el hogar...'
            : 'Sin conexión — puedes consultar los datos, pero los cambios requieren señal';

    return Material(
      color: backgroundColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isReconnecting) const LinearProgressIndicator(minHeight: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: foregroundColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: foregroundColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
