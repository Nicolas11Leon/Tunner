import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('QA-08 MCP AOT entrypoint and modules have zero Flutter UI imports', () {
    final importPattern = RegExp(
      r'''^\s*import\s+['"]package:flutter/''',
      multiLine: true,
    );
    final targets = <File>[
      File('bin/tunner_mcp_server.dart'),
      ...Directory('lib/mcp')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')),
    ];

    expect(targets, isNotEmpty);
    for (final file in targets) {
      final content = file.readAsStringSync();
      expect(
        importPattern.hasMatch(content),
        isFalse,
        reason: 'Flutter UI import leaked into MCP AOT target: ${file.path}',
      );
    }
  });
}
