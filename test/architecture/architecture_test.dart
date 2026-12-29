import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _packagePrefix = 'package:mise_and_batch/';
const List<String> _moduleOrder = [
  'shared',
  'household',
  'recipes',
  'weekly_menu',
  'shopping_list',
];

final RegExp _directiveRegex = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);
final RegExp _partRegex = RegExp(
  r'''^\s*part\s+['"]([^'"]+)['"]''',
  multiLine: true,
);
final RegExp _moduleLayerRegex = RegExp(
  r'^src/([^/]+)/(domain|application|infrastructure|presentation)/',
);

String _stripComments(String source) {
  final withoutBlockComments = source.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  return withoutBlockComments.replaceAll(RegExp(r'//.*$', multiLine: true), '');
}

List<String> evaluateArchitectureRules(
  Map<String, String> libFilesByRelativePath,
) {
  final violations = <String>[];

  for (final entry in libFilesByRelativePath.entries) {
    final normalizedPath = entry.key.replaceAll(r'\', '/');
    final cleanSource = _stripComments(entry.value);
    final match = _moduleLayerRegex.firstMatch(normalizedPath);
    final currentModule = match?.group(1);
    final currentLayer = match?.group(2);
    final isCore = currentLayer == 'domain' || currentLayer == 'application';

    // G2: Cero archivos generados ni directivas part '*.g.dart' / '*.freezed.dart' en núcleo.
    if (isCore &&
        (normalizedPath.endsWith('.g.dart') ||
            normalizedPath.endsWith('.freezed.dart'))) {
      violations.add(
        '[G2] $normalizedPath: archivo generado prohibido en el núcleo (ADR-002).',
      );
    }
    for (final partMatch in _partRegex.allMatches(cleanSource)) {
      final target = partMatch.group(1)!;
      if (isCore &&
          (target.endsWith('.g.dart') || target.endsWith('.freezed.dart'))) {
        violations.add(
          '[G2] $normalizedPath: directiva part "$target" prohibida en el núcleo (ADR-002).',
        );
      }
    }

    for (final directive in _directiveRegex.allMatches(cleanSource)) {
      final uri = directive.group(1)!;

      // G5: dart:io solo permitido en **/infrastructure/**.
      if (uri == 'dart:io' && currentLayer != 'infrastructure') {
        violations.add(
          '[G5] $normalizedPath: dart:io prohibido fuera de infrastructure/ (ADR-002).',
        );
      }

      // G1: pureza del núcleo (domain / application).
      if (isCore) {
        if (uri.startsWith('package:flutter/') ||
            uri == 'dart:ui' ||
            (uri.startsWith('package:') && !uri.startsWith(_packagePrefix))) {
          violations.add(
            '[G1] $normalizedPath: import "$uri" prohibido en $currentLayer (ADR-001, ADR-002).',
          );
        }
      }

      if (!uri.startsWith(_packagePrefix)) {
        continue;
      }

      final targetPath = uri.substring(_packagePrefix.length);

      // Ningún módulo bajo src/ puede importar app/.
      if (currentModule != null && targetPath.startsWith('app/')) {
        violations.add(
          '[G3] $normalizedPath: los módulos src/ no pueden importar app/ ($uri) (ADR-001).',
        );
        continue;
      }

      final targetMatch = _moduleLayerRegex.firstMatch(targetPath);
      if (currentModule == null ||
          currentLayer == null ||
          targetMatch == null) {
        continue;
      }

      final targetModule = targetMatch.group(1)!;
      final targetLayer = targetMatch.group(2)!;

      // G3: aislamiento entre anillos hexagonales dentro del mismo o distinto módulo.
      if (currentLayer == 'domain' && targetLayer != 'domain') {
        violations.add(
          '[G3] $normalizedPath: domain solo puede importar domain ($uri) (ADR-001).',
        );
      } else if (currentLayer == 'application' &&
          (targetLayer == 'infrastructure' || targetLayer == 'presentation')) {
        violations.add(
          '[G3] $normalizedPath: application no puede importar $targetLayer ($uri) (ADR-001).',
        );
      } else if (currentLayer == 'presentation' &&
          targetLayer == 'infrastructure') {
        violations.add(
          '[G3] $normalizedPath: presentation no puede importar infrastructure ($uri) (ADR-001).',
        );
      } else if (currentLayer == 'infrastructure' &&
          targetLayer == 'presentation') {
        violations.add(
          '[G3] $normalizedPath: infrastructure no puede importar presentation ($uri) (ADR-001).',
        );
      }

      // G4: DAG modular y Regla 1.
      if (targetModule != currentModule) {
        final currentIdx = _moduleOrder.indexOf(currentModule);
        final targetIdx = _moduleOrder.indexOf(targetModule);
        if (currentIdx == -1 || targetIdx == -1) {
          violations.add(
            '[G4] $normalizedPath: módulo desconocido en DAG ($currentModule -> $targetModule).',
          );
        } else if (targetIdx > currentIdx) {
          violations.add(
            '[G4] $normalizedPath: inversión de DAG ($currentModule -> $targetModule) ($uri) (ADR-001).',
          );
        } else {
          final isSharedPresentation =
              currentLayer == 'presentation' &&
              targetModule == 'shared' &&
              targetLayer == 'presentation';
          final isSharedInfrastructure =
              currentLayer == 'infrastructure' &&
              targetModule == 'shared' &&
              targetLayer == 'infrastructure';
          if (targetLayer != 'domain' &&
              !isSharedPresentation &&
              !isSharedInfrastructure) {
            violations.add(
              '[G4] $normalizedPath: cruce inter-módulo solo permitido hacia domain, shared/presentation o shared/infrastructure ($uri) (ADR-001).',
            );
          }
        }
      }
    }
  }

  return violations;
}

Map<String, String> _loadLibDartFiles() {
  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    return const {};
  }
  final files = <String, String>{};
  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      final normalized = entity.path.replaceAll(r'\', '/');
      final relative =
          normalized.startsWith('lib/') ? normalized.substring(4) : normalized;
      files[relative] = entity.readAsStringSync();
    }
  }
  return files;
}

