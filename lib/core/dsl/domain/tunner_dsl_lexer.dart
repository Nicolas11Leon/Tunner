import 'tunner_dsl_diagnostic.dart';
import 'tunner_dsl_token.dart';

/// Analizador lexico para Tunner DSL.
class TunnerDslLexer {
  final List<TunnerDslDiagnostic> diagnostics = [];

  static const Map<String, TunnerDslTokenType> _keywords = {
    'channel': TunnerDslTokenType.keywordChannel,
    'connect': TunnerDslTokenType.keywordConnect,
    'set': TunnerDslTokenType.keywordSet,
    'note': TunnerDslTokenType.keywordNote,
    'chord': TunnerDslTokenType.keywordChord,
    'rest': TunnerDslTokenType.keywordRest,
    'tempo': TunnerDslTokenType.keywordTempo,
    'play': TunnerDslTokenType.keywordPlay,
    'pause': TunnerDslTokenType.keywordPause,
    'stop': TunnerDslTokenType.keywordStop,
    'loop': TunnerDslTokenType.keywordLoop,
    'track': TunnerDslTokenType.keywordTrack,
    'key': TunnerDslTokenType.keywordKey,
    'meter': TunnerDslTokenType.keywordMeter,
    'voice': TunnerDslTokenType.keywordVoice,
    'tuplet': TunnerDslTokenType.keywordTuplet,
    'vel': TunnerDslTokenType.keywordVel,
  };

  List<TunnerDslToken> tokenize(String source) {
    diagnostics.clear();
    final tokens = <TunnerDslToken>[];

    var index = 0;
    var line = 1;
    var column = 1;

    while (index < source.length) {
      final c = source[index];

      if (c == ' ' || c == '\t' || c == '\r') {
        index++;
        column++;
        continue;
      }
      if (c == '\n') {
        index++;
        line++;
        column = 1;
        continue;
      }

      if (c == '/' && index + 1 < source.length && source[index + 1] == '/') {
        while (index < source.length && source[index] != '\n') {
          index++;
        }
        continue;
      }

      final startColumn = column;

      if (c == '-' && index + 1 < source.length && source[index + 1] == '>') {
        tokens.add(
          TunnerDslToken(
            type: TunnerDslTokenType.arrow,
            lexeme: '->',
            line: line,
            column: startColumn,
          ),
        );
        index += 2;
        column += 2;
        continue;
      }

      switch (c) {
        case '=':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.equals,
              lexeme: '=',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case ';':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.semicolon,
              lexeme: ';',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case ',':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.comma,
              lexeme: ',',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case '.':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.dot,
              lexeme: '.',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case '[':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.leftBracket,
              lexeme: '[',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case ']':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.rightBracket,
              lexeme: ']',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case '{':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.leftBrace,
              lexeme: '{',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case '}':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.rightBrace,
              lexeme: '}',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
        case '~':
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.tilde,
              lexeme: '~',
              line: line,
              column: startColumn,
            ),
          );
          index++;
          column++;
          continue;
      }

      if (c == '@') {
        final start = index;
        index++;
        column++;
        while (index < source.length && _isAtIdentifierChar(source[index])) {
          index++;
          column++;
        }
        final lexeme = source.substring(start, index);
        tokens.add(
          TunnerDslToken(
            type: TunnerDslTokenType.atIdentifier,
            lexeme: lexeme,
            line: line,
            column: startColumn,
          ),
        );
        continue;
      }

      if (c == '"' || c == "'") {
        final quoteChar = c;
        final start = index;
        index++;
        column++;
        final sb = StringBuffer();
        var closed = false;

        while (index < source.length) {
          final cur = source[index];
          if (cur == quoteChar) {
            closed = true;
            index++;
            column++;
            break;
          }
          if (cur == '\n') {
            line++;
            column = 1;
          } else {
            column++;
          }
          sb.write(cur);
          index++;
        }

        if (!closed) {
          diagnostics.add(
            TunnerDslDiagnostic.error(
              'Cadena de texto sin cerrar.',
              line: line,
              column: startColumn,
            ),
          );
        }

        tokens.add(
          TunnerDslToken(
            type: TunnerDslTokenType.string,
            lexeme: source.substring(start, index),
            literal: sb.toString(),
            line: line,
            column: startColumn,
          ),
        );
        continue;
      }

      // Fracciones (ej. '1/4', '3/4', '3/2') o números con o sin signo
      if (_isDigit(c) ||
          ((c == '-' || c == '+') &&
              index + 1 < source.length &&
              _isDigit(source[index + 1]))) {
        final start = index;
        if (c == '-' || c == '+') {
          index++;
          column++;
        }
        while (index < source.length &&
            (_isDigit(source[index]) ||
                source[index] == '.' ||
                source[index] == '/')) {
          index++;
          column++;
        }
        final lexeme = source.substring(start, index);
        if (lexeme.contains('/')) {
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.fraction,
              lexeme: lexeme,
              literal: lexeme,
              line: line,
              column: startColumn,
            ),
          );
        } else {
          final numVal = double.tryParse(lexeme) ?? 0.0;
          tokens.add(
            TunnerDslToken(
              type: TunnerDslTokenType.number,
              lexeme: lexeme,
              literal: numVal,
              line: line,
              column: startColumn,
            ),
          );
        }
        continue;
      }

      // Identificadores y Palabras Clave
      if (_isAlpha(c) || c == '#') {
        final start = index;
        while (index < source.length &&
            (_isAlphaNumeric(source[index]) ||
                source[index] == '#' ||
                source[index] == '-')) {
          index++;
          column++;
        }
        final lexeme = source.substring(start, index);
        final tokenType = _keywords[lexeme] ?? TunnerDslTokenType.identifier;
        tokens.add(
          TunnerDslToken(
            type: tokenType,
            lexeme: lexeme,
            literal: lexeme,
            line: line,
            column: startColumn,
          ),
        );
        continue;
      }

      diagnostics.add(
        TunnerDslDiagnostic.error(
          "Carácter no reconocido en código fuente: '$c'.",
          line: line,
          column: startColumn,
        ),
      );
      index++;
      column++;
    }

    tokens.add(
      TunnerDslToken(
        type: TunnerDslTokenType.eof,
        lexeme: '',
        line: line,
        column: column,
      ),
    );

    return tokens;
  }

  bool _isDigit(String c) => c.compareTo('0') >= 0 && c.compareTo('9') <= 0;
  bool _isAlpha(String c) {
    final code = c.codeUnitAt(0);
    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        c == '_';
  }

  bool _isAlphaNumeric(String c) => _isAlpha(c) || _isDigit(c);
  bool _isAtIdentifierChar(String c) =>
      _isAlphaNumeric(c) || c == '.' || c == '-';
}
