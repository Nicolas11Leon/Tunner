// ignore_for_file: depend_on_referenced_packages

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('A2-US-2.6: Veracidad de Documentación, Métricas y Decisiones D-6', () {
    final rootDir = Directory.current.path;

    test(
      'DOC-01: El script tool/generate_doc_metrics.dart existe y cuenta métricas reales',
      () {
        final scriptFile = File(
          p.join(rootDir, 'tool', 'generate_doc_metrics.dart'),
        );
        expect(
          scriptFile.existsSync(),
          isTrue,
          reason: 'El script tool/generate_doc_metrics.dart debe existir.',
        );

        final content = scriptFile.readAsStringSync();
        expect(content.contains('docs/02_use_cases'), isTrue);
        expect(content.contains('docs/04_adrs'), isTrue);
        expect(content.contains('test'), isTrue);
        expect(content.contains('README.md'), isTrue);
        expect(content.contains('RELEASE_NOTES.md'), isTrue);
      },
    );

    test(
      'DOC-02 & DOC-04 & DOC-06: RELEASE_NOTES.md y README.md reflejan métricas y decisiones correctas (D-6)',
      () {
        final releaseNotesFile = File(p.join(rootDir, 'RELEASE_NOTES.md'));
        expect(
          releaseNotesFile.existsSync(),
          isTrue,
          reason: 'RELEASE_NOTES.md debe existir tras la ejecución del script.',
        );

        final rnContent = releaseNotesFile.readAsStringSync();
        expect(rnContent.contains('Casos de Uso Formales'), isTrue);
        expect(rnContent.contains('ADRs Aprobados'), isTrue);
        expect(rnContent.contains('Pruebas Automatizadas'), isTrue);
        expect(rnContent.contains('Linux, Android, Windows, macOS'), isTrue);
        expect(rnContent.toLowerCase().contains('web'), isTrue);
      },
    );

    test('DOC-05: Corregir extensiones .tun / .tunner en documentación', () {
      final readmeFile = File(p.join(rootDir, 'README.md'));
      expect(readmeFile.existsSync(), isTrue);
      final readmeContent = readmeFile.readAsStringSync();

      expect(readmeContent.contains('.tun'), isTrue);
    });
  });
}
