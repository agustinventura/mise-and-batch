import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';

final class RecordedDiagnosticLog {
  const RecordedDiagnosticLog({
    required this.level,
    required this.module,
    required this.operation,
    required this.code,
    required this.message,
    this.error,
    this.stackTrace,
  });

  final DiagnosticLevel level;
  final String module;
  final String operation;
  final String code;
  final String message;
  final Object? error;
  final StackTrace? stackTrace;
}

final class FakeDiagnosticLogger implements DiagnosticLogger {
  final List<RecordedDiagnosticLog> entries = [];

  @override
  void log({
    required DiagnosticLevel level,
    required String module,
    required String operation,
    required String code,
    required String message,
    Object? error,
    StackTrace? stackTrace,
  }) {
    entries.add(
      RecordedDiagnosticLog(
        level: level,
        module: module,
        operation: operation,
        code: code,
        message: message,
        error: error,
        stackTrace: stackTrace,
      ),
    );
  }
}
