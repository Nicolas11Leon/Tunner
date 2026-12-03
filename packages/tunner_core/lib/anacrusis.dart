import 'musical_duration.dart';
import 'time_signature.dart';

/// Modelo inmutable de anacrusa (compas inicial incompleto / pickup measure) en PPQ 960.
class Anacrusis {
  final int durationTicks;
  final TimeSignature timeSignature;

  const Anacrusis.raw({
    required this.durationTicks,
    required this.timeSignature,
  }) : assert(durationTicks > 0);

  factory Anacrusis.fromTicks(int durationTicks, TimeSignature timeSignature) {
    final fullBarTicks = timeSignature.totalTicks;
    if (durationTicks <= 0 || durationTicks > fullBarTicks) {
      throw RangeError.range(
        durationTicks,
        1,
        fullBarTicks,
        'durationTicks',
        'La anacrusa debe ser > 0 y <= totalTicks del compas ($fullBarTicks).',
      );
    }
    return Anacrusis.raw(
      durationTicks: durationTicks,
      timeSignature: timeSignature,
    );
  }

  factory Anacrusis.fromDuration(
    MusicalDuration duration,
    TimeSignature timeSignature,
  ) {
    return Anacrusis.fromTicks(duration.ticks, timeSignature);
  }

  /// Ticks teoricos ausentes al inicio del compas 0 antes de la entrada en anacrusa.
  int get missingStartTicks => timeSignature.totalTicks - durationTicks;

  /// True si la anacrusa es estrictamente menor que un compas completo.
  bool get isIncompleteMeasure => durationTicks < timeSignature.totalTicks;

  /// Verifica si la duracion real del compas 0 coincide con la anacrusa declarada.
  bool isValidPickupMeasure(int actualMeasureTicks) =>
      actualMeasureTicks == durationTicks;

  /// Tick absoluto de inicio del compas [measureIndex] bajo metrica uniforme [timeSignature].
  int measureStartTick(int measureIndex) {
    if (measureIndex <= 0) return 0;
    return durationTicks + ((measureIndex - 1) * timeSignature.totalTicks);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'durationTicks': durationTicks,
    'timeSignature': timeSignature.toJson(),
  };

  factory Anacrusis.fromJson(Map<String, dynamic> json) {
    final rawTs = json['timeSignature'];
    final ts = rawTs is Map<String, dynamic>
        ? TimeSignature.fromJson(rawTs)
        : TimeSignature.commonTime44;
    final dur =
        (json['durationTicks'] as num?)?.toInt() ?? ts.beatDuration.ticks;
    return Anacrusis.fromTicks(dur, ts);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Anacrusis &&
          runtimeType == other.runtimeType &&
          durationTicks == other.durationTicks &&
          timeSignature == other.timeSignature;

  @override
  int get hashCode => Object.hash(durationTicks, timeSignature);
}
