import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/presentation/providers.dart';

List<Override> buildProductionOverrides({
  required SyncStatusPort syncStatusPort,
  required DiagnosticLogger logger,
  required IdGeneratorPort idGenerator,
}) {
  return [
    syncStatusPortProvider.overrideWithValue(syncStatusPort),
    diagnosticLoggerProvider.overrideWithValue(logger),
    idGeneratorPortProvider.overrideWithValue(idGenerator),
  ];
}
