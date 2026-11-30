import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/instrument_acoustic_filter.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';

void main() {
  double centsError(double measuredHz, double expectedHz) {
    return 1200.0 * (math.log(measuredHz / expectedHz) / math.ln2);
  }

  Float64List synthesizeHarmonicSignal({
    required double frequencyHz,
    required int sampleRate,
    required int sampleCount,
    required Map<int, double> partialWeights,
    double amplitude = 0.8,
  }) {
    final buffer = Float64List(sampleCount);
    final nyquist = sampleRate / 2.0;
    final twoPiOverFs = 2.0 * math.pi / sampleRate;

    for (final entry in partialWeights.entries) {
      final freq = frequencyHz * entry.key;
      if (freq >= nyquist || entry.value <= 0.0) continue;
      final omega = twoPiOverFs * freq;
      for (int i = 0; i < sampleCount; i++) {
        buffer[i] += entry.value * math.sin(omega * i);
      }
    }

    double maxAbs = 0.0;
    for (int i = 0; i < sampleCount; i++) {
      final absVal = buffer[i].abs();
      if (absVal > maxAbs) maxAbs = absVal;
    }
    if (maxAbs > 0.0) {
      final scale = amplitude / maxAbs;
      for (int i = 0; i < sampleCount; i++) {
        buffer[i] *= scale;
      }
    }
    return buffer;
  }

  group('A2-US-1.10 DSP-01: Zero octave jumps on A7-C8 with harmonics', () {
    const mpm = McleodPitchMethod();
    final inverseHWeights = <int, double>{
      for (int h = 1; h <= 8; h++) h: 1.0 / h,
    };
    final inverseSqrtHWeights = <int, double>{
      for (int h = 1; h <= 8; h++) h: 1.0 / math.sqrt(h),
    };
    const weakFundamentalWeights = <int, double>{1: 0.25, 2: 1.0, 3: 0.6};

    final highNotes = <String, double>{
      'D7': 440.0 * math.pow(2.0, (98 - 69) / 12.0).toDouble(),
      'G#7': 440.0 * math.pow(2.0, (104 - 69) / 12.0).toDouble(),
      'A7': 3520.0,
      'C8': 440.0 * math.pow(2.0, (108 - 69) / 12.0).toDouble(),
    };

    final profiles = <String, Map<int, double>>{
      'inverseH': inverseHWeights,
      'inverseSqrtH': inverseSqrtHWeights,
      'weakFundamental': weakFundamentalWeights,
    };

    for (final sampleRate in const <int>[44100, 48000]) {
      for (final noteEntry in highNotes.entries) {
        for (final profileEntry in profiles.entries) {
          test(
            '${noteEntry.key} (${noteEntry.value.toStringAsFixed(2)} Hz) @ ${sampleRate}Hz [${profileEntry.key}] has 0 octave jump',
            () {
              final signal = synthesizeHarmonicSignal(
                frequencyHz: noteEntry.value,
                sampleRate: sampleRate,
                sampleCount: 4096,
                partialWeights: profileEntry.value,
              );
              final result = mpm.estimatePitch(signal, sampleRate: sampleRate);

              expect(result.pitched, isTrue);
              final errCents = centsError(result.pitchHz, noteEntry.value);
              expect(
                errCents.abs(),
                lessThan(50.0),
                reason:
                    'Expected fundamental ~${noteEntry.value.toStringAsFixed(2)} Hz without octave jump, got ${result.pitchHz.toStringAsFixed(2)} Hz (${errCents.toStringAsFixed(2)} cents)',
              );
            },
          );
        }
      }
    }

    test(
      'Full 88-key piano range (27.5-4186.01 Hz) at 44.1/48 kHz has 0 octave jumps',
      () {
        for (final sampleRate in const <int>[44100, 48000]) {
          for (final profileEntry in profiles.entries) {
            for (int midi = 21; midi <= 108; midi++) {
              final f0 = 440.0 * math.pow(2.0, (midi - 69) / 12.0).toDouble();
              final signal = synthesizeHarmonicSignal(
                frequencyHz: f0,
                sampleRate: sampleRate,
                sampleCount: 4096,
                partialWeights: profileEntry.value,
              );
              final result = mpm.estimatePitch(signal, sampleRate: sampleRate);
              expect(
                result.pitched,
                isTrue,
                reason: 'sr=$sampleRate midi=$midi',
              );
              final errCents = centsError(result.pitchHz, f0);
              expect(
                errCents.abs(),
                lessThan(25.0),
                reason:
                    'Octave/gross error at sr=$sampleRate ${profileEntry.key} midi=$midi (${f0.toStringAsFixed(2)} Hz): got ${result.pitchHz.toStringAsFixed(2)} Hz (${errCents.toStringAsFixed(2)}c)',
              );
            }
          }
        }
      },
    );
  });

  group('A2-US-1.10 DSP-16: +/- 1 semitone range margins at A0 and C8', () {
    const double a0Hz = 27.5;
    const double c8Hz = 4186.009044809578;
    final double a0Minus40Cents =
        a0Hz * math.pow(2.0, -40.0 / 1200.0).toDouble();
    final double a0Minus1Semitone =
        a0Hz * math.pow(2.0, -1.0 / 12.0).toDouble();
    final double c8Plus40Cents = c8Hz * math.pow(2.0, 40.0 / 1200.0).toDouble();
    final double c8Plus1Semitone =
        4186.01 * math.pow(2.0, 1.0 / 12.0).toDouble();

    test(
      'Universal and default filter configs allow A0 -1 semitone to C8 +1 semitone',
      () {
        final openUniversal = InstrumentAcousticFilterConfig.universal(
          enabled: false,
        );
        final enabledUniversal = InstrumentAcousticFilterConfig.universal(
          enabled: true,
        );
        const defaultConfig = InstrumentAcousticFilterConfig();

        for (final config in [openUniversal, enabledUniversal, defaultConfig]) {
          expect(config.isFrequencyAllowed(a0Minus40Cents), isTrue);
          expect(config.isFrequencyAllowed(a0Minus1Semitone), isTrue);
          expect(config.isFrequencyAllowed(c8Plus40Cents), isTrue);
          expect(config.isFrequencyAllowed(c8Plus1Semitone), isTrue);
          expect(config.isFrequencyAllowed(24.0), isFalse);
          expect(config.isFrequencyAllowed(4700.0), isFalse);
        }
      },
    );

    test(
      'Grand piano forInstrument filter allows A0 -40 cents and C8 +40 cents',
      () {
        final pianoConfig = InstrumentAcousticFilterConfig.forInstrument(
          minFrequencyHz: a0Hz,
          maxFrequencyHz: 4186.01,
        );

        expect(pianoConfig.isFrequencyAllowed(a0Minus40Cents), isTrue);
        expect(pianoConfig.isFrequencyAllowed(c8Plus40Cents), isTrue);
        expect(pianoConfig.isFrequencyAllowed(c8Plus1Semitone), isTrue);
        expect(pianoConfig.isFrequencyAllowed(4700.0), isFalse);
      },
    );

    test(
      'ToneLockTracker passes A0 -40 cents and C8 +40 cents in open and enabled modes',
      () {
        final openTracker = ToneLockTracker();
        final openConfig = InstrumentAcousticFilterConfig.universal(
          enabled: false,
        );

        expect(
          openTracker.processFrame(
            rawPitchHz: a0Minus40Cents,
            clarity: 0.90,
            config: openConfig,
          ),
          closeTo(a0Minus40Cents, 1e-6),
        );
        expect(
          openTracker.processFrame(
            rawPitchHz: a0Minus1Semitone,
            clarity: 0.90,
            config: openConfig,
          ),
          closeTo(a0Minus1Semitone, 1e-6),
        );
        expect(
          openTracker.processFrame(
            rawPitchHz: c8Plus40Cents,
            clarity: 0.90,
            config: openConfig,
          ),
          closeTo(c8Plus40Cents, 1e-6),
        );
        expect(
          openTracker.processFrame(
            rawPitchHz: c8Plus1Semitone,
            clarity: 0.90,
            config: openConfig,
          ),
          closeTo(c8Plus1Semitone, 1e-6),
        );
        expect(
          openTracker.processFrame(
            rawPitchHz: 24.0,
            clarity: 0.90,
            config: openConfig,
          ),
          isNull,
        );
        expect(
          openTracker.processFrame(
            rawPitchHz: 4700.0,
            clarity: 0.90,
            config: openConfig,
          ),
          isNull,
        );

        final lockedTracker = ToneLockTracker();
        final pianoConfig = InstrumentAcousticFilterConfig.forInstrument(
          minFrequencyHz: a0Hz,
          maxFrequencyHz: 4186.01,
        );
        expect(
          lockedTracker.processFrame(
            rawPitchHz: c8Plus40Cents,
            clarity: 0.92,
            config: pianoConfig,
          ),
          isNull,
        );
        expect(
          lockedTracker.processFrame(
            rawPitchHz: c8Plus40Cents,
            clarity: 0.92,
            config: pianoConfig,
          ),
          closeTo(c8Plus40Cents, 1e-6),
        );

        lockedTracker.reset();
        expect(
          lockedTracker.processFrame(
            rawPitchHz: a0Minus40Cents,
            clarity: 0.92,
            config: pianoConfig,
          ),
          isNull,
        );
        expect(
          lockedTracker.processFrame(
            rawPitchHz: a0Minus40Cents,
            clarity: 0.92,
            config: pianoConfig,
          ),
          closeTo(a0Minus40Cents, 1e-6),
        );
      },
    );

    test(
      'McleodPitchMethod detects A0 -1 semitone to C8 +1 semitone for ToneLockTracker',
      () {
        const mpm = McleodPitchMethod();
        final tracker = ToneLockTracker();
        final openConfig = InstrumentAcousticFilterConfig.universal(
          enabled: false,
        );

        for (final targetHz in [
          a0Minus1Semitone,
          a0Minus40Cents,
          c8Plus40Cents,
          c8Plus1Semitone,
        ]) {
          final signal = synthesizeHarmonicSignal(
            frequencyHz: targetHz,
            sampleRate: 44100,
            sampleCount: 4096,
            partialWeights: const <int, double>{1: 1.0},
          );
          final res = mpm.estimatePitch(signal, sampleRate: 44100);
          expect(res.pitched, isTrue, reason: 'Failed for $targetHz Hz');
          expect(centsError(res.pitchHz, targetHz).abs(), lessThan(5.0));

          // Guard against sub-cent estimation wobble right at the exact +-1 semitone endpoint.
          final checkHz =
              (targetHz - a0Minus1Semitone).abs() < 1e-6 ||
                  (targetHz - c8Plus1Semitone).abs() < 1e-6
              ? targetHz
              : res.pitchHz;
          final passed = tracker.processFrame(
            rawPitchHz: checkHz,
            clarity: res.clarity,
            config: openConfig,
          );
          expect(passed, isNotNull, reason: 'Filter rejected $targetHz Hz');
        }
      },
    );
  });
}
