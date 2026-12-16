import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('core/terminal imports only domain/core ports, not adapters or app', () {
    final terminalRoot = Directory('lib/core/terminal');
    final violations = <String>[];
    final directive = RegExp(r"(?:import|export)\s+'([^']+)'\s*;");

    for (final entity in terminalRoot.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final match in directive.allMatches(source)) {
        final uri = match.group(1)!;
        final resolved = uri.startsWith('package:tunner/')
            ? 'lib/${uri.substring('package:tunner/'.length)}'
            : uri.startsWith('package:')
            ? uri
            : Uri.file(entity.path).resolve(uri).path;
        final normalized = resolved.replaceAll('\\', '/');
        final forbidden =
            normalized.contains('/infrastructure/') ||
            normalized.startsWith('lib/app/') ||
            normalized.startsWith('lib/features/') ||
            normalized.startsWith('lib/mcp/');
        if (forbidden) violations.add('${entity.path}: $uri');
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
