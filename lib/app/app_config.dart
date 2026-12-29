import 'package:mise_and_batch/src/shared/domain/result.dart';

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

final class AppConfig {
  const AppConfig._({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.bootstrapHouseholdId,
    required this.bootstrapTechEmail,
    required this.bootstrapTechPassword,
  });

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String bootstrapHouseholdId;
  final String bootstrapTechEmail;
  final String bootstrapTechPassword;

  static Result<AppConfig, String> validate({
    required String supabaseUrl,
    required String supabaseAnonKey,
    required String bootstrapHouseholdId,
    required String bootstrapTechEmail,
    required String bootstrapTechPassword,
  }) {
    final trimmedUrl = supabaseUrl.trim();
    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return const Failure(
        'SUPABASE_URL debe ser una URI http/https válida y no vacía.',
      );
    }

    final trimmedAnonKey = supabaseAnonKey.trim();
    if (trimmedAnonKey.isEmpty) {
      return const Failure('SUPABASE_ANON_KEY no puede estar vacía.');
    }

    final trimmedHouseholdId = bootstrapHouseholdId.trim();
    if (!_uuidPattern.hasMatch(trimmedHouseholdId)) {
      return const Failure('BOOTSTRAP_HOUSEHOLD_ID debe ser un UUID válido.');
    }

    final trimmedEmail = bootstrapTechEmail.trim();
    if (trimmedEmail.isEmpty) {
      return const Failure('BOOTSTRAP_TECH_EMAIL no puede estar vacío.');
    }

    if (bootstrapTechPassword.trim().isEmpty) {
      return const Failure('BOOTSTRAP_TECH_PASSWORD no puede estar vacía.');
    }

    return Success(
      AppConfig._(
        supabaseUrl: trimmedUrl,
        supabaseAnonKey: trimmedAnonKey,
        bootstrapHouseholdId: trimmedHouseholdId,
        bootstrapTechEmail: trimmedEmail,
        bootstrapTechPassword: bootstrapTechPassword,
      ),
    );
  }

  static Result<AppConfig, String> fromEnvironment() {
    return validate(
      supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
      bootstrapHouseholdId: const String.fromEnvironment(
        'BOOTSTRAP_HOUSEHOLD_ID',
      ),
      bootstrapTechEmail: const String.fromEnvironment('BOOTSTRAP_TECH_EMAIL'),
      bootstrapTechPassword: const String.fromEnvironment(
        'BOOTSTRAP_TECH_PASSWORD',
      ),
    );
  }
}
