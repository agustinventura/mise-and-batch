import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

void main() {
  group('AppConfig.validate', () {
    test('acepta una configuración válida', () {
      final result = AppConfig.validate(
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'anon-key-123',
        bootstrapHouseholdId: '11111111-1111-4111-8111-111111111111',
        bootstrapTechEmail: 'dogfood-local@miseandbatch.local',
        bootstrapTechPassword: 'secret',
      );

      expect(result, isA<Success<AppConfig, String>>());
    });

    test('rechaza URL vacía o sin esquema http/https', () {
      final result = AppConfig.validate(
        supabaseUrl: 'ftp://example.com',
        supabaseAnonKey: 'anon-key-123',
        bootstrapHouseholdId: '11111111-1111-4111-8111-111111111111',
        bootstrapTechEmail: 'dogfood-local@miseandbatch.local',
        bootstrapTechPassword: 'secret',
      );
      expect(result, isA<Failure<AppConfig, String>>());
    });

    test('rechaza ANON_KEY vacía', () {
      final result = AppConfig.validate(
        supabaseUrl: 'http://127.0.0.1:54321',
        supabaseAnonKey: '   ',
        bootstrapHouseholdId: '11111111-1111-4111-8111-111111111111',
        bootstrapTechEmail: 'dogfood-local@miseandbatch.local',
        bootstrapTechPassword: 'secret',
      );
      expect(result, isA<Failure<AppConfig, String>>());
    });

    test('rechaza BOOTSTRAP_HOUSEHOLD_ID que no sea UUID', () {
      final result = AppConfig.validate(
        supabaseUrl: 'http://127.0.0.1:54321',
        supabaseAnonKey: 'anon-key-123',
        bootstrapHouseholdId: 'not-a-uuid',
        bootstrapTechEmail: 'dogfood-local@miseandbatch.local',
        bootstrapTechPassword: 'secret',
      );
      expect(result, isA<Failure<AppConfig, String>>());
    });

    test('rechaza email o password vacíos', () {
      final missingEmail = AppConfig.validate(
        supabaseUrl: 'http://127.0.0.1:54321',
        supabaseAnonKey: 'anon-key-123',
        bootstrapHouseholdId: '11111111-1111-4111-8111-111111111111',
        bootstrapTechEmail: '',
        bootstrapTechPassword: 'secret',
      );
      final missingPass = AppConfig.validate(
        supabaseUrl: 'http://127.0.0.1:54321',
        supabaseAnonKey: 'anon-key-123',
        bootstrapHouseholdId: '11111111-1111-4111-8111-111111111111',
        bootstrapTechEmail: 'dogfood-local@miseandbatch.local',
        bootstrapTechPassword: '',
      );
      expect(missingEmail, isA<Failure<AppConfig, String>>());
      expect(missingPass, isA<Failure<AppConfig, String>>());
    });
  });
}
