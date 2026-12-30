import 'dart:ui';

import 'package:material_ui/material_ui.dart' hide DiagnosticLevel;
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';

void installGlobalErrorBoundary(
  DiagnosticLogger logger, {
  VoidCallback? onRecover,
}) {
  FlutterError.onError = (FlutterErrorDetails details) {
    logger.log(
      level: DiagnosticLevel.error,
      module: 'app',
      operation: 'flutterError',
      code: details.exception.runtimeType.toString(),
      message: details.exceptionAsString(),
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stackTrace) {
    logger.log(
      level: DiagnosticLevel.fatal,
      module: 'app',
      operation: 'platformError',
      code: error.runtimeType.toString(),
      message: error.toString(),
      error: error,
      stackTrace: stackTrace,
    );
    return true;
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'Ha ocurrido un problema inesperado al mostrar esta pantalla.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(160, 48),
                  ),
                  onPressed: onRecover,
                  child: const Text('Volver al inicio'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };
}
