import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'A2-US-8.3 Domain Purity: no file under lib/**/domain/ imports dart:isolate, package:crypto, or package:pdf',
    () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (!normalized.contains('/domain/')) continue;

        final lines = entity.readAsLinesSync();
        for (int i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.startsWith('import ')) {
            if (line.contains('dart:isolate') ||
                line.contains('package:crypto') ||
                line.contains('package:pdf')) {
              violations.add('$normalized:${i + 1}: $line');
            }
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Violaciones de pureza de dominio (isolate/crypto/pdf): $violations',
      );
    },
  );
}
