import 'dart:async';
import 'dart:io';

import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

InfrastructureFailure mapSupabaseError(
  Object error,
  StackTrace stackTrace, {
  required DiagnosticLogger logger,
  required String module,
  required String operation,
}) {
  final failure = switch (error) {
    SocketException _ => const NetworkUnavailable(),
    TimeoutException _ => const OperationTimedOut(),
    PostgrestException(:final code) => SyncOperationFailed(code: code),
    AuthException(:final statusCode) =>
      statusCode == null
          ? const NetworkUnavailable()
          : SyncOperationFailed(code: statusCode),
    _ when _isClientConnectionException(error) => const NetworkUnavailable(),
    _ => const SyncOperationFailed(),
  };

  logger.log(
    level: DiagnosticLevel.warning,
    module: module,
    operation: operation,
    code: failure.runtimeType.toString(),
    message: error.toString(),
    error: error,
    stackTrace: stackTrace,
  );

  return failure;
}

bool _isClientConnectionException(Object error) {
  final typeName = error.runtimeType.toString();
  return typeName == 'ClientException' || typeName == 'HandshakeException';
}
