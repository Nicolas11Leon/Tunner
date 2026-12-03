import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/vocal_autotune/domain/td_psola_pitch_shifter.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';

void main() {
  group('A2-US-7.5 TD-PSOLA No Subharmonics & Fractional Pitch Marks Tests', () {
    const shifter = TdPsolaPitchShifter();
    const mpm = McleodPitchMethod();
    const sampleRate = 44100;
    const len = 4096;

    for (final baseHz in [220.0, 440.0]) {
      for (final semitones in [-3, -2, -1, 1, 2, 3]) {
        test(
          'Shift $baseHz Hz by $semitones semitones is within ±10 cents and has no subharmonic peak in 87-117 Hz',
          () {
            final targetHz = baseHz * math.pow(2.0, semitones / 12.0);
            final shiftRatio = targetHz / baseHz;

            // Generate pure sine wave
            final sine = Float64List(len);
            for (int i = 0; i < len; i++) {
              sine[i] =
                  0.8 * math.sin(2.0 * math.pi * baseHz * (i / sampleRate));
            }

            // Shift pitch with preserveFormants: false
            final shifted = shifter.shiftPitch(
              inputSamples: sine,
              pitchShiftRatio: shiftRatio,
              detectedPitchHz: baseHz,
              sampleRate: sampleRate,
              preserveFormants: false,
              leadVocalMix: 1.0,
            );

            expect(shifted.length, equals(len));
            for (final s in shifted) {
              expect(s, inInclusiveRange(-1.0, 1.0));
            }

            // Reanalyze pitch with MPM on steady-state window of shifted audio
            final steadyWindow = Float64List.sublistView(shifted, 1024, 3072);
            final detection = mpm.estimatePitch(
              steadyWindow,
              sampleRate: sampleRate,
            );

            expect(
              detection.pitched,
              isTrue,
              reason:
                  'Shifted audio at $baseHz Hz ($semitones st) should be detected as pitched',
            );

            // Calculate error in cents
            final detectedHz = detection.pitchHz;
            final centsError =
                1200.0 * (math.log(detectedHz / targetHz) / math.ln2);
            expect(
              centsError.abs(),
              lessThanOrEqualTo(10.0),
              reason:
                  'Pitch error ($centsError cents) must be within ±10 cents of target $targetHz Hz (detected $detectedHz Hz)',
            );

            // Check subharmonic energy in 87-117 Hz band via DFT
            double subharmonicEnergy = 0.0;
            double fundamentalEnergy = 0.0;

            const nDft = 2048;
            final dftWindow = Float64List.sublistView(
              steadyWindow,
              0,
              math.min(nDft, steadyWindow.length),
            );
            final windowSize = dftWindow.length;

            for (int k = 0; k < windowSize ~/ 2; k++) {
              double real = 0.0;
              double imag = 0.0;
              final freqHz = k * sampleRate / windowSize;

              for (int n = 0; n < windowSize; n++) {
                final angle = 2.0 * math.pi * k * n / windowSize;
                final w =
                    0.5 * (1.0 - math.cos(2.0 * math.pi * n / windowSize));
                final sample = dftWindow[n] * w;
                real += sample * math.cos(angle);
                imag -= sample * math.sin(angle);
              }

              final magSq = real * real + imag * imag;

              if (freqHz >= 87.0 && freqHz <= 117.0) {
                subharmonicEnergy += magSq;
              }
              if ((freqHz - targetHz).abs() <= 5.0) {
                fundamentalEnergy += magSq;
              }
            }

            if (fundamentalEnergy > 1e-6) {
              final subharmonicRatio = math.sqrt(
                subharmonicEnergy / fundamentalEnergy,
              );
              expect(
                subharmonicRatio,
                lessThan(0.20),
                reason:
                    'Spurious subharmonic energy in 87-117 Hz ($subharmonicRatio relative to fundamental) must be minimal (< 20%)',
              );
            }
          },
        );
      }
    }
  });
}
