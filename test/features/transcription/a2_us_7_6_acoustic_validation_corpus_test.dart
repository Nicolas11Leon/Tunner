import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/transcription/domain/unified_transcription_pipeline.dart';
import 'corpus/acoustic_validation_corpus.dart';

void main() {
  group('A2-US-7.6 (#373): Acoustic Validation Corpus & CI Gate (30 Cases)', () {
    test(
      'Executes 30 deterministic cases (20 synthetic + 10 hums) and verifies CI gates (F1 >= 0.90, Pitch >= 95%)',
      () {
        final corpus = AcousticValidationCorpus.generateCorpus();
        expect(corpus.length, equals(30));

        final pipeline = UnifiedTranscriptionPipeline();

        int totalTruePositives = 0;
        int totalFalsePositives = 0;
        int totalFalseNegatives = 0;

        int totalExpectedPitches = 0;
        int totalAccuratePitches = 0;

        for (final testCase in corpus) {
          final result = pipeline.transcribeWavBytes(
            wavBytes: testCase.wavBytes,
            mode: testCase.mode,
          );

          // Extraer onsets detectados (solo segmentos con nota, excluyendo silencios)
          final pitchedSegments = result.segments
              .where((s) => s.isPitched)
              .toList(growable: false);
          final detectedOnsetsMs = <int>[
            for (final seg in pitchedSegments) seg.startMs,
          ];

          // Evaluar onsets con tolerancia de ±65ms
          const toleranceMs = 65;
          final matchedDetected = <bool>[
            for (int i = 0; i < detectedOnsetsMs.length; i++) false,
          ];

          for (final expectedMs in testCase.expectedOnsetsMs) {
            bool matched = false;
            for (int j = 0; j < detectedOnsetsMs.length; j++) {
              if (!matchedDetected[j] &&
                  (detectedOnsetsMs[j] - expectedMs).abs() <= toleranceMs) {
                matchedDetected[j] = true;
                matched = true;
                break;
              }
            }
            if (matched) {
              totalTruePositives++;
            } else {
              totalFalseNegatives++;
            }
          }

          for (int j = 0; j < detectedOnsetsMs.length; j++) {
            if (!matchedDetected[j]) {
              totalFalsePositives++;
            }
          }

          // Evaluar precisión de tono (±50 cents / 1 semitono o frecuencia cercana)
          for (int k = 0; k < testCase.expectedFrequenciesHz.length; k++) {
            totalExpectedPitches++;
            if (k < pitchedSegments.length) {
              final expectedHz = testCase.expectedFrequenciesHz[k];
              final detectedHz = pitchedSegments[k].pitchHz;
              if (expectedHz > 0 && detectedHz > 0) {
                final centsDiff = (1200.0 * (log2(detectedHz / expectedHz)))
                    .abs();
                if (centsDiff <= 50.0) {
                  totalAccuratePitches++;
                }
              }
            }
          }
        }

        final precision = totalTruePositives + totalFalsePositives > 0
            ? totalTruePositives / (totalTruePositives + totalFalsePositives)
            : 0.0;
        final recall = totalTruePositives + totalFalseNegatives > 0
            ? totalTruePositives / (totalTruePositives + totalFalseNegatives)
            : 0.0;
        final onsetF1 = precision + recall > 0
            ? 2.0 * (precision * recall) / (precision + recall)
            : 0.0;

        final pitchAccuracy = totalExpectedPitches > 0
            ? totalAccuratePitches / totalExpectedPitches
            : 0.0;

        // Imprimir métricas objetivas reales en consola para trazabilidad del Spike 005
        // ignore: avoid_print
        print('=== SPIKE 005 ACOUSTIC VALIDATION RESULTS ===');
        // ignore: avoid_print
        print('Total Cases: ${corpus.length}');
        // ignore: avoid_print
        print('Onset Precision: ${(precision * 100).toStringAsFixed(1)}%');
        // ignore: avoid_print
        print('Onset Recall: ${(recall * 100).toStringAsFixed(1)}%');
        // ignore: avoid_print
        print('Onset F1-Score: ${onsetF1.toStringAsFixed(3)} (Target >= 0.90)');
        // ignore: avoid_print
        print(
          'Pitch Accuracy: ${(pitchAccuracy * 100).toStringAsFixed(1)}% (Target >= 95.0%)',
        );
        // ignore: avoid_print
        print('=============================================');

        // CI Gates estrictos solicitados en A2-US-7.6
        expect(
          onsetF1,
          greaterThanOrEqualTo(0.90),
          reason: 'CI Gate F1 failed: onsetF1 $onsetF1 is below 0.90',
        );
        expect(
          pitchAccuracy,
          greaterThanOrEqualTo(0.95),
          reason:
              'CI Gate Pitch Accuracy failed: pitchAccuracy $pitchAccuracy is below 0.95',
        );
      },
    );
  });
}

double log2(double x) => math.log(x) / math.ln2;
