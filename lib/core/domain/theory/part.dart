import 'interval.dart';
import 'spelled_pitch.dart';

enum ClefType { treble, bass, alto, tenor, percussion, neutral }

class StaveConfig {
  final ClefType clef;
  final int lineCount;

  const StaveConfig({
    required this.clef,
    this.lineCount = 5,
  });

  Map<String, dynamic> toJson() => {
        'clef': clef.name,
        'lineCount': lineCount,
      };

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

  const Range({
    required this.minPitch,
    required this.maxPitch,
  });

  Map<String, dynamic> toJson() => {
        'minPitch': minPitch.toString(),
        'maxPitch': maxPitch.toString(),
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
  final List<StaveConfig> staves;
  final Interval transposition;
  final Range range;

  const Part({
    required this.id,
    required this.instrumentId,
    required this.gmProgram,
    required this.bank,
    required this.channel,
    required this.staves,
    required this.transposition,
    required this.range,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'instrumentId': instrumentId,
        'gmProgram': gmProgram,
        'bank': bank,
        'channel': channel,
        'staves': staves.map((s) => s.toJson()).toList(),
        'transposition': transposition.semitones,
        'range': range.toJson(),
      };

  factory Part.fromJson(Map<String, dynamic> json) {
    return Part(
      id: json['id'] as String? ?? '',
      instrumentId: json['instrumentId'] as String? ?? '',
      gmProgram: (json['gmProgram'] as num?)?.toInt() ?? 0,
      bank: (json['bank'] as num?)?.toInt() ?? 0,
      channel: (json['channel'] as num?)?.toInt() ?? 0,
      staves: (json['staves'] as List<dynamic>?)
              ?.map((s) => StaveConfig.fromJson(s as Map<String, dynamic>))
              .toList() ??
          [const StaveConfig(clef: ClefType.treble)],
      transposition: Interval.fromSemitones((json['transposition'] as num?)?.toInt() ?? 0),
      range: json['range'] != null
          ? Range.fromJson(json['range'] as Map<String, dynamic>)
          : Range(minPitch: SpelledPitch.parse('C2'), maxPitch: SpelledPitch.parse('C7')),
    );
  }
}
