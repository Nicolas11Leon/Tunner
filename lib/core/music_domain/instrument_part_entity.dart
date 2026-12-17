import 'instrument_clef.dart';
import 'score_tree.dart';

/// Rol armonico asignado a un instrumento dentro de un ensamble.
enum EnsembleVoiceRole {
  sopranoLead('Melodia Principal'),
  innerHarmony('Armonia Interna'),
  bassLine('Linea de Bajo'),
  fullPolyphonic('Polifonia Completa');

  final String displayName;
  const EnsembleVoiceRole(this.displayName);
}

/// Particella individual adaptada a un instrumento concreto dentro de un paquete musical.
class InstrumentPartEntity {
  final String partId;
  final String instrumentId;
  final String instrumentName;
  final String? partName;
  final int? midiChannel;
  final int? midiBank;
  final int? midiProgram;
  final InstrumentClef clef;
  final int transpositionSemitones;
  final int? transpositionDiatonic;
  final EnsembleVoiceRole role;
  final HierarchicalScore score;

  const InstrumentPartEntity({
    required this.partId,
    required this.instrumentId,
    required this.instrumentName,
    this.partName,
    this.midiChannel,
    this.midiBank,
    this.midiProgram,
    required this.clef,
    required this.transpositionSemitones,
    this.transpositionDiatonic,
    required this.role,
    required this.score,
  });

  InstrumentPartEntity copyWith({
    String? partId,
    String? instrumentId,
    String? instrumentName,
    String? partName,
    int? midiChannel,
    int? midiBank,
    int? midiProgram,
    InstrumentClef? clef,
    int? transpositionSemitones,
    int? transpositionDiatonic,
    EnsembleVoiceRole? role,
    HierarchicalScore? score,
  }) {
    return InstrumentPartEntity(
      partId: partId ?? this.partId,
      instrumentId: instrumentId ?? this.instrumentId,
      instrumentName: instrumentName ?? this.instrumentName,
      partName: partName ?? this.partName,
      midiChannel: midiChannel ?? this.midiChannel,
      midiBank: midiBank ?? this.midiBank,
      midiProgram: midiProgram ?? this.midiProgram,
      clef: clef ?? this.clef,
      transpositionSemitones:
          transpositionSemitones ?? this.transpositionSemitones,
      transpositionDiatonic:
          transpositionDiatonic ?? this.transpositionDiatonic,
      role: role ?? this.role,
      score: score ?? this.score,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'partId': partId,
      'instrumentId': instrumentId,
      'instrumentName': instrumentName,
      if (partName != null) 'partName': partName,
      if (midiChannel != null) 'midiChannel': midiChannel,
      if (midiBank != null) 'midiBank': midiBank,
      if (midiProgram != null) 'midiProgram': midiProgram,
      'clef': clef.name,
      'transpositionSemitones': transpositionSemitones,
      if (transpositionDiatonic != null)
        'transpositionDiatonic': transpositionDiatonic,
      'role': role.name,
      'score': score.toMap(),
    };
  }

  factory InstrumentPartEntity.fromMap(Map<String, dynamic> map) {
    return InstrumentPartEntity(
      partId: map['partId'] as String? ?? 'part',
      instrumentId: map['instrumentId'] as String? ?? 'flute',
      instrumentName: map['instrumentName'] as String? ?? 'Instrumento',
      partName: map['partName'] as String?,
      midiChannel: (map['midiChannel'] as num?)?.toInt(),
      midiBank: (map['midiBank'] as num?)?.toInt(),
      midiProgram: (map['midiProgram'] as num?)?.toInt(),
      clef: InstrumentClef.values.firstWhere(
        (c) => c.name == map['clef'],
        orElse: () => InstrumentClef.treble,
      ),
      transpositionSemitones:
          (map['transpositionSemitones'] as num?)?.toInt() ?? 0,
      transpositionDiatonic: (map['transpositionDiatonic'] as num?)?.toInt(),
      role: EnsembleVoiceRole.values.firstWhere(
        (r) => r.name == map['role'],
        orElse: () => EnsembleVoiceRole.sopranoLead,
      ),
      score: HierarchicalScore.fromMap(
        map['score'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}
