/// Tipos de tokens lexicos admitidos por la gramatica de Tunner DSL.
enum TunnerDslTokenType {
  // Palabras clave de declaracion y transporte
  keywordChannel,
  keywordConnect,
  keywordSet,
  keywordNote,
  keywordChord,
  keywordRest,
  keywordTempo,
  keywordPlay,
  keywordPause,
  keywordStop,
  keywordLoop,
  keywordTrack,
  keywordKey,
  keywordMeter,
  keywordVoice,
  keywordTuplet,
  keywordVel,

  // Literales e Identificadores
  identifier,
  atIdentifier, // Identificadores que inician con '@'
  number,
  string,
  fraction, // Fraccion ritmica canonica (e.g. '1/4', '1/8', '3/4', '4/4', '3/2')
  // Simbolos y Operadores
  arrow, // '->'
  equals, // '='
  dot, // '.'
  comma, // ','
  semicolon, // ';'
  leftBracket, // '['
  rightBracket, // ']'
  leftBrace, // '{'
  rightBrace, // '}'
  tilde, // '~'
  // Control de flujo lexico
  eof,
}

/// Token inmutable que encapsula un lexema identificado en el codigo fuente de Tunner DSL.
class TunnerDslToken {
  final TunnerDslTokenType type;
  final String lexeme;
  final dynamic literal;
  final int line;
  final int column;

  const TunnerDslToken({
    required this.type,
    required this.lexeme,
    this.literal,
    required this.line,
    required this.column,
  });

  @override
  String toString() => 'Token($type, "$lexeme", l:$line, c:$column)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TunnerDslToken &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          lexeme == other.lexeme &&
          literal == other.literal &&
          line == other.line &&
          column == other.column;

  @override
  int get hashCode =>
      type.hashCode ^
      lexeme.hashCode ^
      literal.hashCode ^
      line.hashCode ^
      column.hashCode;
}
