import 'tunner_ast_node.dart';
import 'tunner_dsl_diagnostic.dart';
import 'tunner_dsl_lexer.dart';
import 'tunner_dsl_token.dart';

class TunnerDslParseResult {
  final ProgramNode? program;
  final List<TunnerDslDiagnostic> diagnostics;

  const TunnerDslParseResult({this.program, required this.diagnostics});

  bool get isSuccess => diagnostics.isEmpty && program != null;
}

class TunnerDslParser {
  final List<TunnerDslDiagnostic> _diagnostics = [];
  final List<TunnerDslToken> _tokens = [];
  int _current = 0;

  TunnerDslParseResult parse(String sourceCode) {
    final lexer = TunnerDslLexer();
    final tokens = lexer.tokenize(sourceCode);
    final initialDiagnostics = List<TunnerDslDiagnostic>.from(
      lexer.diagnostics,
    );

    final parseResult = parseTokens(tokens);
    return TunnerDslParseResult(
      program: parseResult.program,
      diagnostics: [...initialDiagnostics, ...parseResult.diagnostics],
    );
  }

  TunnerDslParseResult parseTokens(List<TunnerDslToken> tokens) {
    _tokens.clear();
    _tokens.addAll(tokens);
    _diagnostics.clear();
    _current = 0;

    final statements = <TunnerStatementNode>[];

    while (!_isAtEnd()) {
      try {
        final stmt = _parseStatement();
        if (stmt != null) {
          statements.add(stmt);
        }
      } catch (e) {
        _synchronize();
      }
    }

    return TunnerDslParseResult(
      program: ProgramNode(statements),
      diagnostics: List.unmodifiable(_diagnostics),
    );
  }

  TunnerStatementNode? _parseStatement() {
    final token = _peek();

    switch (token.type) {
      case TunnerDslTokenType.keywordTempo:
        return _parseTempoStatement();
      case TunnerDslTokenType.keywordChannel:
        return _parseChannelStatement();
      case TunnerDslTokenType.keywordConnect:
        return _parseConnectStatement();
      case TunnerDslTokenType.keywordSet:
        return _parseSetStatement();
      case TunnerDslTokenType.keywordNote:
        return _parseNoteStatement();
      case TunnerDslTokenType.keywordChord:
        return _parseChordStatement();
      case TunnerDslTokenType.keywordRest:
        return _parseRestStatement();
      case TunnerDslTokenType.keywordPlay:
      case TunnerDslTokenType.keywordPause:
      case TunnerDslTokenType.keywordStop:
        return _parseTransportStatement();
      case TunnerDslTokenType.keywordLoop:
        return _parseLoopStatement();
      case TunnerDslTokenType.keywordTrack:
        return _parseTrackStatement();
      case TunnerDslTokenType.keywordKey:
        return _parseKeyStatement();
      case TunnerDslTokenType.keywordMeter:
        return _parseMeterStatement();
      case TunnerDslTokenType.keywordVoice:
        return _parseVoiceStatement();
      case TunnerDslTokenType.keywordTuplet:
        return _parseTupletStatement();
      case TunnerDslTokenType.keywordVel:
        return _parseVelStatement();
      case TunnerDslTokenType.semicolon:
        _advance();
        return null;
      default:
        _error(token, 'Instruccion no valida o palabra clave esperada.');
        _advance();
        return null;
    }
  }

  TunnerStatementNode _parseTempoStatement() {
    _consume(TunnerDslTokenType.keywordTempo, "Se esperaba 'tempo'.");
    final numToken = _consume(
      TunnerDslTokenType.number,
      'Se esperaba el valor numerico de BPM despues de tempo.',
    );
    _consume(
      TunnerDslTokenType.semicolon,
      "Se esperaba ';' al final de la sentencia tempo.",
    );

    final bpm = (numToken.literal is num)
        ? (numToken.literal as num).toDouble()
        : 120.0;
    return TempoStatementNode(bpm);
  }

  TunnerStatementNode _parseChannelStatement() {
    _consume(TunnerDslTokenType.keywordChannel, "Se esperaba 'channel'.");
    final idToken = _consume(
      TunnerDslTokenType.identifier,
      'Se esperaba el nombre del canal.',
    );
    _consume(
      TunnerDslTokenType.semicolon,
      "Se esperaba ';' al final de la declaracion de canal.",
    );
    return ChannelDeclNode(idToken.lexeme);
  }

  String _parseEndpoint() {
    final base = _consume(
      TunnerDslTokenType.atIdentifier,
      "Se esperaba el nodo '@target'.",
    );
    if (_match(TunnerDslTokenType.dot)) {
      final port = _consume(
        TunnerDslTokenType.identifier,
        "Se esperaba el puerto despues de '.'.",
      );
      return '${base.lexeme}.${port.lexeme}';
    }
    return base.lexeme;
  }

  TunnerStatementNode _parseConnectStatement() {
    _consume(TunnerDslTokenType.keywordConnect, "Se esperaba 'connect'.");
    final source = _parseEndpoint();
    _consume(TunnerDslTokenType.arrow, "Se esperaba el operador '->'.");
    final destination = _parseEndpoint();
    _consume(
      TunnerDslTokenType.semicolon,
      "Se esperaba ';' al final de connect.",
    );
    return ConnectStatementNode(source: source, destination: destination);
  }

