import 'dart:collection';

/// Una observación temporal. Una nota nula representa silencio.
class PitchHistorySample {
  final Duration time;
  final String? note;
  final double? cents;

  const PitchHistorySample(this.time, this.note, this.cents);
}

/// Historial acotado para una ventana máxima de diez segundos a 30 Hz.
class PitchHistoryBuffer {
  static const maxWindow = Duration(seconds: 10);
  static const samplesPerSecond = 30;
  static const maxSamples = 302;
  static const maxSegmentGap = Duration(milliseconds: 100);

  final Queue<PitchHistorySample> _samples = Queue<PitchHistorySample>();

  Iterable<PitchHistorySample> get samples => _samples;
  Duration? get latestTime => _samples.isEmpty ? null : _samples.last.time;

  void clear() => _samples.clear();

  void record({
    required Duration time,
    required String? note,
    required double? cents,
  }) {
    if (_samples.isNotEmpty && time < _samples.last.time) clear();
    final valid =
        note != null &&
        note.isNotEmpty &&
        note != '--' &&
        cents != null &&
        cents.isFinite;
    _samples.add(
      PitchHistorySample(time, valid ? note : null, valid ? cents : null),
    );
    while (_samples.length > maxSamples ||
        (_samples.isNotEmpty && time - _samples.first.time > maxWindow)) {
      _samples.removeFirst();
    }
  }
}
