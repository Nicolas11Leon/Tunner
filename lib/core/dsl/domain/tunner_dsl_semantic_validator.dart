import '../../domain/theory/pitch_converter.dart';
import 'tunner_ast_node.dart';
import 'tunner_dsl_diagnostic.dart';

class TunnerDslSemanticValidator
    implements TunnerAstVisitor<void, List<TunnerDslDiagnostic>> {
  TunnerDslValidationResult validate(ProgramNode program) {
    final diagnostics = <TunnerDslDiagnostic>[];
    for (final stmt in program.statements) {
      stmt.accept(this, diagnostics);
    }
    return TunnerDslValidationResult(diagnostics: diagnostics);
  }

  @override
  void visitProgram(ProgramNode node, List<TunnerDslDiagnostic> context) {
    for (final stmt in node.statements) {
      stmt.accept(this, context);
    }
  }

  @override
  void visitTempo(TempoStatementNode node, List<TunnerDslDiagnostic> context) {
    if (node.bpm <= 0) {
      context.add(
        TunnerDslDiagnostic.error(
          'El tempo BPM debe ser mayor que cero: ${node.bpm}',
          line: 1,
          column: 1,
        ),
      );
    }
  }

  @override
  void visitChannelDecl(
    ChannelDeclNode node,
    List<TunnerDslDiagnostic> context,
  ) {
    if (node.channelName.isEmpty) {
      context.add(
        TunnerDslDiagnostic.error(
          'El nombre del canal no puede estar vacio.',
          line: 1,
          column: 1,
        ),
      );
    }
  }

  @override
  void visitConnect(
    ConnectStatementNode node,
    List<TunnerDslDiagnostic> context,
  ) {
    if (node.source.isEmpty || node.destination.isEmpty) {
      context.add(
        TunnerDslDiagnostic.error(
          'Conexion incompleta entre origen y destino.',
          line: 1,
          column: 1,
        ),
      );
    }
  }

  @override
  void visitSetParam(
    SetParamStatementNode node,
    List<TunnerDslDiagnostic> context,
  ) {
    if (node.target.isEmpty || node.parameter.isEmpty) {
      context.add(
        TunnerDslDiagnostic.error(
          'Parametro o objetivo invalido en sentencia set.',
          line: 1,
          column: 1,
        ),
      );
    }
  }

  @override
  void visitNote(NoteStatementNode node, List<TunnerDslDiagnostic> context) {
    if (node.pitch != 'rest' && node.pitch != '--') {
      final parsed = PitchConverter.tryParse(node.pitch);
      if (parsed == null) {
        context.add(
          TunnerDslDiagnostic.error(
            'Altura de nota invalida o no reconocida: ${node.pitch}',
            line: 1,
            column: 1,
          ),
        );
      }
    }
    _validateDurationFraction(node.durationFraction, context);
  }

  @override
  void visitChord(ChordStatementNode node, List<TunnerDslDiagnostic> context) {
    for (final p in node.pitches) {
      final parsed = PitchConverter.tryParse(p);
      if (parsed == null) {
        context.add(
          TunnerDslDiagnostic.error(
            'Altura de acorde invalida o no reconocida: $p',
            line: 1,
            column: 1,
          ),
        );
      }
    }
    _validateDurationFraction(node.durationFraction, context);
  }

  @override
  void visitRest(RestStatementNode node, List<TunnerDslDiagnostic> context) {
    _validateDurationFraction(node.durationFraction, context);
  }

  @override
  void visitTransport(
    TransportStatementNode node,
    List<TunnerDslDiagnostic> context,
  ) {}

  @override
  void visitLoop(LoopStatementNode node, List<TunnerDslDiagnostic> context) {
    if (node.count <= 0) {
      context.add(
        TunnerDslDiagnostic.error(
          'El conteo del bucle debe ser positivo: ${node.count}',
          line: 1,
          column: 1,
        ),
      );
    }
    for (final stmt in node.body) {
      stmt.accept(this, context);
    }
  }

  @override
  void visitTrack(TrackStatementNode node, List<TunnerDslDiagnostic> context) {
    if (node.name.isEmpty) {
      context.add(
        TunnerDslDiagnostic.error(
          'El nombre de la pista no puede estar vacio.',
          line: 1,
          column: 1,
        ),
      );
    }
    for (final stmt in node.body) {
      stmt.accept(this, context);
    }
  }

  @override
  void visitKey(KeyStatementNode node, List<TunnerDslDiagnostic> context) {
    if (node.keyName.isEmpty) {
      context.add(
        TunnerDslDiagnostic.error(
          'La tonalidad (key) no puede estar vacia.',
          line: 1,
          column: 1,
        ),
      );
    }
  }

  @override
  void visitMeter(MeterStatementNode node, List<TunnerDslDiagnostic> context) {
    _validateDurationFraction(node.meterValue, context);
  }

  @override
  void visitVoice(VoiceStatementNode node, List<TunnerDslDiagnostic> context) {
    if (node.name.isEmpty) {
      context.add(
        TunnerDslDiagnostic.error(
          'El nombre de la voz no puede estar vacio.',
          line: 1,
          column: 1,
        ),
      );
    }
    for (final stmt in node.body) {
      stmt.accept(this, context);
    }
  }

  @override
  void visitTuplet(
    TupletStatementNode node,
    List<TunnerDslDiagnostic> context,
  ) {
    _validateDurationFraction(node.ratio, context);
    for (final stmt in node.body) {
      stmt.accept(this, context);
    }
  }

  @override
  void visitVel(VelStatementNode node, List<TunnerDslDiagnostic> context) {
    if (node.velocity < 0 || node.velocity > 127) {
      context.add(
        TunnerDslDiagnostic.error(
          'La velocidad MIDI (vel) debe estar entre 0 y 127: ${node.velocity}',
          line: 1,
          column: 1,
        ),
      );
    }
  }

  void _validateDurationFraction(
    String fraction,
    List<TunnerDslDiagnostic> context,
  ) {
    final parts = fraction.split('/');
    if (parts.length != 2) {
      context.add(
        TunnerDslDiagnostic.error(
          'Formato de duracion o fraccion invalido: $fraction',
          line: 1,
          column: 1,
        ),
      );
      return;
    }
    final num = int.tryParse(parts[0].trim());
    final den = int.tryParse(parts[1].trim());

    if (num == null || den == null) {
      context.add(
        TunnerDslDiagnostic.error(
          'Fraccion no numerica: $fraction',
          line: 1,
          column: 1,
        ),
      );
      return;
    }
    if (den == 0) {
      context.add(
        TunnerDslDiagnostic.error(
          'Duracion invalida con denominador cero (1/0 o similar): $fraction',
          line: 1,
          column: 1,
        ),
      );
      return;
    }
    if (num < 0 || den < 0) {
      context.add(
        TunnerDslDiagnostic.error(
          'Duracion o fraccion negativa no permitida: $fraction',
          line: 1,
          column: 1,
        ),
      );
    }
  }
}

class TunnerDslValidationResult {
  final List<TunnerDslDiagnostic> diagnostics;

  const TunnerDslValidationResult({required this.diagnostics});

  bool get hasErrors =>
      diagnostics.any((d) => d.severity == TunnerDslDiagnosticSeverity.error);
  bool get isSuccess => !hasErrors;
}
