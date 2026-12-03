import 'interval.dart';
import 'spelled_pitch.dart';
import 'theory_measure.dart';

enum ClefType { treble, bass, alto, tenor, percussion, neutral }

class StaveConfig {
  final ClefType clef;
  final int lineCount;

  const StaveConfig({required this.clef, this.lineCount = 5});

  Map<String, dynamic> toJson() => {'clef': clef.name, 'lineCount': lineCount};

  factory StaveConfig.fromJson(Map<String, dynamic> json) {
    return StaveConfig(
      clef: ClefType.values.firstWhere(
        (e) => e.name == json['clef'],
        orElse: () => ClefType.treble,
      ),
      lineCount: (json['lineCount'] as num?)?.toInt() ?? 5,
    );
  }
}

class Range {
  final SpelledPitch minPitch;
  final SpelledPitch maxPitch;

  const Range({required this.minPitch, required this.maxPitch});

  Map<String, dynamic> toJson() => {
    'minPitch': minPitch.spn,
    'maxPitch': maxPitch.spn,
  };

  factory Range.fromJson(Map<String, dynamic> json) {
    return Range(
      minPitch: SpelledPitch.parse(json['minPitch'] as String? ?? 'C2'),
      maxPitch: SpelledPitch.parse(json['maxPitch'] as String? ?? 'C7'),
    );
  }
}

class Part {
  final String id;
  final String instrumentId;
  final int gmProgram;
  final int bank;
  final int channel;
  final double pan;
  final double volume;
  final List<StaveConfig> staves;
  final Interval transposition;
  final Range range;
  final List<TheoryMeasure> measures;
  final bool _isPercussionFlag;

  const Part({
    required this.id,
    required this.instrumentId,
    required this.gmProgram,
    required this.bank,
    required this.channel,
    this.pan = 0.0,
    this.volume = 0.85,
    required this.staves,
    required this.transposition,
    required this.range,
    this.measures = const [],
    bool isPercussion = false,
  }) : _isPercussionFlag = isPercussion;

  /// True si esta parte corresponde a un kit de percusion General MIDI (banco 128 o canal MIDI 9).
  bool get isPercussion =>
      _isPercussionFlag ||
      bank == 128 ||
      channel == 9 ||
      staves.any((s) => s.clef == ClefType.percussion);

  /// Banco SF2 efectivo para sintesis (`128` para percusion, [bank] en otro caso).
  int get effectiveBank => isPercussion ? 128 : bank;

  /// Paneo estereo normalizado en `[-1.0, 1.0]`.
  double get normalizedPan => pan.isFinite ? pan.clamp(-1.0, 1.0) : 0.0;

  /// Volumen lineal normalizado en `[0.0, 1.0]`.
  double get normalizedVolume =>
      volume.isFinite ? volume.clamp(0.0, 1.0) : 0.85;

  Map<String, dynamic> toJson() => {
    'id': id,
    'instrumentId': instrumentId,
    'gmProgram': gmProgram,
    'bank': bank,
    'channel': channel,
    'pan': pan,
    'volume': volume,
    'staves': staves.map((s) => s.toJson()).toList(),
    'transposition': transposition.semitones,
    'range': range.toJson(),
    if (measures.isNotEmpty)
      'measures': measures.map((m) => m.toJson()).toList(),
    'isPercussion': isPercussion,
  };

  factory Part.fromJson(Map<String, dynamic> json) {
    final channel = (json['channel'] as num?)?.toInt() ?? 0;
    final staves =
        (json['staves'] as List<dynamic>?)
            ?.map((s) => StaveConfig.fromJson(s as Map<String, dynamic>))
            .toList() ??
        [const StaveConfig(clef: ClefType.treble)];
    final inferredPercussion =
        channel == 9 || staves.any((s) => s.clef == ClefType.percussion);
    return Part(
      id: json['id'] as String? ?? '',
      instrumentId: json['instrumentId'] as String? ?? '',
      gmProgram: (json['gmProgram'] as num?)?.toInt() ?? 0,
      bank: (json['bank'] as num?)?.toInt() ?? 0,
      channel: channel,
      pan: ((json['pan'] as num?)?.toDouble() ?? 0.0).clamp(-1.0, 1.0),
      volume: ((json['volume'] as num?)?.toDouble() ?? 0.85).clamp(0.0, 1.0),
      staves: staves,
      transposition: Interval(0, (json['transposition'] as num?)?.toInt() ?? 0),
      range: json['range'] != null
          ? Range.fromJson(json['range'] as Map<String, dynamic>)
          : Range(
              minPitch: SpelledPitch.parse('C2'),
              maxPitch: SpelledPitch.parse('C7'),
            ),
      measures:
          (json['measures'] as List<dynamic>?)
              ?.map((m) => TheoryMeasure.fromJson(m as Map<String, dynamic>))
              .toList() ??
          const [],
      isPercussion: json['isPercussion'] as bool? ?? inferredPercussion,
    );
  }
}