void main() {
  group('Guardrails arquitectónicos (G1-G5)', () {
    test('el código actual de lib/ cumple G1-G5 sin violaciones', () {
      final violations = evaluateArchitectureRules(_loadLibDartFiles());
      expect(violations, isEmpty, reason: violations.join('\n'));
    });

    test('G1 detecta imports externos/Flutter en domain y application', () {
      final bad = evaluateArchitectureRules({
        'src/recipes/domain/recipe.dart':
            "import 'package:flutter/material.dart';",
        'src/recipes/domain/widget_leak.dart':
            "import 'package:material_ui/material_ui.dart';",
        'src/recipes/application/create_recipe.dart':
            "import 'package:supabase_flutter/supabase_flutter.dart';",
      });
      expect(bad.where((v) => v.startsWith('[G1]')).length, 3);

      final ok = evaluateArchitectureRules({
        'src/recipes/domain/recipe.dart':
            "import 'package:mise_and_batch/src/shared/domain/result.dart';",
      });
      expect(ok, isEmpty);
    });

    test(
      'G2 detecta directivas part *.g.dart y *.freezed.dart en el núcleo',
      () {
        final bad = evaluateArchitectureRules({
          'src/recipes/domain/recipe.dart': "part 'recipe.g.dart';",
          'src/recipes/application/use_case.dart':
              "part 'use_case.freezed.dart';",
        });
        expect(bad.where((v) => v.startsWith('[G2]')).length, 2);

        final ok = evaluateArchitectureRules({
          'src/recipes/domain/recipe.dart': "final class Recipe {}",
        });
        expect(ok, isEmpty);
      },
    );

    test('G3 detecta acoplamientos prohibidos entre capas hexagonales', () {
      final bad = evaluateArchitectureRules({
        'src/recipes/domain/recipe.dart':
            "import 'package:mise_and_batch/src/recipes/application/uc.dart';",
        'src/recipes/application/uc.dart':
            "import 'package:mise_and_batch/src/recipes/infrastructure/repo.dart';",
        'src/recipes/presentation/view.dart':
            "import 'package:mise_and_batch/src/recipes/infrastructure/repo.dart';",
      });
      expect(bad.where((v) => v.startsWith('[G3]')).length, 3);

      final ok = evaluateArchitectureRules({
        'src/recipes/presentation/view.dart':
            "import 'package:mise_and_batch/src/recipes/application/uc.dart';",
      });
      expect(ok, isEmpty);
    });

    test(
      'G4 protege el DAG modular y permite shared/presentation y shared/infrastructure',
      () {
        final bad = evaluateArchitectureRules({
          'src/household/domain/h.dart':
              "import 'package:mise_and_batch/src/recipes/domain/r.dart';",
          'src/recipes/presentation/v.dart':
              "import 'package:mise_and_batch/src/household/presentation/p.dart';",
          'src/recipes/infrastructure/repo.dart':
              "import 'package:mise_and_batch/src/household/infrastructure/other.dart';",
        });
        expect(bad.where((v) => v.startsWith('[G4]')).length, 3);

        final ok = evaluateArchitectureRules({
          'src/recipes/presentation/v.dart':
              "import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';",
          'src/recipes/infrastructure/repo.dart':
              "import 'package:mise_and_batch/src/shared/infrastructure/supabase_error_mapper.dart';",
          'src/weekly_menu/domain/m.dart':
              "import 'package:mise_and_batch/src/recipes/domain/r.dart';",
        });
        expect(ok, isEmpty);
      },
    );

    test('G5 restringe dart:io exclusivamente a infrastructure/', () {
      final bad = evaluateArchitectureRules({
        'app/bootstrap.dart': "import 'dart:io';",
        'src/shared/domain/x.dart': "import 'dart:io';",
        'src/shared/presentation/y.dart': "import 'dart:io';",
      });
      expect(bad.where((v) => v.startsWith('[G5]')).length, 3);

      final ok = evaluateArchitectureRules({
        'src/shared/infrastructure/net.dart': "import 'dart:io';",
      });
      expect(ok, isEmpty);
    });
  });
}
