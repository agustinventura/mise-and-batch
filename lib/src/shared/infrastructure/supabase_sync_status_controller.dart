import 'dart:async';

import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseSyncStatusController implements SyncStatusPort {
  SupabaseSyncStatusController({
    SyncConnectionState initialState = SyncConnectionState.connected,
  }) : _currentState = initialState;

  final StreamController<SyncConnectionState> _controller =
      StreamController<SyncConnectionState>.broadcast();

  SyncConnectionState _currentState;

  @override
  SyncConnectionState get currentState => _currentState;

  @override
  Stream<SyncConnectionState> watchConnectionState() => _controller.stream;

  void updateFromRealtimeStatus(RealtimeSubscribeStatus status) {
    final nextState = switch (status) {
      RealtimeSubscribeStatus.subscribed => SyncConnectionState.connected,
      RealtimeSubscribeStatus.timedOut => SyncConnectionState.reconnecting,
      RealtimeSubscribeStatus.channelError => SyncConnectionState.reconnecting,
      RealtimeSubscribeStatus.closed => SyncConnectionState.offline,
    };
    setState(nextState);
  }

  void setState(SyncConnectionState nextState) {
    if (_currentState == nextState || _controller.isClosed) {
      return;
    }
    _currentState = nextState;
    _controller.add(nextState);
  }

  void markOffline() => setState(SyncConnectionState.offline);

  Future<void> dispose() async {
    await _controller.close();
  }
}
