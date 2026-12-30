import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';

final syncStatusPortProvider = Provider<SyncStatusPort>(
  (ref) => throw UnimplementedError('Override syncStatusPortProvider in root'),
);

final syncConnectionStateProvider = StreamProvider<SyncConnectionState>((ref) {
  final port = ref.watch(syncStatusPortProvider);
  return port.watchConnectionState();
});

final diagnosticLoggerProvider = Provider<DiagnosticLogger>(
  (ref) =>
      throw UnimplementedError('Override diagnosticLoggerProvider in root'),
);

final idGeneratorPortProvider = Provider<IdGeneratorPort>(
  (ref) => throw UnimplementedError('Override idGeneratorPortProvider in root'),
);
