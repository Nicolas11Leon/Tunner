import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/transcription/domain/unified_transcription_pipeline.dart';
import 'corpus/acoustic_validation_corpus.dart';

const _onsetToleranceMs = 65;

typedef _CaseMetrics = ({
  int truePositives,
  int falsePositives,
  int falseNegatives,
  int expectedPitches,
  int accuratePitches,
});

void main() {
  group('Acoustic corpus metric matching', () {
    test('counts an inserted onset without shifting pitch comparisons', () {
      final metrics = _evaluateCase(
        expectedOnsetsMs: [0, 500, 1000],
        expectedFrequenciesHz: [220, 330, 440],
        detectedOnsetsMs: [0, 250, 500, 1000],
        detectedFrequenciesHz: [220, 880, 330, 440],
      );

      expect(metrics.truePositives, 3);
      expect(metrics.falsePositives, 1);
      expect(metrics.falseNegatives, 0);
      expect(metrics.expectedPitches, 3);
      expect(metrics.accuratePitches, 3);
    });

    test(
      'counts an omitted onset as a miss and keeps remaining pitches aligned',
      () {
        final metrics = _evaluateCase(
          expectedOnsetsMs: [0, 500, 1000],
          expectedFrequenciesHz: [220, 330, 440],
          detectedOnsetsMs: [0, 1000],
          detectedFrequenciesHz: [220, 440],
        );

        expect(metrics.truePositives, 2);
        expect(metrics.falsePositives, 0);
        expect(metrics.falseNegatives, 1);
        expect(metrics.expectedPitches, 3);
        expect(metrics.accuratePitches, 2);
      },
    );
  });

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

          // Solo segmentos con nota, excluyendo silencios.
          final pitchedSegments = result.segments
              .where((s) => s.isPitched)
              .toList(growable: false);
          final metrics = _evaluateCase(
            expectedOnsetsMs: testCase.expectedOnsetsMs,
            expectedFrequenciesHz: testCase.expectedFrequenciesHz,
            detectedOnsetsMs: [
              for (final segment in pitchedSegments) segment.startMs,
            ],
            detectedFrequenciesHz: [
              for (final segment in pitchedSegments) segment.pitchHz,
            ],
          );

          totalTruePositives += metrics.truePositives;
          totalFalsePositives += metrics.falsePositives;
          totalFalseNegatives += metrics.falseNegatives;
          totalExpectedPitches += metrics.expectedPitches;
          totalAccuratePitches += metrics.accuratePitches;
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

_CaseMetrics _evaluateCase({
  required List<int> expectedOnsetsMs,
  required List<double> expectedFrequenciesHz,
  required List<int> detectedOnsetsMs,
  required List<double> detectedFrequenciesHz,
}) {
  assert(expectedOnsetsMs.length == expectedFrequenciesHz.length);
  assert(detectedOnsetsMs.length == detectedFrequenciesHz.length);

  final matchedDetections = List<bool>.filled(detectedOnsetsMs.length, false);
  int truePositives = 0;
  int falseNegatives = 0;
  int accuratePitches = 0;

  for (int i = 0; i < expectedOnsetsMs.length; i++) {
    int matchedIndex = -1;
    for (int j = 0; j < detectedOnsetsMs.length; j++) {
      if (!matchedDetections[j] &&
          (detectedOnsetsMs[j] - expectedOnsetsMs[i]).abs() <=
              _onsetToleranceMs) {
        matchedIndex = j;
        matchedDetections[j] = true;
        break;
      }
    }

    if (matchedIndex < 0) {
      falseNegatives++;
      continue;
    }

    truePositives++;
    final expectedHz = expectedFrequenciesHz[i];
    final detectedHz = detectedFrequenciesHz[matchedIndex];
    if (expectedHz > 0 && detectedHz > 0) {
      final centsDiff = (1200.0 * log2(detectedHz / expectedHz)).abs();
      if (centsDiff <= 50.0) accuratePitches++;
    }
  }

  final falsePositives = matchedDetections.where((matched) => !matched).length;
  return (
    truePositives: truePositives,
    falsePositives: falsePositives,
    falseNegatives: falseNegatives,
    expectedPitches: expectedFrequenciesHz.length,
    accuratePitches: accuratePitches,
  );
}

double log2(double x) => math.log(x) / math.ln2;
