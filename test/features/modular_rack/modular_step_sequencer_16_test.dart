import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/modular_step_sequencer_16.dart';

void main() {
  group('ModularStepSequencer16 (MODULAR-05)', () {
    test('cycles 16 steps with pitch, gate, velocity, and probability', () {
      final seq = ModularStepSequencer16();
      seq.setStep(
        0,
        const SequencerStep(
          enabled: true,
          midiNote: 48,
          gate: 0.5,
          velocity: 0.9,
          probability: 1.0,
        ),
      );
      seq.setStep(
        1,
        const SequencerStep(
          enabled: true,
          midiNote: 55,
          probability: 0.0, // never triggers
        ),
      );
      seq.setStep(2, const SequencerStep(enabled: false, midiNote: 60));

      final s0 = seq.advanceStep();
      expect(s0, isNotNull);
      expect(s0!.midiNote, 48);
      expect(s0.gate, 0.5);
      expect(s0.velocity, 0.9);

      expect(seq.advanceStep(), isNull); // probability 0.0
      expect(seq.advanceStep(), isNull); // disabled

      for (int i = 3; i < 16; i++) {
        seq.advanceStep();
      }
      expect(seq.currentStepIndex, 0); // wrapped cleanly at 16
    });
  });
}
