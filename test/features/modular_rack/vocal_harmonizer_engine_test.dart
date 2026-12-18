import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/vocal_harmonizer_engine.dart';

void main() {
  group('VocalHarmonizerEngine (MODULAR-12)', () {
    test('generates diatonic 3rd and 5th voices in C major for C4/A4 input', () {
      // C4 ~= 261.6256 Hz in C major (rootPitchClass = 0) -> +3rd = E4 (64), +5th = G4 (67)
      final voices = VocalHarmonizerEngine.computeVoices(
        inputHz: 261.6256,
        rootPitchClass: 0,
        isMinor: false,
        activeDegrees: const [
          HarmonyIntervalDegree.thirdAbove,
          HarmonyIntervalDegree.fifthAbove,
          HarmonyIntervalDegree.thirdBelow,
          HarmonyIntervalDegree.octaveBelow,
        ],
      );

      expect(voices.length, 4);
      expect(voices[0].targetMidi, 64); // E4
      expect(voices[1].targetMidi, 67); // G4
      expect(voices[2].targetMidi, 57); // A3
      expect(voices[3].targetMidi, 48); // C3
    });
  });
}
