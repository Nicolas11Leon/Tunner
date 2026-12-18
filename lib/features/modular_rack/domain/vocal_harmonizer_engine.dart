import 'dart:math' as math;

/// Diatonic harmony intervals relative to the detected vocal pitch.
enum HarmonyIntervalDegree {
  thirdAbove(2, '+3rd'),
  fifthAbove(4, '+5th'),
  thirdBelow(-2, '-3rd'),
  octaveBelow(-7, '-8va');

  final int diatonicSteps;
  final String label;

  const HarmonyIntervalDegree(this.diatonicSteps, this.label);
}

/// Generated harmony voice target for real-time vocal pitch shifting.
class VocalHarmonyVoice {
  final HarmonyIntervalDegree degree;
  final int targetMidi;
  final double targetFrequencyHz;
  final double pitchRatio;
  final double gain;

  const VocalHarmonyVoice({
    required this.degree,
    required this.targetMidi,
    required this.targetFrequencyHz,
    required this.pitchRatio,
    required this.gain,
  });
}

/// Pure diatonic 2-to-4 voice vocal harmonizer computing exact scale-aware
/// target frequencies and pitch-shift ratios for microphone input.
abstract final class VocalHarmonizerEngine {
  static const List<int> majorScaleIntervals = [0, 2, 4, 5, 7, 9, 11];
  static const List<int> naturalMinorIntervals = [0, 2, 3, 5, 7, 8, 10];

  /// Computes 1..4 diatonic harmony voices for [inputHz] in key ([rootPitchClass] `0..11`, [isMinor]).
  static List<VocalHarmonyVoice> computeVoices({
    required double inputHz,
    required int rootPitchClass,
    bool isMinor = false,
    List<HarmonyIntervalDegree> activeDegrees = const [
      HarmonyIntervalDegree.thirdAbove,
      HarmonyIntervalDegree.fifthAbove,
    ],
    double a4RefHz = 440.0,
    double voiceGain = 0.65,
  }) {
    if (!inputHz.isFinite || inputHz <= 20.0 || activeDegrees.isEmpty) {
      return const [];
    }
    final scale = isMinor ? naturalMinorIntervals : majorScaleIntervals;
    final inputMidiFloat =
        69.0 + (12.0 * (math.log(inputHz / a4RefHz) / math.ln2));
    final inputMidi = inputMidiFloat.round().clamp(24, 108);
    final normRoot = ((rootPitchClass % 12) + 12) % 12;

    // Snap input MIDI to nearest scale degree index
    final relSemi = ((inputMidi - normRoot) % 12 + 12) % 12;
    int bestDegreeIdx = 0;
    int bestDist = 99;
    for (int i = 0; i < scale.length; i++) {
      final dist = (scale[i] - relSemi).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestDegreeIdx = i;
      }
    }
    final baseOctave =
        (inputMidi - normRoot) ~/ 12 -
        ((inputMidi - normRoot) < 0 && relSemi != 0 ? 1 : 0);

    final voices = <VocalHarmonyVoice>[];
    for (final deg in activeDegrees.take(4)) {
      final rawDeg = bestDegreeIdx + deg.diatonicSteps;
      final octShift = rawDeg >= 0 ? rawDeg ~/ 7 : -(((-rawDeg) + 6) ~/ 7);
      final scaleIdx = ((rawDeg % 7) + 7) % 7;
      final targetMidi =
          (normRoot + ((baseOctave + octShift) * 12) + scale[scaleIdx]).clamp(
            24,
            120,
          );
      final targetHz = a4RefHz * math.pow(2.0, (targetMidi - 69) / 12.0);
      voices.add(
        VocalHarmonyVoice(
          degree: deg,
          targetMidi: targetMidi,
          targetFrequencyHz: targetHz,
          pitchRatio: targetHz / inputHz,
          gain: voiceGain.clamp(0.0, 1.0),
        ),
      );
    }
    return voices;
  }
}
