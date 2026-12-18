import 'dart:math' as math;

class ImprovMotifNote {
  const ImprovMotifNote({required this.midiNote, required this.durationBeats});

  final int midiNote;
  final double durationBeats;
}

class CallAndResponseEvaluation {
  const CallAndResponseEvaluation({
    required this.scaleAdherence,
    required this.rhythmicSimilarity,
    required this.overallScore,
  });

  final double scaleAdherence;
  final double rhythmicSimilarity;
  final double overallScore;
}

/// Evaluates student improvisation responses against a call motif & target
/// harmonic scale.
class CallAndResponseImprovisationEngine {
  const CallAndResponseImprovisationEngine._();

  static CallAndResponseEvaluation evaluateResponse({
    required List<ImprovMotifNote> callMotif,
    required List<ImprovMotifNote> studentResponse,
    required Set<int> allowedPitchClasses,
  }) {
    if (studentResponse.isEmpty) {
      return const CallAndResponseEvaluation(
        scaleAdherence: 0.0,
        rhythmicSimilarity: 0.0,
        overallScore: 0.0,
      );
    }

    var inScale = 0;
    for (final n in studentResponse) {
      if (allowedPitchClasses.contains(((n.midiNote % 12) + 12) % 12)) {
        inScale++;
      }
    }
    final scaleAdherence = inScale / studentResponse.length;

    final callBeats = callMotif.fold<double>(
      0.0,
      (a, b) => a + b.durationBeats,
    );
    final respBeats = studentResponse.fold<double>(
      0.0,
      (a, b) => a + b.durationBeats,
    );
    final beatDiff = callBeats > 0
        ? (respBeats - callBeats).abs() / callBeats
        : 1.0;
    final rhythmicSimilarity = math.max(0.0, 1.0 - beatDiff);

    final overall = (scaleAdherence * 0.65 + rhythmicSimilarity * 0.35) * 100.0;
    return CallAndResponseEvaluation(
      scaleAdherence: scaleAdherence,
      rhythmicSimilarity: rhythmicSimilarity,
      overallScore: overall,
    );
  }
}
