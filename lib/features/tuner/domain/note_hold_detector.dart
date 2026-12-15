/// Confirma una nota dentro de ±1 cent durante más de 600 ms continuos.
/// El llamador proporciona tiempo monotónico desde un origen común.
class NoteHoldDetector {
  static const double toleranceCents = 1.0;
  static const Duration holdDuration = Duration(milliseconds: 600);

  // El controlador declara silencio tras siete comprobaciones de 50 ms.
  static const Duration maximumGap = Duration(milliseconds: 350);

  String? _note;
  Duration? _started;
  Duration? _last;
  bool _locked = false;

  bool get isLocked => _locked;

  void reset() {
    _note = null;
    _started = null;
    _last = null;
    _locked = false;
  }

  bool observe({
    required String note,
    required double cents,
    required Duration elapsed,
  }) {
    if (note.isEmpty ||
        note == '--' ||
        !cents.isFinite ||
        cents.abs() > toleranceCents) {
      reset();
      return false;
    }
    final last = _last;
    if (_note != note ||
        last == null ||
        elapsed < last ||
        elapsed - last > maximumGap) {
      reset();
      _note = note;
      _started = elapsed;
    }
    _last = elapsed;
    _locked = elapsed - _started! > holdDuration;
    return _locked;
  }
}
