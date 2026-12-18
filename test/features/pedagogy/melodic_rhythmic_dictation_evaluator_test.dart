import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/melodic_rhythmic_dictation_evaluator.dart';

void main() {
  test(
    'MelodicRhythmicDictationEvaluator scores pitch and rhythm step-by-step',
    () {
      const target = [
        DictationNoteEvent(midiNote: 60, durationBeats: 1.0),
        DictationNoteEvent(midiNote: 64, durationBeats: 0.5),
      ];
      const attempt = [
        DictationNoteEvent(midiNote: 60, durationBeats: 1.0),
        DictationNoteEvent(midiNote: 63, durationBeats: 0.5),
      ];

      final res = MelodicRhythmicDictationEvaluator.evaluate(
        target: target,
        attempt: attempt,
      );
      expect(res.steps.length, 2);
      expect(res.steps[0].isFullyCorrect, isTrue);
      expect(res.steps[1].pitchCorrect, isFalse);
      expect(res.steps[1].semitoneDelta, -1);
      expect(res.steps[1].rhythmCorrect, isTrue);
      expect(res.accuracyPercent, closeTo(50.0, 1e-6));
    },
  );
}
