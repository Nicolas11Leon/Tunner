import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/bpm_synced_lfo_module.dart';

void main() {
  group('BpmSyncedLfoModule (MODULAR-01)', () {
    test('computes exact BPM-synced LFO frequency and bipolar modulation', () {
      final lfo = BpmSyncedLfoModule(
        waveform: LfoWaveform.sine,
        division: LfoSyncDivision.eighth,
        bpm: 120.0,
        depth: 0.5,
      );

      // At 120 BPM (2 beats/sec) and 1/8 note (2 cycles/beat) => 4.0 Hz
      expect(lfo.frequencyHz, closeTo(4.0, 1e-6));

      // Quarter cycle (dt = 1/16 s = 0.0625 s) => phase 0.25 => sin(pi/2) * 0.5 = +0.5
      final peak = lfo.step(0.0625);
      expect(peak, closeTo(0.5, 1e-6));

      // Half cycle more (dt = 0.125 s) => phase 0.75 => -0.5
      final trough = lfo.step(0.125);
      expect(trough, closeTo(-0.5, 1e-6));
    });

    test(
      'supports triangle, sawtooth, square, and sampleAndHold waveforms',
      () {
        final lfo = BpmSyncedLfoModule(
          waveform: LfoWaveform.square,
          depth: 1.0,
        );
        expect(lfo.evaluateAtPhase(0.25), 1.0);
        expect(lfo.evaluateAtPhase(0.75), -1.0);

        lfo.waveform = LfoWaveform.sawtooth;
        expect(lfo.evaluateAtPhase(0.0), closeTo(-1.0, 1e-6));
        expect(lfo.evaluateAtPhase(0.5), closeTo(0.0, 1e-6));

        lfo.waveform = LfoWaveform.sampleAndHold;
        final firstHold = lfo.step(0.6); // wraps past 1.0 -> updates hold
        expect(firstHold, inInclusiveRange(-1.0, 1.0));
      },
    );
  });
}
