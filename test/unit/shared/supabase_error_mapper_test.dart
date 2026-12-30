import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class _RecordingLogger implements DiagnosticLogger {
  final List<DiagnosticLevel> levels = [];
  final List<String> codes = [];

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
    levels.add(level);
    codes.add(code);
  }
}

void main() {
  group('mapSupabaseError', () {
    test('traduce SocketException a NetworkUnavailable y registra warning', () {
      final logger = _RecordingLogger();
      final failure = mapSupabaseError(
        const SocketException('No route to host'),
        StackTrace.current,
        logger: logger,
        module: 'recipes',
        operation: 'getRecipes',
      );

      expect(failure, isA<NetworkUnavailable>());
      expect(logger.levels, [DiagnosticLevel.warning]);
    });

    test('traduce TimeoutException a OperationTimedOut', () {
      final logger = _RecordingLogger();
      final failure = mapSupabaseError(
        TimeoutException('timeout'),
        StackTrace.current,
        logger: logger,
        module: 'shopping_list',
        operation: 'setItemPurchased',
      );

      expect(failure, isA<OperationTimedOut>());
      expect(logger.levels, [DiagnosticLevel.warning]);
    });

    test('traduce PostgrestException a SyncOperationFailed con código', () {
      final logger = _RecordingLogger();
      final failure = mapSupabaseError(
        const PostgrestException(message: 'boom', code: '42501'),
        StackTrace.current,
        logger: logger,
        module: 'weekly_menu',
        operation: 'addDishAssignment',
      );

      expect(failure, isA<SyncOperationFailed>());
      expect((failure as SyncOperationFailed).code, '42501');
      expect(logger.levels, [DiagnosticLevel.warning]);
    });

    test('traduce AuthException sin statusCode a NetworkUnavailable', () {
      final logger = _RecordingLogger();
      final failure = mapSupabaseError(
        const AuthException('offline'),
        StackTrace.current,
        logger: logger,
        module: 'app',
        operation: 'ensureAuthenticatedSession',
      );

      expect(failure, isA<NetworkUnavailable>());
      expect(logger.levels, [DiagnosticLevel.warning]);
    });

    test('traduce AuthException con statusCode a SyncOperationFailed', () {
      final logger = _RecordingLogger();
      final failure = mapSupabaseError(
        const AuthException('invalid credentials', statusCode: '400'),
        StackTrace.current,
        logger: logger,
        module: 'app',
        operation: 'ensureAuthenticatedSession',
      );

      expect(failure, isA<SyncOperationFailed>());
      expect((failure as SyncOperationFailed).code, '400');
      expect(logger.levels, [DiagnosticLevel.warning]);
    });
  });
}