  TunnerStatementNode _parseSetStatement() {
    _consume(TunnerDslTokenType.keywordSet, "Se esperaba 'set'.");
    final targetToken = _consume(
      TunnerDslTokenType.atIdentifier,
      "Se esperaba el objetivo '@target'.",
    );
    final String target;
    final String parameter;
    final dotIdx = targetToken.lexeme.indexOf('.');
    if (dotIdx > 0 && dotIdx < targetToken.lexeme.length - 1) {
      target = targetToken.lexeme.substring(0, dotIdx);
      parameter = targetToken.lexeme.substring(dotIdx + 1);
    } else {
      _consume(TunnerDslTokenType.dot, "Se esperaba '.' despues del objetivo.");
      final paramToken = _consume(
        TunnerDslTokenType.identifier,
        'Se esperaba el nombre del parametro.',
      );
      target = targetToken.lexeme;
      parameter = paramToken.lexeme;
    }
    _consume(TunnerDslTokenType.equals, "Se esperaba '=' en sentencia set.");

    dynamic value;
    final valToken = _advance();
    if (valToken.type == TunnerDslTokenType.number) {
      value = valToken.literal;
    } else if (valToken.type == TunnerDslTokenType.string) {
      value = valToken.literal;
    } else if (valToken.type == TunnerDslTokenType.identifier) {
      value = valToken.lexeme;
    } else {
      value = valToken.lexeme;
    }

    String? unit;
    if (_peek().type == TunnerDslTokenType.identifier) {
      unit = _advance().lexeme;
    }

    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");
    return SetParamStatementNode(
      target: target,
      parameter: parameter,
      value: value,
      unit: unit,
    );
  }

  TunnerStatementNode _parseNoteStatement() {
    _consume(TunnerDslTokenType.keywordNote, "Se esperaba 'note'.");
    final pitchToken = _consume(
      TunnerDslTokenType.identifier,
      'Se esperaba la nota tonal.',
    );
    final durToken = _consumeDurationFraction(
      'Se esperaba la fraccion de duracion.',
    );

    bool tied = false;
    if (_match(TunnerDslTokenType.tilde)) {
      tied = true;
    }

    final articulations = <String>[];
    while (_peek().type == TunnerDslTokenType.identifier) {
      articulations.add(_advance().lexeme);
    }

    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");

    return NoteStatementNode(
      pitch: pitchToken.lexeme,
      durationFraction: durToken.lexeme,
      tied: tied,
      articulations: articulations,
    );
  }

  TunnerStatementNode _parseChordStatement() {
    _consume(TunnerDslTokenType.keywordChord, "Se esperaba 'chord'.");
    _consume(TunnerDslTokenType.leftBracket, "Se esperaba '['.");

    final pitches = <String>[];
    if (!_check(TunnerDslTokenType.rightBracket)) {
      do {
        final p = _consume(
          TunnerDslTokenType.identifier,
          'Se esperaba nota en acorde.',
        );
        pitches.add(p.lexeme);
      } while (_match(TunnerDslTokenType.comma));
    }

    _consume(TunnerDslTokenType.rightBracket, "Se esperaba ']'.");
    final durToken = _consumeDurationFraction('Se esperaba duracion.');
    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");

    return ChordStatementNode(
      pitches: pitches,
      durationFraction: durToken.lexeme,
    );
  }

  TunnerStatementNode _parseRestStatement() {
    _consume(TunnerDslTokenType.keywordRest, "Se esperaba 'rest'.");
    final durToken = _consumeDurationFraction(
      'Se esperaba duracion de silencio.',
    );
    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");
    return RestStatementNode(durToken.lexeme);
  }

  TunnerStatementNode _parseTransportStatement() {
    final token = _advance();
    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");
    return TransportStatementNode(token.lexeme);
  }

  TunnerStatementNode _parseLoopStatement() {
    _consume(TunnerDslTokenType.keywordLoop, "Se esperaba 'loop'.");
    final countToken = _consume(
      TunnerDslTokenType.number,
      'Se esperaba conteo.',
    );
    _consume(TunnerDslTokenType.leftBrace, "Se esperaba '{'.");

    final body = <TunnerStatementNode>[];
    while (!_check(TunnerDslTokenType.rightBrace) && !_isAtEnd()) {
      final stmt = _parseStatement();
      if (stmt != null) body.add(stmt);
    }
    _consume(TunnerDslTokenType.rightBrace, "Se esperaba '}'.");
    return LoopStatementNode(
      count: (countToken.literal is num)
          ? (countToken.literal as num).toInt()
          : 1,
      body: body,
    );
  }

