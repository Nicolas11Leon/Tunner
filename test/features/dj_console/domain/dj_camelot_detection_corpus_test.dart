import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/features/dj_console/domain/dj_harmonic_camelot_engine.dart';

/// Synthesizes a deterministic electronic track segment:
/// - Sub-bass root in octave 1..2 (with 2nd harmonic)
/// - Harmonic-rich chord progression (i - bVI - bVII - i for minor,
///   I - V - vi - IV for major) across octaves 3..4.
Float32List _synthesizeElectronicCorpusTrack({
  required int rootPitchClass,
  required bool isMinor,
  int sampleRate = 22050,
  double durationSeconds = 4.0,
  double a4Hz = 440.0,
}) {
  final int totalSamples = (sampleRate * durationSeconds).round();
  final samples = Float32List(totalSamples);
  final int chordLen = totalSamples ~/ 4;

  // Semitone intervals for 4-bar progressions:
  // Minor: i (0,3,7), bVI (8,0,3), bVII (10,2,5), i (0,3,7)
  // Major: I (0,4,7), V (7,11,2), vi (9,0,4), IV (5,9,0)
  final List<List<int>> chords = isMinor
      ? const [
          [0, 3, 7],
          [8, 12, 15],
          [10, 14, 17],
          [0, 3, 7],
        ]
      : const [
          [0, 4, 7],
          [7, 11, 14],
          [9, 12, 16],
          [5, 9, 12],
        ];
  final List<int> bassRoots = isMinor
      ? const [0, 8, 10, 0]
      : const [0, 7, 9, 5];

  for (int i = 0; i < totalSamples; i++) {
    final int bar = (i ~/ chordLen).clamp(0, 3);
    final double t = i / sampleRate;
    double value = 0.0;

    // Sub-bass root in octave 1 (MIDI 24 + root) with 2nd harmonic
    final int bassMidi = 24 + rootPitchClass + bassRoots[bar];
    final double bassFreq = PitchConverter.midiToFrequency(bassMidi, a4: a4Hz);
    value += 0.42 * math.sin(2.0 * math.pi * bassFreq * t);
    value += 0.14 * math.sin(2.0 * math.pi * (bassFreq * 2.0) * t);

    // Saw-like pad triad in octave 3..4 (fundamental + 2nd + 3rd harmonics)
    for (final interval in chords[bar]) {
      final int midi = 48 + rootPitchClass + interval;
      final double f = PitchConverter.midiToFrequency(midi, a4: a4Hz);
      value +=
          0.12 *
          (math.sin(2.0 * math.pi * f * t) +
              0.45 * math.sin(2.0 * math.pi * (f * 2.0) * t) +
              0.22 * math.sin(2.0 * math.pi * (f * 3.0) * t));
    }

    samples[i] = value.clamp(-1.0, 1.0);
  }

  return samples;
}

/// Synthesizes a deterministic acoustic ensemble progression with rich
/// overtones (fundamental + 2nd, 3rd, 4th, 5th harmonics) and no sub-bass.
Float32List _synthesizeAcousticCorpusTrack({
  required int rootPitchClass,
  required bool isMinor,
  int sampleRate = 22050,
  double durationSeconds = 4.0,
  double a4Hz = 440.0,
}) {
  final int totalSamples = (sampleRate * durationSeconds).round();
  final samples = Float32List(totalSamples);
  final int chordLen = totalSamples ~/ 4;

  // Classical/acoustic progressions:
  // Minor: i - iv - V - i
  // Major: I - IV - V - I
  final List<List<int>> chords = isMinor
      ? const [
          [0, 3, 7],
          [5, 8, 12],
          [7, 11, 14],
          [0, 3, 7],
        ]
      : const [
          [0, 4, 7],
          [5, 9, 12],
          [7, 11, 14],
          [0, 4, 7],
        ];

  for (int i = 0; i < totalSamples; i++) {
    final int bar = (i ~/ chordLen).clamp(0, 3);
    final double t = i / sampleRate;
    double value = 0.0;

    // Acoustic piano/guitar voicing across octaves 3 and 4
    for (final interval in chords[bar]) {
      final int midi = 48 + rootPitchClass + interval;
      final double f = PitchConverter.midiToFrequency(midi, a4: a4Hz);
      value +=
          0.14 *
          (math.sin(2.0 * math.pi * f * t) +
              0.50 * math.sin(2.0 * math.pi * (f * 2.0) * t) +
              0.30 * math.sin(2.0 * math.pi * (f * 3.0) * t) +
              0.15 * math.sin(2.0 * math.pi * (f * 4.0) * t) +
              0.08 * math.sin(2.0 * math.pi * (f * 5.0) * t));
    }

    samples[i] = value.clamp(-1.0, 1.0);
  }

  return samples;
}

