import 'dj_deck_entity.dart';

/// Relative beat phase of B against A, expressed in B's audible time.
class DjPhaseAlignment {
  static const lockedToleranceBeats = 0.08;
  final double differenceBeats;
  final double differenceMs;

  const DjPhaseAlignment._(this.differenceBeats, this.differenceMs);

  bool get isLocked => differenceBeats.abs() <= lockedToleranceBeats;

  static DjPhaseAlignment? between(DjDeckEntity a, DjDeckEntity b) {
    if (!a.isPlaying ||
        !b.isPlaying ||
        !a.beatGrid.isValid ||
        !b.beatGrid.isValid ||
        !a.pitchMultiplier.isFinite ||
        a.pitchMultiplier <= 0 ||
        !b.pitchMultiplier.isFinite ||
        b.pitchMultiplier <= 0) {
      return null;
    }
    final phaseA = a.beatGrid.phaseAt(a.currentPositionMs.toDouble());
    final phaseB = b.beatGrid.phaseAt(b.currentPositionMs.toDouble());
    var difference = phaseB - phaseA;
    if (difference > 0.5) difference -= 1;
    if (difference < -0.5) difference += 1;
    final audiblePeriodMs = b.beatGrid.periodMs / b.pitchMultiplier;
    if (!difference.isFinite || !audiblePeriodMs.isFinite) return null;
    return DjPhaseAlignment._(difference, difference * audiblePeriodMs);
  }
}
