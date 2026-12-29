import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final class GherkinDataTable {
  const GherkinDataTable(this.rows);

  final List<Map<String, String>> rows;

  bool get isEmpty => rows.isEmpty;
  int get length => rows.length;
}

final class ParsedStep {
  const ParsedStep({
    required this.keyword,
    required this.text,
    required this.lineNumber,
    this.table,
  });

  final String keyword;
  final String text;
  final int lineNumber;
  final GherkinDataTable? table;
}

final class ParsedScenario {
  const ParsedScenario({
    required this.name,
    required this.tags,
    required this.steps,
  });

  final String name;
  final List<String> tags;
  final List<ParsedStep> steps;
}

final class ParsedFeature {
  const ParsedFeature({
    required this.name,
    required this.tags,
    required this.backgroundSteps,
    required this.scenarios,
  });

  final String name;
  final List<String> tags;
  final List<ParsedStep> backgroundSteps;
  final List<ParsedScenario> scenarios;
}

final class ScenarioContext {
  final Map<String, Object?> _values = {};

  T read<T>(String key) {
    if (!_values.containsKey(key)) {
      throw StateError('Clave "$key" no encontrada en ScenarioContext.');
    }
    return _values[key] as T;
  }

  T? readOrNull<T>(String key) => _values[key] as T?;

  void write(String key, Object? value) {
    _values[key] = value;
  }
}

typedef StepHandler =
    FutureOr<void> Function(
      ScenarioContext context,
      RegExpMatch match,
      GherkinDataTable? table,
    );

final class StepDefinition {
  StepDefinition(String pattern, this.handler) : regex = RegExp(pattern);

  final RegExp regex;
  final StepHandler handler;
}

final class UnmatchedGherkinStepError extends StateError {
  UnmatchedGherkinStepError(ParsedStep step)
    : super(
        'Paso Gherkin sin definición coincidente (línea ${step.lineNumber}): '
        '${step.keyword} ${step.text}',
      );
}

final class AmbiguousGherkinStepError extends StateError {
  AmbiguousGherkinStepError(ParsedStep step, List<String> patterns)
    : super(
        'Paso Gherkin ambiguo (${patterns.length} coincidencias, línea '
        '${step.lineNumber}): ${step.keyword} ${step.text} -> $patterns',
      );
}

final class StepRegistry {
  final List<StepDefinition> _definitions = [];

  void register(String pattern, StepHandler handler) {
    _definitions.add(StepDefinition(pattern, handler));
  }

  void dado(String pattern, StepHandler handler) => register(pattern, handler);
  void cuando(String pattern, StepHandler handler) =>
      register(pattern, handler);
  void entonces(String pattern, StepHandler handler) =>
      register(pattern, handler);

  Future<void> execute(ParsedStep step, ScenarioContext context) async {
    final matches = <(StepDefinition, RegExpMatch)>[];
    for (final def in _definitions) {
      final match = def.regex.firstMatch(step.text);
      if (match != null) {
        matches.add((def, match));
      }
    }

    if (matches.isEmpty) {
      throw UnmatchedGherkinStepError(step);
    }
    if (matches.length > 1) {
      throw AmbiguousGherkinStepError(
        step,
        matches.map((m) => m.$1.regex.pattern).toList(),
      );
    }

    final (definition, match) = matches.single;
    await definition.handler(context, match, step.table);
  }
}

final RegExp _stepKeywordRegex = RegExp(
  r'^(Dado|Cuando|Entonces|Y|Pero)\s+(.+)$',
);

List<String> _parseTags(String line) {
  return line
      .split(RegExp(r'\s+'))
      .where((token) => token.startsWith('@') && token.length > 1)
      .map((tag) => tag.substring(1))
      .toList();
}

List<String> _splitTableRow(String line) {
  final trimmed = line.trim();
  final inner = trimmed.substring(1, trimmed.length - 1);
  return inner.split('|').map((cell) => cell.trim()).toList();
}

