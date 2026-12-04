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
  final InstrumentClef clef;
  final int transpositionSemitones;
  final EnsembleVoiceRole role;
  final HierarchicalScore score;

  const InstrumentPartEntity({
    required this.partId,
    required this.instrumentId,
    required this.instrumentName,
    required this.clef,
    required this.transpositionSemitones,
    required this.role,
    required this.score,
  });

  InstrumentPartEntity copyWith({
    String? partId,
    String? instrumentId,
    String? instrumentName,
    InstrumentClef? clef,
    int? transpositionSemitones,
    EnsembleVoiceRole? role,
    HierarchicalScore? score,
  }) {
    return InstrumentPartEntity(
      partId: partId ?? this.partId,
      instrumentId: instrumentId ?? this.instrumentId,
      instrumentName: instrumentName ?? this.instrumentName,
      clef: clef ?? this.clef,
      transpositionSemitones:
          transpositionSemitones ?? this.transpositionSemitones,
      role: role ?? this.role,
      score: score ?? this.score,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'partId': partId,
      'instrumentId': instrumentId,
      'instrumentName': instrumentName,
      'clef': clef.name,
      'transpositionSemitones': transpositionSemitones,
      'role': role.name,
      'score': score.toMap(),
    };
  }

  factory InstrumentPartEntity.fromMap(Map<String, dynamic> map) {
    return InstrumentPartEntity(
      partId: map['partId'] as String? ?? 'part',
      instrumentId: map['instrumentId'] as String? ?? 'flute',
      instrumentName: map['instrumentName'] as String? ?? 'Instrumento',
      clef: InstrumentClef.values.firstWhere(
        (c) => c.name == map['clef'],
        orElse: () => InstrumentClef.treble,
      ),
      transpositionSemitones:
          (map['transpositionSemitones'] as num?)?.toInt() ?? 0,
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
