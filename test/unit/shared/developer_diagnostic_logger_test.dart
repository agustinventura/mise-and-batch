import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/infrastructure/developer_diagnostic_logger.dart';

void main() {
  group('DeveloperDiagnosticLogger y redacción de secretos', () {
    test('enmascara JWT, Bearer, apikey, password y URLs', () {
      const raw =
          'POST https://abcxyz.supabase.co/rest/v1/recipes '
          'Authorization: Bearer my.secret.token '
          'jwt=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.signature123 '
          'apikey=sb_secret_value password=supersecret';

      final sanitized = redactSensitiveText(raw);

      expect(sanitized, isNot(contains('abcxyz.supabase.co')));
      expect(sanitized, isNot(contains('my.secret.token')));
      expect(sanitized, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(sanitized, isNot(contains('sb_secret_value')));
      expect(sanitized, isNot(contains('supersecret')));
      expect(sanitized, contains('[REDACTED_URL]'));
      expect(sanitized, contains('Bearer [REDACTED]'));
      expect(sanitized, contains('[REDACTED_JWT]'));
      expect(sanitized, contains('apikey=[REDACTED]'));
      expect(sanitized, contains('password=[REDACTED]'));
    });

    test(
      'formatea la entrada con la estructura esperada y mensaje sanitizado',
      () {
        final formatted = formatDiagnosticEntry(
          level: DiagnosticLevel.warning,
          module: 'shopping_list',
          operation: 'setItemPurchased',
          code: 'NetworkUnavailable',
          message: 'Fallo hacia https://example.supabase.co',
        );

        expect(
          formatted,
          '[MiseBatch][warning][shopping_list][setItemPurchased] '
          'code=NetworkUnavailable msg=Fallo hacia [REDACTED_URL]',
        );
      },
    );
  });
}
