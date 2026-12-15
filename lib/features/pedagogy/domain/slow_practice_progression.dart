/// Progresión por ejecuciones completas y consecutivas.
class SlowPracticeProgression {
  static const percentages = [60, 70, 80, 90, 100];
  static const requiredCleanRuns = 3;
  final int targetBpm;
  int _stage = 0;
  int _cleanRuns = 0;

  SlowPracticeProgression(this.targetBpm) {
    if (targetBpm < 20 || targetBpm > 300) {
      throw RangeError.range(targetBpm, 20, 300);
    }
  }

  int get stage => _stage;
  int get cleanRuns => _cleanRuns;
  bool get atTarget => _stage == percentages.length - 1;
  int get bpm => (targetBpm * percentages[_stage] / 100).round().clamp(20, 300);

  int recordRun({required bool clean}) {
    if (atTarget) return bpm;
    _cleanRuns = clean ? _cleanRuns + 1 : 0;
    if (_cleanRuns >= requiredCleanRuns) {
      _stage++;
      _cleanRuns = 0;
    }
    return bpm;
  }
}
