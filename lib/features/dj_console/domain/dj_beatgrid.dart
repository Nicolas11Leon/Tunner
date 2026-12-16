/// A uniform beat grid in track time, independent of playback speed.
class DjBeatGrid {
  final double bpm;
  final double offsetMs;

  const DjBeatGrid({required this.bpm, this.offsetMs = 0});

  static const minBpm = 20.0;
  static const maxBpm = 400.0;
  static const maxOffsetMs = 86400000.0;

  bool get isValid =>
      bpm.isFinite &&
      bpm >= minBpm &&
      bpm <= maxBpm &&
      offsetMs.isFinite &&
      offsetMs.abs() <= maxOffsetMs;

  double get periodMs => 60000 / bpm;

  double timeAtBeat(int beat) => offsetMs + beat * periodMs;

  double phaseAt(double positionMs) => ((positionMs - offsetMs) / periodMs) % 1;

  /// Nearest beat within the inclusive track bounds.
  int nearestPositionMs(int positionMs, int maxPositionMs) {
    final limit = maxPositionMs < 0 ? 0 : maxPositionMs;
    final position = positionMs.clamp(0, limit);
    if (!isValid) return position;
    final first = (-offsetMs / periodMs).ceil();
    final last = ((limit - offsetMs) / periodMs).floor();
    if (first > last) return position;
    final beat = ((position - offsetMs) / periodMs).round().clamp(first, last);
    return timeAtBeat(beat).round().clamp(0, limit);
  }

  DjBeatGrid scaled(double factor) =>
      DjBeatGrid(bpm: bpm * factor, offsetMs: offsetMs);
}

/// Estimates tempo from a bounded window of monotonic tap timestamps.
class DjBeatGridTapTempo {
  static const maxGapMs = 2000;
  static const maxIntervals = 7;
  final List<int> _intervals = [];
  int? _lastTapMs;
  double? _originMs;

  DjBeatGrid? tap(int timestampMs, double trackPositionMs) {
    if (!trackPositionMs.isFinite) return null;
    final previous = _lastTapMs;
    _lastTapMs = timestampMs;
    if (previous == null) {
      _originMs = trackPositionMs;
      return null;
    }
    final interval = timestampMs - previous;
    if (interval <= 0 || interval > maxGapMs) {
      _intervals.clear();
      _originMs = trackPositionMs;
      return null;
    }
    _intervals.add(interval);
    if (_intervals.length > maxIntervals) _intervals.removeAt(0);
    final sorted = List<int>.of(_intervals)..sort();
    final middle = sorted.length ~/ 2;
    final median = sorted.length.isOdd
        ? sorted[middle].toDouble()
        : (sorted[middle - 1] + sorted[middle]) / 2;
    final grid = DjBeatGrid(bpm: 60000 / median, offsetMs: _originMs!);
    return grid.isValid ? grid : null;
  }
}