void main() {
  group('Camelot 24-key Electronic & Acoustic Corpus Accuracy', () {
    test('detects all 24 Camelot keys accurately in electronic profile', () {
      int correct = 0;
      final failures = <String>[];

      for (final expected in DjHarmonicCamelotEngine.wheel) {
        final samples = _synthesizeElectronicCorpusTrack(
          rootPitchClass: expected.rootPitchClass,
          isMinor: expected.isMinor,
        );
        final estimate =
            DjHarmonicCamelotEngine.estimateCamelotKeyWithConfidence(
              samples,
              sampleRate: 22050,
              profile: CamelotDetectionProfile.electronic,
            );

        if (estimate != null && estimate.key.code == expected.code) {
          correct++;
          expect(estimate.confidence, greaterThanOrEqualTo(0.50));
        } else {
          failures.add(
            'Expected ${expected.code} (${expected.musicalName}), '
            'got ${estimate?.key.code}',
          );
        }
      }

      expect(
        correct,
        equals(24),
        reason: 'Electronic corpus failures: ${failures.join('; ')}',
      );
    });

    test('detects all 24 Camelot keys accurately in acoustic profile', () {
      int correct = 0;
      final failures = <String>[];

      for (final expected in DjHarmonicCamelotEngine.wheel) {
        final samples = _synthesizeAcousticCorpusTrack(
          rootPitchClass: expected.rootPitchClass,
          isMinor: expected.isMinor,
        );
        final estimate =
            DjHarmonicCamelotEngine.estimateCamelotKeyWithConfidence(
              samples,
              sampleRate: 22050,
              profile: CamelotDetectionProfile.acoustic,
            );

        if (estimate != null && estimate.key.code == expected.code) {
          correct++;
          expect(estimate.confidence, greaterThanOrEqualTo(0.50));
        } else {
          failures.add(
            'Expected ${expected.code} (${expected.musicalName}), '
            'got ${estimate?.key.code}',
          );
        }
      }

      expect(
        correct,
        equals(24),
        reason: 'Acoustic corpus failures: ${failures.join('; ')}',
      );
    });

    test('balanced profile detects representative major and minor keys', () {
      for (final code in const ['8A', '8B', '4A', '10B', '1A', '12B']) {
        final expected = DjHarmonicCamelotEngine.findByCode(code);
        final electronicSamples = _synthesizeElectronicCorpusTrack(
          rootPitchClass: expected.rootPitchClass,
          isMinor: expected.isMinor,
        );
        final acousticSamples = _synthesizeAcousticCorpusTrack(
          rootPitchClass: expected.rootPitchClass,
          isMinor: expected.isMinor,
        );

        expect(
          DjHarmonicCamelotEngine.estimateCamelotKeyOrNull(
            electronicSamples,
            sampleRate: 22050,
            profile: CamelotDetectionProfile.balanced,
          )?.code,
          equals(code),
        );
        expect(
          DjHarmonicCamelotEngine.estimateCamelotKeyOrNull(
            acousticSamples,
            sampleRate: 22050,
            profile: CamelotDetectionProfile.balanced,
          )?.code,
          equals(code),
        );
      }
    });
  });

  group('Tuning Deviation Tolerance, Silence & Confidence', () {
    test('tolerates A432 (-31.8 cents) and A448 (+31.2 cents) detuning', () {
      // A minor (8A) at A432
      final flatSamples = _synthesizeAcousticCorpusTrack(
        rootPitchClass: 9,
        isMinor: true,
        a4Hz: 432.0,
      );
      final flatEstimate =
          DjHarmonicCamelotEngine.estimateCamelotKeyWithConfidence(
            flatSamples,
            sampleRate: 22050,
            profile: CamelotDetectionProfile.acoustic,
          );
      expect(flatEstimate, isNotNull);
      expect(flatEstimate!.key.code, equals('8A'));
      expect(flatEstimate.estimatedTuningCents, lessThan(0.0));

      // D major (10B) at A448
      final sharpSamples = _synthesizeElectronicCorpusTrack(
        rootPitchClass: 2,
        isMinor: false,
        a4Hz: 448.0,
      );
      final sharpEstimate =
          DjHarmonicCamelotEngine.estimateCamelotKeyWithConfidence(
            sharpSamples,
            sampleRate: 22050,
            profile: CamelotDetectionProfile.electronic,
          );
      expect(sharpEstimate, isNotNull);
      expect(sharpEstimate!.key.code, equals('10B'));
      expect(sharpEstimate.estimatedTuningCents, greaterThan(0.0));
    });

    test('returns null for empty or silent buffers below -80 dBFS', () {
      expect(
        DjHarmonicCamelotEngine.estimateCamelotKeyOrNull(Float32List(0)),
        isNull,
      );
      expect(
        DjHarmonicCamelotEngine.estimateCamelotKeyWithConfidence(
          Float32List(22050),
        ),
        isNull,
      );
    });

    test('skips silent intro on 5-second track and detects key from body', () {
      const sampleRate = 22050;
      final body = _synthesizeElectronicCorpusTrack(
        rootPitchClass: 5, // Fm = 4A
        isMinor: true,
        sampleRate: sampleRate,
        durationSeconds: 3.5,
      );
      final fullTrack = Float32List(sampleRate * 5);
      final offset = (sampleRate * 1.5).round();
      fullTrack.setRange(offset, offset + body.length, body);

      final estimate = DjHarmonicCamelotEngine.estimateCamelotKeyWithConfidence(
        fullTrack,
        sampleRate: sampleRate,
        profile: CamelotDetectionProfile.electronic,
      );
      expect(estimate, isNotNull);
      expect(estimate!.key.code, equals('4A'));
      expect(estimate.chromagram.length, equals(12));
    });
  });
}
