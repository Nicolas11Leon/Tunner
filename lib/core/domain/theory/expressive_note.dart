import 'musical_duration.dart';
import 'spelled_pitch.dart';

class NoteTie {
  final bool start;
  final bool stop;

  const NoteTie({this.start = false, this.stop = false});

  Map<String, dynamic> toJson() => {'start': start, 'stop': stop};

  factory NoteTie.fromJson(Map<String, dynamic> json) {
    return NoteTie(
      start: json['start'] as bool? ?? false,
      stop: json['stop'] as bool? ?? false,
    );
  }
}

class ExpressiveNote {
  final SpelledPitch? pitch;
  final int? midiKey;
  final MusicalDuration duration;
  final int voice;
  final NoteTie tie;
  final int velocity;
  final String? dynamic;
  final List<String> articulations;
  final bool slur;
  final String? lyric;
  final bool grace;

  const ExpressiveNote({
    this.pitch,
    this.midiKey,
    required this.duration,
    this.voice = 1,
    this.tie = const NoteTie(),
    this.velocity = 64,
    this.dynamic,
    this.articulations = const [],
    this.slur = false,
    this.lyric,
    this.grace = false,
  });

  int get ticks => duration.ticks;

  /// Numero MIDI efectivo (`midiKey` para percusion no afinada, o `pitch.midi`).
  /// Retorna `null` si representa un silencio musical.
  int? get effectiveMidiPitch => midiKey ?? pitch?.midi;

  Map<String, Object?> toJson() => {
    'pitch': pitch?.spn,
    if (midiKey != null) 'midiKey': midiKey,
    'duration': duration.toJson(),
    'voice': voice,
    'tie': tie.toJson(),
    'velocity': velocity,
    'dynamic': dynamic,
    'articulations': articulations,
    'slur': slur,
    'lyric': lyric,
    'grace': grace,
  };

  factory ExpressiveNote.fromJson(Map<String, Object?> json) {
    return ExpressiveNote(
      pitch: json['pitch'] != null
          ? SpelledPitch.parse(json['pitch'] as String)
          : null,
      midiKey: (json['midiKey'] as num?)?.toInt(),
      duration: MusicalDuration.fromJson(
        json['duration'] as Map<String, Object?>,
      ),
      voice: (json['voice'] as num?)?.toInt() ?? 1,
      tie: json['tie'] != null
          ? NoteTie.fromJson(json['tie'] as Map<String, Object?>)
          : const NoteTie(),
      velocity: (json['velocity'] as num?)?.toInt() ?? 64,
      dynamic: json['dynamic'] as String?,
      articulations:
          (json['articulations'] as List<Object?>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      slur: json['slur'] as bool? ?? false,
      lyric: json['lyric'] as String?,
      grace: json['grace'] as bool? ?? false,
    );
  }
}
