import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide DiagnosticLevel;
import 'package:mise_and_batch/app/app.dart';
import 'package:mise_and_batch/app/bootstrap.dart';
import 'package:mise_and_batch/app/di_overrides.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';

final class _FakeSyncStatusPort implements SyncStatusPort {
  _FakeSyncStatusPort(this._state);

  final StreamController<SyncConnectionState> _controller =
      StreamController<SyncConnectionState>.broadcast();
  SyncConnectionState _state;

  @override
  SyncConnectionState get currentState => _state;

  @override
  Stream<SyncConnectionState> watchConnectionState() => _controller.stream;

  void emit(SyncConnectionState next) {
    _state = next;
    _controller.add(next);
  }

  Future<void> dispose() => _controller.close();
}

final class _NoopLogger implements DiagnosticLogger {
  const _NoopLogger();

  @override
  void log({
    required DiagnosticLevel level,
    required String module,
    required String operation,
    required String code,
    required String message,
    Object? error,
    StackTrace? stackTrace,
  }) {}
}

final class _SeqIdGenerator implements IdGeneratorPort {
  int _counter = 0;

  @override
  String generateUuid() =>
      '00000000-0000-4000-8000-${(_counter++).toString().padLeft(12, '0')}';
}

void main() {
  testWidgets(
    'renderiza pantalla base y oculta SyncStatusBanner al estar conectado',
    (tester) async {
      final syncPort = _FakeSyncStatusPort(SyncConnectionState.connected);
      addTearDown(syncPort.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildProductionOverrides(
            syncStatusPort: syncPort,
            logger: const _NoopLogger(),
            idGenerator: _SeqIdGenerator(),
          ),
          child: const MiseAndBatchApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mise and Batch — Slice 0 listo'), findsOneWidget);
      expect(find.text('Estado de sincronización: Conectado'), findsOneWidget);
      expect(find.text('Reconectando con el hogar...'), findsNothing);
      expect(
        find.text(
          'Sin conexión — puedes consultar los datos, pero los cambios requieren señal',
        ),
        findsNothing,
      );

      syncPort.emit(SyncConnectionState.reconnecting);
      await tester.pump();
      await tester.pump();
      expect(find.text('Reconectando con el hogar...'), findsOneWidget);

      syncPort.emit(SyncConnectionState.offline);
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'Sin conexión — puedes consultar los datos, pero los cambios requieren señal',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('BootstrapErrorScreen ofrece Reintentar sin campos de login', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(home: BootstrapErrorScreen(onRetry: () => retried = true)),
    );

    expect(
      find.text(
        'Se necesita conexión a internet la primera vez para conectar con el hogar.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TextFormField), findsNothing);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(retried, isTrue);
  });
}
