import 'package:material_ui/material_ui.dart' hide DiagnosticLevel;
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseSessionBootstrap {
  const SupabaseSessionBootstrap({
    required this.config,
    required this.logger,
    this.requestTimeout = const Duration(seconds: 6),
  });

  final AppConfig config;
  final DiagnosticLogger logger;
  final Duration requestTimeout;

  static bool _isInitialized = false;

  Future<Result<Unit, InfrastructureFailure>>
  ensureAuthenticatedSession() async {
    try {
      if (!_isInitialized) {
        await Supabase.initialize(
          url: config.supabaseUrl,
          publishableKey: config.supabaseAnonKey,
        ).timeout(requestTimeout);
        _isInitialized = true;
      }

      final auth = Supabase.instance.client.auth;
      final session = auth.currentSession;
      if (session != null && !session.isExpired) {
        return const Success(Unit.value);
      }

      if (session != null && session.isExpired) {
        try {
          await auth.refreshSession().timeout(requestTimeout);
          return const Success(Unit.value);
        } on Object catch (error, stackTrace) {
          logger.log(
            level: DiagnosticLevel.warning,
            module: 'app',
            operation: 'refreshSession',
            code: 'RefreshFallback',
            message: 'Fallo al refrescar sesión; intentando signIn silencioso.',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }

      await auth
          .signInWithPassword(
            email: config.bootstrapTechEmail,
            password: config.bootstrapTechPassword,
          )
          .timeout(requestTimeout);

      return const Success(Unit.value);
    } on Object catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: logger,
          module: 'app',
          operation: 'ensureAuthenticatedSession',
        ),
      );
    }
  }
}

class BootstrapErrorScreen extends StatelessWidget {
  const BootstrapErrorScreen({
    required this.onRetry,
    this.message =
        'Se necesita conexión a internet la primera vez para conectar con el hogar.',
    this.isRetrying = false,
    super.key,
  });

  final VoidCallback onRetry;
  final String message;
  final bool isRetrying;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.wifi_off,
                  size: 56,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  'No se pudo conectar con el hogar',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(160, 48),
                  ),
                  onPressed: isRetrying ? null : onRetry,
                  icon:
                      isRetrying
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
