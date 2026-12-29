import 'package:flutter_test/flutter_test.dart';

import '../../helpers/gherkin_runner.dart';

void main() {
  const sampleFeature = '''
# language: es
@hito-0.3 @CU-06
Característica: Ejemplo de consolidación

  Antecedentes:
    Dado un contador inicial en 10

  @rapido
  Escenario: Suma ingredientes de una tabla
    Cuando se añaden las siguientes filas:
      | nombre | cantidad |
      | Arroz  | 5        |
      | Pasta  | 3        |
    Entonces el total es 18
''';

  group('GherkinRunner (parseo y ejecución)', () {
    test('parsea idioma, tags, antecedentes, escenario y tabla de datos', () {
      final feature = parseFeatureContent(sampleFeature);

      expect(feature.name, 'Ejemplo de consolidación');
      expect(feature.tags, ['hito-0.3', 'CU-06']);
      expect(feature.backgroundSteps.length, 1);
      expect(feature.scenarios.length, 1);

      final scenario = feature.scenarios.single;
      expect(scenario.tags, ['rapido']);
      expect(scenario.steps.length, 2);
      expect(scenario.steps.first.table?.rows, [
        {'nombre': 'Arroz', 'cantidad': '5'},
        {'nombre': 'Pasta', 'cantidad': '3'},
      ]);
    });

    final registry =
        StepRegistry()
          ..dado(r'^un contador inicial en (\d+)$', (ctx, match, _) {
            ctx.write('total', int.parse(match.group(1)!));
          })
          ..cuando(r'^se añaden las siguientes filas:$', (ctx, _, table) {
            var total = ctx.read<int>('total');
            for (final row in table!.rows) {
              total += int.parse(row['cantidad']!);
            }
            ctx.write('total', total);
          })
          ..entonces(r'^el total es (\d+)$', (ctx, match, _) {
            expect(ctx.read<int>('total'), int.parse(match.group(1)!));
          });

    runFeatureSource(sampleFeature, registry);

    test('falla en modo estricto si un paso no tiene coincidencias', () async {
      final emptyRegistry = StepRegistry();
      const step = ParsedStep(
        keyword: 'Dado',
        text: 'un paso inexistente',
        lineNumber: 4,
      );
      await expectLater(
        () => emptyRegistry.execute(step, ScenarioContext()),
        throwsA(isA<UnmatchedGherkinStepError>()),
      );
    });

    test(
      'falla en modo estricto si un paso es ambiguo (>1 coincidencia)',
      () async {
        final ambiguousRegistry =
            StepRegistry()
              ..dado(r'^un paso .*$', (context, match, table) {})
              ..dado(r'^un paso repetido$', (context, match, table) {});
        const step = ParsedStep(
          keyword: 'Dado',
          text: 'un paso repetido',
          lineNumber: 7,
        );
        await expectLater(
          () => ambiguousRegistry.execute(step, ScenarioContext()),
          throwsA(isA<AmbiguousGherkinStepError>()),
        );
      },
    );
  });
}