ParsedFeature parseFeatureContent(String content) {
  final lines = content.split(RegExp(r'\r?\n'));
  var pendingTags = <String>[];
  String? featureName;
  var featureTags = <String>[];
  final backgroundSteps = <ParsedStep>[];
  final scenarios = <ParsedScenario>[];

  List<ParsedStep>? currentSteps;
  var inBackground = false;
  String? currentScenarioName;
  var currentScenarioTags = <String>[];

  void flushScenario() {
    if (currentScenarioName != null && currentSteps != null) {
      scenarios.add(
        ParsedScenario(
          name: currentScenarioName!,
          tags: currentScenarioTags,
          steps: List<ParsedStep>.unmodifiable(currentSteps!),
        ),
      );
      currentScenarioName = null;
      currentScenarioTags = <String>[];
      currentSteps = null;
    }
  }

  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }

    if (trimmed.startsWith('@')) {
      pendingTags = [...pendingTags, ..._parseTags(trimmed)];
      continue;
    }

    if (trimmed.startsWith('Característica:')) {
      featureName = trimmed.substring('Característica:'.length).trim();
      featureTags = pendingTags;
      pendingTags = <String>[];
      continue;
    }

    if (trimmed.startsWith('Antecedentes:')) {
      flushScenario();
      inBackground = true;
      currentSteps = backgroundSteps;
      pendingTags = <String>[];
      continue;
    }

    if (trimmed.startsWith('Escenario:')) {
      flushScenario();
      inBackground = false;
      currentScenarioName = trimmed.substring('Escenario:'.length).trim();
      currentScenarioTags = pendingTags;
      currentSteps = <ParsedStep>[];
      pendingTags = <String>[];
      continue;
    }

    final stepMatch = _stepKeywordRegex.firstMatch(trimmed);
    if (stepMatch != null) {
      if (currentSteps == null) {
        throw FormatException(
          'Paso fuera de Antecedentes o Escenario (línea ${i + 1}): $trimmed',
        );
      }
      final keyword = stepMatch.group(1)!;
      final text = stepMatch.group(2)!.trim();
      final tableLines = <String>[];
      var nextIndex = i + 1;
      while (nextIndex < lines.length) {
        final peek = lines[nextIndex].trim();
        if (peek.isEmpty || peek.startsWith('#')) {
          if (tableLines.isEmpty) {
            nextIndex++;
            continue;
          }
          break;
        }
        if (peek.startsWith('|') && peek.endsWith('|')) {
          tableLines.add(peek);
          nextIndex++;
          continue;
        }
        break;
      }

      GherkinDataTable? table;
      if (tableLines.isNotEmpty) {
        final headers = _splitTableRow(tableLines.first);
        final rows = <Map<String, String>>[];
        for (final rowLine in tableLines.skip(1)) {
          final cells = _splitTableRow(rowLine);
          if (cells.length != headers.length) {
            throw FormatException(
              'Tabla Gherkin malformada cerca de la línea ${i + 1}.',
            );
          }
          rows.add({
            for (var c = 0; c < headers.length; c++) headers[c]: cells[c],
          });
        }
        table = GherkinDataTable(rows);
        i = nextIndex - 1;
      }

      currentSteps!.add(
        ParsedStep(
          keyword: keyword,
          text: text,
          lineNumber: i + 1,
          table: table,
        ),
      );
      continue;
    }

    if (inBackground || currentSteps != null) {
      throw FormatException(
        'Línea Gherkin no reconocida (línea ${i + 1}): $trimmed',
      );
    }
  }

  flushScenario();

  if (featureName == null || featureName.isEmpty) {
    throw const FormatException(
      'El archivo .feature no define Característica.',
    );
  }

  return ParsedFeature(
    name: featureName,
    tags: featureTags,
    backgroundSteps: List<ParsedStep>.unmodifiable(backgroundSteps),
    scenarios: List<ParsedScenario>.unmodifiable(scenarios),
  );
}

String _toFlutterTestTag(String rawTag) {
  return rawTag.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '-');
}

void runFeatureSource(
  String source,
  StepRegistry registry, {
  ScenarioContext Function()? contextFactory,
}) {
  final feature = parseFeatureContent(source);
  final createContext = contextFactory ?? ScenarioContext.new;

  group(feature.name, () {
    for (final scenario in feature.scenarios) {
      final combinedTags =
          {...feature.tags, ...scenario.tags}.map(_toFlutterTestTag).toList();
      test(scenario.name, tags: combinedTags, () async {
        final context = createContext();
        for (final step in feature.backgroundSteps) {
          await registry.execute(step, context);
        }
        for (final step in scenario.steps) {
          await registry.execute(step, context);
        }
      });
    }
  });
}

void runFeatureFile(
  String path,
  StepRegistry registry, {
  ScenarioContext Function()? contextFactory,
}) {
  final content = File(path).readAsStringSync();
  runFeatureSource(content, registry, contextFactory: contextFactory);
}
