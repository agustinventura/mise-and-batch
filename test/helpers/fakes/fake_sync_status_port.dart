import 'dart:async';

import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';

final class FakeSyncStatusPort implements SyncStatusPort {
  FakeSyncStatusPort({
    SyncConnectionState initialState = SyncConnectionState.connected,
  }) : _currentState = initialState;

  final StreamController<SyncConnectionState> _controller =
      StreamController<SyncConnectionState>.broadcast();
  SyncConnectionState _currentState;

  @override
  SyncConnectionState get currentState => _currentState;

  @override
  Stream<SyncConnectionState> watchConnectionState() async* {
    yield _currentState;
    yield* _controller.stream;
  }

  void emit(SyncConnectionState state) {
    _currentState = state;
    if (!_controller.isClosed) {
      _controller.add(state);
    }
  }

  Future<void> dispose() => _controller.close();
}
