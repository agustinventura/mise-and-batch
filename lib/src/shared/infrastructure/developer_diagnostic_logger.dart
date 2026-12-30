import 'dart:developer' as developer;

import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';

final RegExp _jwtPattern = RegExp(
  r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
);
final RegExp _bearerPattern = RegExp(
  r'Bearer\s+[A-Za-z0-9._-]+',
  caseSensitive: false,
);
final RegExp _apiKeyPattern = RegExp(
  r'(apikey|api_key|service_role_key|password|secret)\s*[:=]\s*[^\s,&"]+',
  caseSensitive: false,
);
final RegExp _urlPattern = RegExp(r'https?://[^\s"]+', caseSensitive: false);

String redactSensitiveText(String input) {
  return input
      .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
      .replaceAll(_jwtPattern, '[REDACTED_JWT]')
      .replaceAllMapped(
        _apiKeyPattern,
        (match) => '${match.group(1)}=[REDACTED]',
      )
      .replaceAll(_urlPattern, '[REDACTED_URL]');
}

String formatDiagnosticEntry({
  required DiagnosticLevel level,
  required String module,
  required String operation,
  required String code,
  required String message,
}) {
  final safeMessage = redactSensitiveText(message);
  return '[MiseBatch][${level.name}][$module][$operation] '
      'code=$code msg=$safeMessage';
}

final class DeveloperDiagnosticLogger implements DiagnosticLogger {
  const DeveloperDiagnosticLogger();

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
    final entry = formatDiagnosticEntry(
      level: level,
      module: module,
      operation: operation,
      code: code,
      message: message,
    );
    final safeError =
        error == null ? null : redactSensitiveText(error.toString());
    developer.log(
      entry,
      name: 'MiseBatch',
      level: _toDeveloperLevel(level),
      error: safeError,
      stackTrace: stackTrace,
    );
  }

  int _toDeveloperLevel(DiagnosticLevel level) => switch (level) {
    DiagnosticLevel.info => 800,
    DiagnosticLevel.warning => 900,
    DiagnosticLevel.error => 1000,
    DiagnosticLevel.fatal => 1200,
  };
}
