import 'dart:convert';
import 'dart:io';

import '../test/core/architecture/import_graph/import_graph_analyzer.dart';

/// Counts unique instrumented lines, combining repeated LCOV records.
({int covered, int total}) coverageCounts(String lcov) {
  final files = <String, Map<int, bool>>{};
  String? current;
  for (final raw in const LineSplitter().convert(lcov)) {
    final line = raw.trim();
    if (line.startsWith('SF:')) {
      current = line.substring(3);
      files.putIfAbsent(current, () => {});
    } else if (line.startsWith('DA:') && current != null) {
      final fields = line.substring(3).split(',');
      if (fields.length < 2) throw FormatException('Invalid LCOV line: $line');
      final number = int.parse(fields[0]);
      final hits = int.parse(fields[1]);
      final lines = files[current]!;
      lines[number] = (lines[number] ?? false) || hits > 0;
    } else if (line == 'end_of_record') {
      current = null;
    }
  }
  final values = files.values.expand((lines) => lines.values);
  final total = values.length;
  if (total == 0) throw const FormatException('LCOV has no measured lines');
  return (covered: values.where((hit) => hit).length, total: total);
}

/// Counts physical source lines in the application and native engine.
int sourceLines(Directory root) => root
    .listSync(recursive: true, followLinks: false)
    .whereType<File>()
    .where(
      (file) =>
          file.path.endsWith('.dart') ||
          file.path.endsWith('.c') ||
          file.path.endsWith('.h'),
    )
    .fold(0, (count, file) => count + file.readAsLinesSync().length);

String healthReport({
  required String revision,
  required int loc,
  required int covered,
  required int total,
  required int fileScc,
  required int featureScc,
  required int moduleScc,
  required int issues,
}) {
  final percent = (100 * covered / total).toStringAsFixed(2);
  return '''# Salud técnica de Tunner

| Métrica | Valor |
| --- | ---: |
| Revisión | `$revision` |
| LOC físicas (lib y native) | $loc |
| Cobertura de líneas | $percent% ($covered/$total) |
| SCC de archivos | $fileScc |
| SCC de funcionalidades | $featureScc |
| SCC de módulos | $moduleScc |
| Issues abiertos | $issues |
''';
}

void main(List<String> args) {
  final options = <String, String>{};
  for (final arg in args) {
    final split = arg.indexOf('=');
    if (split < 3 || !arg.startsWith('--')) {
      throw FormatException('Expected --name=value: $arg');
    }
    options[arg.substring(2, split)] = arg.substring(split + 1);
  }
  String requiredOption(String name) {
    final value = options[name];
    if (value == null || value.isEmpty) {
      throw ArgumentError('Missing --$name');
    }
    return value;
  }

  final issues = int.parse(requiredOption('issues'));
  if (issues < 0) throw ArgumentError('Issue count must be nonnegative');
  final coverage = coverageCounts(
    File(requiredOption('lcov')).readAsStringSync(),
  );
  final graph = const ImportGraphAnalyzer().analyzeDirectory(Directory('lib'));
  final report = healthReport(
    revision: requiredOption('revision'),
    loc: sourceLines(Directory('lib')) + sourceLines(Directory('native')),
    covered: coverage.covered,
    total: coverage.total,
    fileScc: graph.fileSccs.length,
    featureScc: graph.featureSccs.length,
    moduleScc: graph.moduleSccs.length,
    issues: issues,
  );
  File(requiredOption('output')).writeAsStringSync(report);
}
