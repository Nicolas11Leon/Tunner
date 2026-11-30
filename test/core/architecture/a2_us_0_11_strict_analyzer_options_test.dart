import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripYamlComment(String line) {
  var inSingleQuote = false;
  var inDoubleQuote = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == "'" && !inDoubleQuote) {
      inSingleQuote = !inSingleQuote;
    } else if (ch == '"' && !inSingleQuote) {
      inDoubleQuote = !inDoubleQuote;
    } else if (ch == '#' && !inSingleQuote && !inDoubleQuote) {
      return line.substring(0, i);
    }
  }
  return line;
}

int _leadingSpaces(String line) {
  var count = 0;
  while (count < line.length && line[count] == ' ') {
    count++;
  }
  return count;
}

List<String> _extractSectionLines(
  List<String> rawLines,
  List<String> sectionPath,
) {
  final cleaned = rawLines
      .map(_stripYamlComment)
      .where((line) => line.trim().isNotEmpty)
      .toList();

  var startIndex = 0;
  var endIndex = cleaned.length;
  var minIndent = -1;

  for (final key in sectionPath) {
    var foundIndex = -1;
    var foundIndent = -1;

    for (var i = startIndex; i < endIndex; i++) {
      final line = cleaned[i];
      final indent = _leadingSpaces(line);
      if (indent <= minIndent) {
        continue;
      }
      final trimmed = line.trim();
      if (trimmed == '$key:' || trimmed.startsWith('$key: ')) {
        foundIndex = i;
        foundIndent = indent;
        break;
      }
    }

    if (foundIndex == -1) {
      return const <String>[];
    }

    var sectionEnd = endIndex;
    for (var i = foundIndex + 1; i < endIndex; i++) {
      final indent = _leadingSpaces(cleaned[i]);
      if (indent <= foundIndent) {
        sectionEnd = i;
        break;
      }
    }

    startIndex = foundIndex + 1;
    endIndex = sectionEnd;
    minIndent = foundIndent;
  }

  return cleaned.sublist(startIndex, endIndex);
}

Map<String, String> _parseKeyValueEntries(List<String> lines) {
  final result = <String, String>{};
  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.startsWith('- ')) {
      final ruleName = trimmed.substring(2).trim();
      if (ruleName.isNotEmpty) {
        result[ruleName] = 'true';
      }
      continue;
    }
    final colonIndex = trimmed.indexOf(':');
    if (colonIndex <= 0) {
      continue;
    }
    final key = trimmed.substring(0, colonIndex).trim();
    final value = trimmed.substring(colonIndex + 1).trim();
    result[key] = value;
  }
  return result;
}

void main() {
  group('A2-US-0.11 Strict Analyzer Mode Contract (DEP-02)', () {
    test(
      'analysis_options.yaml enables strict-casts, strict-inference, strict-raw-types, discarded_futures and avoid_dynamic_calls without global ignore',
      () {
        final file = File('analysis_options.yaml');
        expect(file.existsSync(), isTrue);

        final lines = file.readAsLinesSync();

        final languageEntries = _parseKeyValueEntries(
          _extractSectionLines(lines, const <String>['analyzer', 'language']),
        );
        expect(
          languageEntries['strict-casts'],
          equals('true'),
          reason: 'analyzer.language.strict-casts debe estar en true',
        );
        expect(
          languageEntries['strict-inference'],
          equals('true'),
          reason: 'analyzer.language.strict-inference debe estar en true',
        );
        expect(
          languageEntries['strict-raw-types'],
          equals('true'),
          reason: 'analyzer.language.strict-raw-types debe estar en true',
        );

        final linterRuleEntries = _parseKeyValueEntries(
          _extractSectionLines(lines, const <String>['linter', 'rules']),
        );
        expect(
          linterRuleEntries['discarded_futures'],
          equals('true'),
          reason: 'linter.rules.discarded_futures debe estar activo',
        );
        expect(
          linterRuleEntries['avoid_dynamic_calls'],
          equals('true'),
          reason: 'linter.rules.avoid_dynamic_calls debe estar activo',
        );

        final errorEntries = _parseKeyValueEntries(
          _extractSectionLines(lines, const <String>['analyzer', 'errors']),
        );
        final ignoredRules = errorEntries.entries
            .where((entry) => entry.value.toLowerCase() == 'ignore')
            .map((entry) => entry.key)
            .toList();
        expect(
          ignoredRules,
          isEmpty,
          reason:
              'analyzer.errors no debe suprimir reglas globalmente con ignore: $ignoredRules',
        );
      },
    );
  });
}
