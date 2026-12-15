import 'package:flutter/foundation.dart';

bool _telemetryDoubleEquals(double a, double b) =>
    a == b || (a.isNaN && b.isNaN);

int _telemetryDoubleHash(double value) =>
    value.isNaN ? 0x7ff80000 : value.hashCode;

/// Instantanea inmutable de telemetria acustica de alta frecuencia (30-60 Hz).
/// Permite reconstrucciones atomicas via [ValueListenableBuilder] sin redibujar arboles completos.
@immutable
class TunerAcousticTelemetry {
  final double frequency;
  final double cents;
  final String noteName;
  final double micRmsLevel;
  final bool isRecording;
  final bool isNoteHeld;

  const TunerAcousticTelemetry({
    this.frequency = 0.0,
    this.cents = 0.0,
    this.noteName = '--',
    this.micRmsLevel = 0.0,
    this.isRecording = false,
    this.isNoteHeld = false,
  });

  TunerAcousticTelemetry copyWith({
    double? frequency,
    double? cents,
    String? noteName,
    double? micRmsLevel,
    bool? isRecording,
    bool? isNoteHeld,
  }) {
    return TunerAcousticTelemetry(
      frequency: frequency ?? this.frequency,
      cents: cents ?? this.cents,
      noteName: noteName ?? this.noteName,
      micRmsLevel: micRmsLevel ?? this.micRmsLevel,
      isRecording: isRecording ?? this.isRecording,
      isNoteHeld: isNoteHeld ?? this.isNoteHeld,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TunerAcousticTelemetry &&
        _telemetryDoubleEquals(other.frequency, frequency) &&
        _telemetryDoubleEquals(other.cents, cents) &&
        other.noteName == noteName &&
        _telemetryDoubleEquals(other.micRmsLevel, micRmsLevel) &&
        other.isRecording == isRecording &&
        other.isNoteHeld == isNoteHeld;
  }

  @override
  int get hashCode => Object.hash(
    _telemetryDoubleHash(frequency),
    _telemetryDoubleHash(cents),
    noteName,
    _telemetryDoubleHash(micRmsLevel),
    isRecording,
    isNoteHeld,
  );

  @override
  String toString() =>
      'TunerAcousticTelemetry(freq: $frequency, cents: $cents, note: $noteName, rms: $micRmsLevel, recording: $isRecording)';
}
