import '../../domain/theory/theory.dart';
import 'tunner_ast_node.dart';

class TunnerDslCompiler implements TunnerAstVisitor<void, DslCompilerContext> {
  FullSongScore compile(ProgramNode program) {
    final context = DslCompilerContext();
    for (final stmt in program.statements) {
      stmt.accept(this, context);
    }

    final metadata = SongMetadata(
      title: context.title,
      initialTempo: context.bpm,
    );
    final parts = context.parts.isNotEmpty
        ? context.parts
        : [
            Part(
              id: 'p1',
              instrumentId: 'default_synth',
              gmProgram: 0,
              bank: 0,
              channel: 0,
              staves: const [StaveConfig(clef: ClefType.treble, lineCount: 5)],
              transposition: Interval.unison,
              range: Range(
                minPitch: SpelledPitch.parse('C2'),
                maxPitch: SpelledPitch.parse('C7'),
              ),
            ),
          ];

    final measures = context.measures.isNotEmpty
        ? context.measures
        : [
            TheoryMeasure(
              measureNumber: 1,
              timeSignature: context.timeSignature,
              voices: {
                1: [
                  ExpressiveNote(
                    pitch: SpelledPitch.parse('C4'),
                    duration: MusicalDuration.quarter,
                    voice: 1,
                  ),
                ],
              },
            ),
          ];

    return FullSongScore(
      metadata: metadata,
      parts: parts,
      measures: measures,
      form: const SongForm(sections: []),
      chordTrack: const ChordTrack(entries: {}),
    );
  }

  @override
  void visitProgram(ProgramNode node, DslCompilerContext context) {
    for (final stmt in node.statements) {
      stmt.accept(this, context);
    }
  }

  @override
  void visitTempo(TempoStatementNode node, DslCompilerContext context) {
    context.bpm = node.bpm;
  }

  @override
  void visitChannelDecl(ChannelDeclNode node, DslCompilerContext context) {
    context.parts.add(
      Part(
        id: node.channelName,
        instrumentId: node.channelName,
        gmProgram: 0,
        bank: 0,
        channel: context.parts.length,
        staves: const [StaveConfig(clef: ClefType.treble, lineCount: 5)],
        transposition: Interval.unison,
        range: Range(
          minPitch: SpelledPitch.parse('C2'),
          maxPitch: SpelledPitch.parse('C7'),
        ),
      ),
    );
  }

  @override
  void visitConnect(ConnectStatementNode node, DslCompilerContext context) {}

  @override
  void visitSetParam(SetParamStatementNode node, DslCompilerContext context) {
    if (node.parameter == 'title' && node.value is String) {
      context.title = node.value as String;
    }
  }

  @override
  void visitNote(NoteStatementNode node, DslCompilerContext context) {
    final sp = node.pitch == 'rest' || node.pitch == '--'
        ? null
        : SpelledPitch.tryParse(node.pitch);
    final dur = _parseMusicalDuration(node.durationFraction);

    final note = ExpressiveNote(
      pitch: sp,
      duration: dur,
      voice: context.currentVoice,
      velocity: context.currentVelocity,
      tie: node.tied
          ? const NoteTie(start: true, stop: false)
          : const NoteTie(),
      articulations: node.articulations,
    );

    _addNoteToCurrentMeasure(note, context);
  }

  @override
  void visitChord(ChordStatementNode node, DslCompilerContext context) {
    final dur = _parseMusicalDuration(node.durationFraction);
    if (node.pitches.isNotEmpty) {
      final sp = SpelledPitch.tryParse(node.pitches.first);
      final note = ExpressiveNote(
        pitch: sp,
        duration: dur,
        voice: context.currentVoice,
        velocity: context.currentVelocity,
      );
      _addNoteToCurrentMeasure(note, context);
    }
  }

  @override
  void visitRest(RestStatementNode node, DslCompilerContext context) {
    final dur = _parseMusicalDuration(node.durationFraction);
    final note = ExpressiveNote(
      pitch: null,
      duration: dur,
      voice: context.currentVoice,
    );
    _addNoteToCurrentMeasure(note, context);
  }

  @override
  void visitTransport(
    TransportStatementNode node,
    DslCompilerContext context,
  ) {}

  @override
  void visitLoop(LoopStatementNode node, DslCompilerContext context) {
    for (int i = 0; i < node.count; i++) {
      for (final stmt in node.body) {
        stmt.accept(this, context);
      }
    }
  }

  @override
  void visitTrack(TrackStatementNode node, DslCompilerContext context) {
    context.currentTrack = node.name;
    for (final stmt in node.body) {
      stmt.accept(this, context);
    }
    context.currentTrack = null;
  }

  @override
  void visitKey(KeyStatementNode node, DslCompilerContext context) {
    context.keyName = node.keyName;
  }

  @override
  void visitMeter(MeterStatementNode node, DslCompilerContext context) {
    final parts = node.meterValue.split('/');
    if (parts.length == 2) {
      final num = int.tryParse(parts[0].trim()) ?? 4;
      final den = int.tryParse(parts[1].trim()) ?? 4;
      context.timeSignature = TimeSignature(num, den);
    }
  }

  @override
  void visitVoice(VoiceStatementNode node, DslCompilerContext context) {
    context.currentVoice = context.voiceMap.putIfAbsent(
      node.name,
      () => context.voiceMap.length + 1,
    );
    for (final stmt in node.body) {
      stmt.accept(this, context);
    }
    context.currentVoice = 1;
  }

  @override
  void visitTuplet(TupletStatementNode node, DslCompilerContext context) {
    for (final stmt in node.body) {
      stmt.accept(this, context);
    }
  }

  @override
  void visitVel(VelStatementNode node, DslCompilerContext context) {
    context.currentVelocity = node.velocity;
  }

  MusicalDuration _parseMusicalDuration(String frac) {
    switch (frac) {
      case '1/1':
        return MusicalDuration.whole;
      case '1/2':
        return MusicalDuration.half;
      case '1/4':
        return MusicalDuration.quarter;
      case '1/8':
        return MusicalDuration.eighth;
      case '1/16':
        return MusicalDuration.sixteenth;
      default:
        return MusicalDuration.quarter;
    }
  }

  void _addNoteToCurrentMeasure(
    ExpressiveNote note,
    DslCompilerContext context,
  ) {
    if (context.measures.isEmpty) {
      context.measures.add(
        TheoryMeasure(
          measureNumber: 1,
          timeSignature: context.timeSignature,
          voices: {
            note.voice: [note],
          },
        ),
      );
      return;
    }

    final lastMeasure = context.measures.last;
    final voicesMap = Map<int, List<ExpressiveNote>>.from(lastMeasure.voices);
    final voiceNotes = List<ExpressiveNote>.from(voicesMap[note.voice] ?? []);
    voiceNotes.add(note);
    voicesMap[note.voice] = voiceNotes;

    context.measures[context.measures.length - 1] = TheoryMeasure(
      measureNumber: lastMeasure.measureNumber,
      timeSignature: lastMeasure.timeSignature,
      voices: voicesMap,
    );
  }
}

class DslCompilerContext {
  double bpm = 120.0;
  String title = 'Tunner Song';
  TimeSignature timeSignature = TimeSignature(4, 4);
  String? currentTrack;
  int currentVoice = 1;
  int currentVelocity = 80;
  String? keyName;
  final Map<String, int> voiceMap = {};
  final List<Part> parts = [];
  final List<TheoryMeasure> measures = [];
}
