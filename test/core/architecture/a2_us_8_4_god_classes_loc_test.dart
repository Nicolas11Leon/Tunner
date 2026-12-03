import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const int maxLoc = 700;

  group('A2-US-8.4 (ARCH-10): God Classes <= 700 LOC', () {
    const targetFiles = <String>[
      'lib/features/navigation/presentation/main_app_shell.dart',
      'lib/features/workspaces/presentation/composition_notation_workspace_view.dart',
      'lib/core/design_system/organisms/studio_desktop_app_shell.dart',
      'lib/features/dj_console/presentation/dj_console_view_model.dart',
      'lib/features/dj_console/presentation/dj_studio_workstation_view.dart',
    ];

    for (final relativePath in targetFiles) {
      test('$relativePath must not exceed $maxLoc LOC', () {
        final file = File(relativePath);
        expect(file.existsSync(), isTrue, reason: 'Missing $relativePath');
        final lineCount = file.readAsLinesSync().length;
        expect(
          lineCount,
          lessThanOrEqualTo(maxLoc),
          reason: '$relativePath has $lineCount LOC (limit: $maxLoc)',
        );
      });
    }

    test('All files under lib/mcp/modules/ must not exceed $maxLoc LOC', () {
      final modulesDir = Directory('lib/mcp/modules');
      expect(modulesDir.existsSync(), isTrue);

      final violations = <String>[];
      final files =
          modulesDir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));

      expect(files, isNotEmpty);

      for (final file in files) {
        final lineCount = file.readAsLinesSync().length;
        if (lineCount > maxLoc) {
          violations.add('${file.path}: $lineCount LOC');
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'MCP module files exceeding $maxLoc LOC:\n${violations.join('\n')}',
      );
    });

    test(
      'Extracted shell, workspace and DJ submodules must not exceed $maxLoc LOC',
      () {
        const extractedDirs = <String>[
          'lib/core/design_system/organisms/studio_desktop_shell',
          'lib/features/navigation/presentation/widgets',
          'lib/features/navigation/presentation/controllers',
          'lib/features/workspaces/presentation/widgets',
          'lib/features/workspaces/presentation/controllers',
          'lib/features/dj_console/presentation/widgets',
          'lib/features/dj_console/presentation/controllers',
          'lib/features/dj_console/presentation/delegates',
        ];

        final violations = <String>[];
        for (final dirPath in extractedDirs) {
          final dir = Directory(dirPath);
          if (!dir.existsSync()) continue;
          for (final entity in dir.listSync(recursive: true)) {
            if (entity is! File || !entity.path.endsWith('.dart')) continue;
            if (entity.path.contains('painter')) continue;
            final lineCount = entity.readAsLinesSync().length;
            if (lineCount > maxLoc) {
              violations.add('${entity.path}: $lineCount LOC');
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason:
              'Extracted files exceeding $maxLoc LOC:\n${violations.join('\n')}',
        );
      },
    );
  });
}
