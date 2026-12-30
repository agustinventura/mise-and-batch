enum SyncConnectionState { connected, reconnecting, offline }

abstract interface class SyncStatusPort {
  Stream<SyncConnectionState> watchConnectionState();
  SyncConnectionState get currentState;
}
