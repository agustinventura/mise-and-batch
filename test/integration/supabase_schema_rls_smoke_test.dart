@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const localHouseholdId = '11111111-1111-4111-8111-111111111111';
  const otherHouseholdId = '99999999-9999-4999-8999-999999999999';

  group('Esquema Slice 0 y aislamiento RLS (Nivel 3)', () {
    late AppConfig config;

    setUpAll(() {
      final configResult = AppConfig.fromEnvironment();
      expect(
        configResult,
        isA<Success<AppConfig, String>>(),
        reason:
            'Ejecuta con --dart-define-from-file=config/supabase-credentials.local.json '
            'y --dart-define-from-file=config/bootstrap.local.json',
      );
      config = (configResult as Success<AppConfig, String>).value;
    });

    test('rol anon está bloqueado en households y members (ADR-006)', () async {
      final anonClient = SupabaseClient(
        config.supabaseUrl,
        config.supabaseAnonKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(anonClient.dispose);

      Future<bool> isBlocked(Future<Object?> Function() query) async {
        try {
          final rows = await query();
          return rows is List && rows.isEmpty;
        } on PostgrestException catch (error) {
          return error.code == '42501';
        }
      }

      expect(
        await isBlocked(() => anonClient.from('households').select('id, name')),
        isTrue,
      );
      expect(
        await isBlocked(
          () => anonClient.from('members').select('id, display_name'),
        ),
        isTrue,
      );
    });

    test('sesión técnica solo lee su hogar y sus 2 miembros semilla', () async {
      final client = SupabaseClient(
        config.supabaseUrl,
        config.supabaseAnonKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);

      await client.auth.signInWithPassword(
        email: config.bootstrapTechEmail,
        password: config.bootstrapTechPassword,
      );

      final households = await client
          .from('households')
          .select('id, name')
          .order('id');
      expect(households, hasLength(1));
      expect(households.single['id'], localHouseholdId);
      expect(households.single['name'], 'Casa Local');

      final otherHouseholdRows = await client
          .from('households')
          .select('id')
          .eq('id', otherHouseholdId);
      expect(otherHouseholdRows, isEmpty);

      final members = await client
          .from('members')
          .select('id, household_id, display_name')
          .order('id', ascending: true);
      expect(members, hasLength(2));
      expect(members.map((m) => m['display_name']).toList(), [
        'Agustín',
        'María',
      ]);
      expect(
        members.every((m) => m['household_id'] == localHouseholdId),
        isTrue,
      );

      final otherMemberRows = await client
          .from('members')
          .select('id')
          .eq('household_id', otherHouseholdId);
      expect(otherMemberRows, isEmpty);
    });
  });
}
