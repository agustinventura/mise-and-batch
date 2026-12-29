enum DiagnosticLevel { info, warning, error, fatal }

abstract interface class DiagnosticLogger {
  void log({
    required DiagnosticLevel level,
    required String module,
    required String operation,
    required String code,
    required String message,
    Object? error,
    StackTrace? stackTrace,
  });
}