  TunnerStatementNode _parseTrackStatement() {
    _consume(TunnerDslTokenType.keywordTrack, "Se esperaba 'track'.");
    final nameToken = _consume(
      TunnerDslTokenType.identifier,
      'Se esperaba nombre de pista.',
    );
    _consume(TunnerDslTokenType.leftBrace, "Se esperaba '{'.");

    final body = <TunnerStatementNode>[];
    while (!_check(TunnerDslTokenType.rightBrace) && !_isAtEnd()) {
      final stmt = _parseStatement();
      if (stmt != null) body.add(stmt);
    }
    _consume(TunnerDslTokenType.rightBrace, "Se esperaba '}'.");
    return TrackStatementNode(name: nameToken.lexeme, body: body);
  }

  TunnerStatementNode _parseKeyStatement() {
    _consume(TunnerDslTokenType.keywordKey, "Se esperaba 'key'.");
    final rootToken = _consume(
      TunnerDslTokenType.identifier,
      'Se esperaba raiz de tonalidad.',
    );
    String mode = '';
    if (_peek().type == TunnerDslTokenType.identifier) {
      mode = ' ${_advance().lexeme}';
    }
    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");
    return KeyStatementNode('${rootToken.lexeme}$mode');
  }

  TunnerStatementNode _parseMeterStatement() {
    _consume(TunnerDslTokenType.keywordMeter, "Se esperaba 'meter'.");
    final meterToken = _consumeDurationFraction(
      'Se esperaba fraccion de compas.',
    );
    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");
    return MeterStatementNode(meterToken.lexeme);
  }

  TunnerStatementNode _parseVoiceStatement() {
    _consume(TunnerDslTokenType.keywordVoice, "Se esperaba 'voice'.");
    final nameToken = _consume(
      TunnerDslTokenType.identifier,
      'Se esperaba nombre de voz.',
    );
    _consume(TunnerDslTokenType.leftBrace, "Se esperaba '{'.");

    final body = <TunnerStatementNode>[];
    while (!_check(TunnerDslTokenType.rightBrace) && !_isAtEnd()) {
      final stmt = _parseStatement();
      if (stmt != null) body.add(stmt);
    }
    _consume(TunnerDslTokenType.rightBrace, "Se esperaba '}'.");
    return VoiceStatementNode(name: nameToken.lexeme, body: body);
  }

  TunnerStatementNode _parseTupletStatement() {
    _consume(TunnerDslTokenType.keywordTuplet, "Se esperaba 'tuplet'.");
    final ratioToken = _consumeDurationFraction(
      'Se esperaba fraccion de tresillo/tuplet.',
    );
    _consume(TunnerDslTokenType.leftBrace, "Se esperaba '{'.");

    final body = <TunnerStatementNode>[];
    while (!_check(TunnerDslTokenType.rightBrace) && !_isAtEnd()) {
      final stmt = _parseStatement();
      if (stmt != null) body.add(stmt);
    }
    _consume(TunnerDslTokenType.rightBrace, "Se esperaba '}'.");
    return TupletStatementNode(ratio: ratioToken.lexeme, body: body);
  }

  TunnerStatementNode _parseVelStatement() {
    _consume(TunnerDslTokenType.keywordVel, "Se esperaba 'vel'.");
    final numToken = _consume(
      TunnerDslTokenType.number,
      'Se esperaba valor numerico de velocidad.',
    );
    _consume(TunnerDslTokenType.semicolon, "Se esperaba ';'.");
    final vel = (numToken.literal is num)
        ? (numToken.literal as num).toInt()
        : 80;
    return VelStatementNode(vel);
  }

  TunnerDslToken _consume(TunnerDslTokenType type, String message) {
    if (_check(type)) return _advance();
    final token = _peek();
    _error(token, message);
    throw FormatException(message);
  }

  TunnerDslToken _consumeDurationFraction(String message) {
    if (_check(TunnerDslTokenType.fraction)) {
      return _advance();
    }
    if (_check(TunnerDslTokenType.number)) {
      return _advance();
    }
    final token = _peek();
    _error(token, message);
    throw FormatException(message);
  }

  bool _match(TunnerDslTokenType type) {
    if (_check(type)) {
      _advance();
      return true;
    }
    return false;
  }

  bool _check(TunnerDslTokenType type) {
    if (_isAtEnd()) return false;
    return _peek().type == type;
  }

  TunnerDslToken _advance() {
    if (!_isAtEnd()) _current++;
    return _previous();
  }

  bool _isAtEnd() => _peek().type == TunnerDslTokenType.eof;

  TunnerDslToken _peek() => _tokens[_current];

  TunnerDslToken _previous() => _tokens[_current - 1];

  void _error(TunnerDslToken token, String message) {
    _diagnostics.add(
      TunnerDslDiagnostic.error(
        message,
        line: token.line,
        column: token.column,
      ),
    );
  }

  void _synchronize() {
    _advance();
    while (!_isAtEnd()) {
      if (_previous().type == TunnerDslTokenType.semicolon) return;
      switch (_peek().type) {
        case TunnerDslTokenType.keywordTempo:
        case TunnerDslTokenType.keywordChannel:
        case TunnerDslTokenType.keywordNote:
        case TunnerDslTokenType.keywordChord:
        case TunnerDslTokenType.keywordRest:
        case TunnerDslTokenType.keywordTrack:
        case TunnerDslTokenType.keywordVoice:
          return;
        default:
          _advance();
      }
    }
  }
}
