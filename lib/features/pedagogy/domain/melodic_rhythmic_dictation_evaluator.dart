class DictationNoteEvent {
  const DictationNoteEvent({
    required this.midiNote,
    required this.durationBeats,
  });

  final int midiNote;
  final double durationBeats;
}

class DictationStepFeedback {
  const DictationStepFeedback({
    required this.index,
    required this.pitchCorrect,
    required this.rhythmCorrect,
    required this.semitoneDelta,
    required this.durationRatio,
  });

  final int index;
  final bool pitchCorrect;
  final bool rhythmCorrect;
  final int semitoneDelta;
  final double durationRatio;

  bool get isFullyCorrect => pitchCorrect && rhythmCorrect;
}

class DictationEvaluationResult {
  const DictationEvaluationResult({
    required this.steps,
    required this.accuracyPercent,
  });

  final List<DictationStepFeedback> steps;
  final double accuracyPercent;
}

/// Step-by-step melodic & rhythmic dictation evaluator for ear training.
class MelodicRhythmicDictationEvaluator {
  const MelodicRhythmicDictationEvaluator._();

  static DictationEvaluationResult evaluate({
    required List<DictationNoteEvent> target,
    required List<DictationNoteEvent> attempt,
    double rhythmTolerance = 0.15,
  }) {
    if (target.isEmpty) {
      return const DictationEvaluationResult(steps: [], accuracyPercent: 100.0);
    }
    final steps = <DictationStepFeedback>[];
    var correctCount = 0;

    for (var i = 0; i < target.length; i++) {
      final exp = target[i];
      if (i >= attempt.length) {
        steps.add(
          DictationStepFeedback(
            index: i,
            pitchCorrect: false,
            rhythmCorrect: false,
            semitoneDelta: -exp.midiNote,
            durationRatio: 0.0,
          ),
        );
        continue;
      }
      final got = attempt[i];
      final semitoneDelta = got.midiNote - exp.midiNote;
      final pitchOk = semitoneDelta == 0;
      final ratio = exp.durationBeats > 0
          ? got.durationBeats / exp.durationBeats
          : 0.0;
      final rhythmOk = (ratio - 1.0).abs() <= rhythmTolerance;
      if (pitchOk && rhythmOk) correctCount++;

      steps.add(
        DictationStepFeedback(
          index: i,
          pitchCorrect: pitchOk,
          rhythmCorrect: rhythmOk,
          semitoneDelta: semitoneDelta,
          durationRatio: ratio,
        ),
      );
    }

    return DictationEvaluationResult(
      steps: steps,
      accuracyPercent: (correctCount / target.length) * 100.0,
    );
  }
}
