import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/call_and_response_improvisation_engine.dart';

void main() {
  test(
    'CallAndResponseImprovisationEngine scores scale adherence and phrasing',
    () {
      const call = [
        ImprovMotifNote(midiNote: 60, durationBeats: 1.0),
        ImprovMotifNote(midiNote: 64, durationBeats: 1.0),
      ];
      const response = [
        ImprovMotifNote(midiNote: 67, durationBeats: 1.0),
        ImprovMotifNote(midiNote: 64, durationBeats: 1.0),
      ];

      final res = CallAndResponseImprovisationEngine.evaluateResponse(
        callMotif: call,
        studentResponse: response,
        allowedPitchClasses: const {0, 2, 4, 5, 7, 9, 11},
      );
      expect(res.scaleAdherence, 1.0);
      expect(res.rhythmicSimilarity, 1.0);
      expect(res.overallScore, closeTo(100.0, 1e-6));
    },
  );
}
