import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('A2-US-8.7 Repository Hygiene and Spikes Verification', () {
    test('Unique AGENTS.md exists in repository root and nowhere else', () {
      final rootAgents = File('AGENTS.md');
      expect(
        rootAgents.existsSync(),
        isTrue,
        reason: 'AGENTS.md must exist in root',
      );

      final duplicateAgents = Directory('.')
          .listSync(recursive: true)
          .where(
            (entity) =>
                entity is File &&
                entity.path.endsWith('AGENTS.md') &&
                entity.path != './AGENTS.md',
          );

      expect(
        duplicateAgents,
        isEmpty,
        reason: 'No duplicate AGENTS.md files allowed in subdirectories',
      );
    });

    test(
      'No residual TUNER/lib directory or orphaned .so files outside build/',
      () {
        final residualTunerLib = Directory('TUNER/lib');
        expect(
          residualTunerLib.existsSync(),
          isFalse,
          reason: 'Residual TUNER/lib must not exist',
        );

        final allFiles = Directory('.').listSync(recursive: true);
        for (var entity in allFiles) {
          if (entity is File && entity.path.endsWith('.so')) {
            final normalized = entity.path.replaceAll('\\', '/');
            final isAllowedLocation =
                normalized.contains('/build/') ||
                normalized.startsWith('build/') ||
                normalized.contains('/.dart_tool/') ||
                normalized.startsWith('.dart_tool/');
            expect(
              isAllowedLocation,
              isTrue,
              reason:
                  'Orphaned .so file found outside build/ or .dart_tool/: $normalized',
            );
          }
        }
      },
    );

    test('All 4 DSP and OMR spikes exist with benchmark results', () {
      final spikeFiles = [
        'docs/spikes/006_td_psola_benchmark.md',
        'docs/spikes/007_vector_omr_benchmark.md',
        'docs/spikes/008_reverb_dsp_benchmark.md',
        'docs/spikes/009_native_engine_benchmark.md',
      ];

      for (var path in spikeFiles) {
        final file = File(path);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Spike document $path must exist',
        );
        final content = file.readAsStringSync();
        expect(
          content.length,
          greaterThan(100),
          reason:
              'Spike document $path must contain benchmark results and analysis',
        );
      }
    });
  });
}
