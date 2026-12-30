import 'dart:async';

import 'package:flutter/services.dart' hide DiagnosticLevel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide DiagnosticLevel;
import 'package:mise_and_batch/app/app.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/app/bootstrap.dart';
import 'package:mise_and_batch/app/di_overrides.dart';
import 'package:mise_and_batch/app/error_boundary.dart';
import 'package:mise_and_batch/app/router.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/developer_diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/shared/infrastructure/uuid_id_generator.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  const logger = DeveloperDiagnosticLogger();
  final router = buildAppRouter();
  installGlobalErrorBoundary(logger, onRecover: () => router.go('/'));

  final configResult = AppConfig.fromEnvironment();
  runApp(
    _BootstrapHost(configResult: configResult, logger: logger, router: router),
  );
}

class _BootstrapHost extends StatefulWidget {
  const _BootstrapHost({
    required this.configResult,
    required this.logger,
    required this.router,
  });

  final Result<AppConfig, String> configResult;
  final DiagnosticLogger logger;
  final GoRouter router;

  @override
  State<_BootstrapHost> createState() => _BootstrapHostState();
}

class _BootstrapHostState extends State<_BootstrapHost> {
  final SupabaseSyncStatusController _syncStatusController =
      SupabaseSyncStatusController();
  final UuidIdGenerator _idGenerator = const UuidIdGenerator();

  bool _isLoading = true;
  bool _isReady = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_attemptBootstrap());
  }

  @override
  void dispose() {
    unawaited(_syncStatusController.dispose());
    widget.router.dispose();
    super.dispose();
  }

  Future<void> _attemptBootstrap() async {
    switch (widget.configResult) {
      case Failure(:final error):
        widget.logger.log(
          level: DiagnosticLevel.fatal,
          module: 'app',
          operation: 'config',
          code: 'InvalidAppConfig',
          message: error,
        );
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isReady = false;
          _errorMessage =
              'Falta configuración válida de arranque para conectar con el hogar.';
        });
      case Success(:final value):
        if (mounted) {
          setState(() {
            _isLoading = true;
            _errorMessage = null;
          });
        }
        final bootstrap = SupabaseSessionBootstrap(
          config: value,
          logger: widget.logger,
        );
        final sessionResult = await bootstrap.ensureAuthenticatedSession();
        if (!mounted) return;
        switch (sessionResult) {
          case Success<Unit, InfrastructureFailure> _:
            setState(() {
              _isLoading = false;
              _isReady = true;
              _errorMessage = null;
            });
          case Failure(:final error):
            _syncStatusController.markOffline();
            setState(() {
              _isLoading = false;
              _isReady = false;
              _errorMessage = formatInfrastructureFailureMessage(error);
            });
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isReady) {
      return ProviderScope(
        overrides: buildProductionOverrides(
          syncStatusPort: _syncStatusController,
          logger: widget.logger,
          idGenerator: _idGenerator,
        ),
        child: MiseAndBatchApp(router: widget.router),
      );
    }

    return MaterialApp(
      title: 'Mise and Batch',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3E6B48),
      ),
      home:
          _isLoading
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : BootstrapErrorScreen(
                onRetry: () => unawaited(_attemptBootstrap()),
                message:
                    _errorMessage ??
                    'Se necesita conexión a internet la primera vez para conectar con el hogar.',
              ),
    );
  }
}
