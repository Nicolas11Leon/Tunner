import 'dart:convert';
import 'dart:typed_data';

/// Expected semantic properties of a single note or rest within a corpus piece.
///
/// For transposing parts (`P24`–`P26`):
/// - [spelledNoteName] and [midiPitch] represent the **concert (sounding)** pitch
///   stored in [HierarchicalScore] and MIDI.
/// - [writtenNoteName] (when present) represents the **written** pitch
///   notated in MusicXML before applying `<transpose>`.
class CorpusNoteSpec {
  final int measureIndex;
  final double startQuarter;
  final double durationQuarters;

  /// Concert (sounding) spelled note name stored in [HierarchicalScore].
  final String? spelledNoteName;

  /// Written spelled note name for transposing parts (e.g. `Do4` for Bb Clarinet).
  final String? writtenNoteName;

  /// Concert (sounding) MIDI pitch.
  final int? midiPitch;
  final bool isRest;
  final bool isTiedStart;
  final bool isTiedStop;
  final int voice;
  final int staff;
  final bool isPercussion;
  final int? velocity;

  const CorpusNoteSpec({
    required this.measureIndex,
    required this.startQuarter,
    required this.durationQuarters,
    this.spelledNoteName,
    this.writtenNoteName,
    this.midiPitch,
    this.isRest = false,
    this.isTiedStart = false,
    this.isTiedStop = false,
    this.voice = 1,
    this.staff = 1,
    this.isPercussion = false,
    this.velocity,
  });
}

/// Expected tempo event at a specific measure index.
class CorpusTempoSpec {
  final int measureIndex;
  final int bpm;

  const CorpusTempoSpec({required this.measureIndex, required this.bpm});
}

/// Expected dynamic marking at a specific measure and beat offset.
class CorpusDynamicSpec {
  final int measureIndex;
  final double startQuarter;
  final String marking;
  final int midiVelocity;

  const CorpusDynamicSpec({
    required this.measureIndex,
    required this.startQuarter,
    required this.marking,
    required this.midiVelocity,
  });
}

/// Expected measure metadata and contents for semantic validation.
///
/// For transposing parts (`P24`–`P26`):
/// - [keyFifths] represents the **concert (sounding)** key signature stored in
///   `MeasureEntity.keySignatureFifths` and MIDI.
/// - [writtenKeyFifths] (when present) represents the **written** key signature
///   in MusicXML `<attributes><key><fifths>`.
class CorpusMeasureSpec {
  final int index;
  final int beats;
  final int beatType;

  /// Concert (sounding) key signature in fifths (`-7..7`).
  final int keyFifths;

  /// Written key signature in fifths (`-7..7`) for transposing MusicXML parts.
  final int? writtenKeyFifths;

  const CorpusMeasureSpec({
    required this.index,
    required this.beats,
    required this.beatType,
    required this.keyFifths,
    this.writtenKeyFifths,
  });
}

/// Complete semantic expectation for a minimal corpus piece.
class CorpusExpectation {
  final int initialBpm;
  final List<CorpusTempoSpec> tempoMap;
  final List<CorpusMeasureSpec> measures;
  final List<CorpusNoteSpec> notes;
  final List<CorpusDynamicSpec> dynamics;
  final int staffCount;
  final bool hasTuplets;
  final bool hasTies;
  final bool isTransposing;

  /// MusicXML `<transpose><diatonic>` step offset (written -> sounding).
  final int transposeDiatonic;

  /// MusicXML `<transpose><chromatic>` semitone offset (written -> sounding).
  final int transposeChromatic;
  final bool isPercussion;
  final int? expectedMidiChannel;

  const CorpusExpectation({
    required this.initialBpm,
    required this.tempoMap,
    required this.measures,
    required this.notes,
    this.dynamics = const [],
    this.staffCount = 1,
    this.hasTuplets = false,
    this.hasTies = false,
    this.isTransposing = false,
    this.transposeDiatonic = 0,
    this.transposeChromatic = 0,
    this.isPercussion = false,
    this.expectedMidiChannel,
  });
}

/// A single canonical minimal musical piece in the roundtrip corpus (`P01`..`P30`).
class CorpusPiece {
  final String id;
  final String title;
  final String category;
  final String musicXmlInput;
  final Uint8List midiInput;
  final String abcInput;
  final CorpusExpectation expected;

  const CorpusPiece({
    required this.id,
    required this.title,
    required this.category,
    required this.musicXmlInput,
    required this.midiInput,
    required this.abcInput,
    required this.expected,
  });
}

/// Catalog of 30 minimal notation roundtrip corpus pieces (`P01` to `P30`).
class NotationCorpusCatalog {
  const NotationCorpusCatalog._();

  static final List<CorpusPiece> pieces = [
    // P01-P04: Escalas con sostenidos (G, D, A, E)
    _buildScalePiece(
      id: 'P01',
      title: 'Escala Sol Mayor',
      category: 'Escalas con sostenidos',
      fifths: 1,
      abcKey: 'G',
      midiPitches: [67, 69, 71, 72, 74, 76, 78, 79],
      spelledNames: ['Sol4', 'La4', 'Si4', 'Do5', 'Re5', 'Mi5', 'Fa#5', 'Sol5'],
      xmlSteps: [
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', 0, 4, null),
        ('C', 0, 5, null),
        ('D', 0, 5, null),
        ('E', 0, 5, null),
        ('F', 1, 5, 'sharp'),
        ('G', 0, 5, null),
      ],
      abcBars: ['G A B c', 'd e f g'],
    ),
    _buildScalePiece(
      id: 'P02',
      title: 'Escala Re Mayor',
      category: 'Escalas con sostenidos',
      fifths: 2,
      abcKey: 'D',
      midiPitches: [62, 64, 66, 67, 69, 71, 73, 74],
      spelledNames: ['Re4', 'Mi4', 'Fa#4', 'Sol4', 'La4', 'Si4', 'Do#5', 'Re5'],
      xmlSteps: [
        ('D', 0, 4, null),
        ('E', 0, 4, null),
        ('F', 1, 4, 'sharp'),
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', 0, 4, null),
        ('C', 1, 5, 'sharp'),
        ('D', 0, 5, null),
      ],
      abcBars: ['D E F G', 'A B c d'],
    ),
    _buildScalePiece(
      id: 'P03',
      title: 'Escala La Mayor',
      category: 'Escalas con sostenidos',
      fifths: 3,
      abcKey: 'A',
      midiPitches: [57, 59, 61, 62, 64, 66, 68, 69],
      spelledNames: [
        'La3',
        'Si3',
        'Do#4',
        'Re4',
        'Mi4',
        'Fa#4',
        'Sol#4',
        'La4',
      ],
      xmlSteps: [
        ('A', 0, 3, null),
        ('B', 0, 3, null),
        ('C', 1, 4, 'sharp'),
        ('D', 0, 4, null),
        ('E', 0, 4, null),
        ('F', 1, 4, 'sharp'),
        ('G', 1, 4, 'sharp'),
        ('A', 0, 4, null),
      ],
      abcBars: ['A, B, C D', 'E F G A'],
    ),
    _buildScalePiece(
      id: 'P04',
      title: 'Escala Mi Mayor',
      category: 'Escalas con sostenidos',
      fifths: 4,
      abcKey: 'E',
      midiPitches: [64, 66, 68, 69, 71, 73, 75, 76],
      spelledNames: [
        'Mi4',
        'Fa#4',
        'Sol#4',
        'La4',
        'Si4',
        'Do#5',
        'Re#5',
        'Mi5',
      ],
      xmlSteps: [
        ('E', 0, 4, null),
        ('F', 1, 4, 'sharp'),
        ('G', 1, 4, 'sharp'),
        ('A', 0, 4, null),
        ('B', 0, 4, null),
        ('C', 1, 5, 'sharp'),
        ('D', 1, 5, 'sharp'),
        ('E', 0, 5, null),
      ],
      abcBars: ['E F G A', 'B c d e'],
    ),

    // P05-P08: Escalas con bemoles (F, Bb, Eb, Ab)
    _buildScalePiece(
      id: 'P05',
      title: 'Escala Fa Mayor',
      category: 'Escalas con bemoles',
      fifths: -1,
      abcKey: 'F',
      midiPitches: [65, 67, 69, 70, 72, 74, 76, 77],
      spelledNames: ['Fa4', 'Sol4', 'La4', 'Sib4', 'Do5', 'Re5', 'Mi5', 'Fa5'],
      xmlSteps: [
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', -1, 4, 'flat'),
        ('C', 0, 5, null),
        ('D', 0, 5, null),
        ('E', 0, 5, null),
        ('F', 0, 5, null),
      ],
      abcBars: ['F G A B', 'c d e f'],
    ),
    _buildScalePiece(
      id: 'P06',
      title: 'Escala Sib Mayor',
      category: 'Escalas con bemoles',
      fifths: -2,
      abcKey: 'Bb',
      midiPitches: [58, 60, 62, 63, 65, 67, 69, 70],
      spelledNames: [
        'Sib3',
        'Do4',
        'Re4',
        'Mib4',
        'Fa4',
        'Sol4',
        'La4',
        'Sib4',
      ],
      xmlSteps: [
        ('B', -1, 3, 'flat'),
        ('C', 0, 4, null),
        ('D', 0, 4, null),
        ('E', -1, 4, 'flat'),
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', 0, 4, null),
        ('B', -1, 4, 'flat'),
      ],
      abcBars: ['B, C D E', 'F G A B'],
    ),
    _buildScalePiece(
      id: 'P07',
      title: 'Escala Mib Mayor',
      category: 'Escalas con bemoles',
      fifths: -3,
      abcKey: 'Eb',
      midiPitches: [63, 65, 67, 68, 70, 72, 74, 75],
      spelledNames: [
        'Mib4',
        'Fa4',
        'Sol4',
        'Lab4',
        'Sib4',
        'Do5',
        'Re5',
        'Mib5',
      ],
      xmlSteps: [
        ('E', -1, 4, 'flat'),
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', -1, 4, 'flat'),
        ('B', -1, 4, 'flat'),
        ('C', 0, 5, null),
        ('D', 0, 5, null),
        ('E', -1, 5, 'flat'),
      ],
      abcBars: ['E F G A', 'B c d e'],
    ),
    _buildScalePiece(
      id: 'P08',
      title: 'Escala Lab Mayor',
      category: 'Escalas con bemoles',
      fifths: -4,
      abcKey: 'Ab',
      midiPitches: [56, 58, 60, 61, 63, 65, 67, 68],
      spelledNames: [
        'Lab3',
        'Sib3',
        'Do4',
        'Reb4',
        'Mib4',
        'Fa4',
        'Sol4',
        'Lab4',
      ],
      xmlSteps: [
        ('A', -1, 3, 'flat'),
        ('B', -1, 3, 'flat'),
        ('C', 0, 4, null),
        ('D', -1, 4, 'flat'),
        ('E', -1, 4, 'flat'),
        ('F', 0, 4, null),
        ('G', 0, 4, null),
        ('A', -1, 4, 'flat'),
      ],
      abcBars: ['A, B, C D', 'E F G A'],
    ),

    // P09-P10: Dobles alteraciones y becuadros
    _buildP09DoubleAccidentals(),
    _buildP10NaturalsAndMeasureAccidentals(),

    // P11-P13: Ligaduras intra/inter-compas
    _buildP11IntraMeasureTie(),
    _buildP12InterMeasureTie(),
    _buildP13ChainedTie(),

    // P14-P17: Compases compuestos e irregulares (6/8, 9/8, 5/4, 7/8)
    _buildP14Compound68(),
    _buildP15Compound98(),
    _buildP16Irregular54(),
    _buildP17Irregular78(),

    // P18-P20: Tresillos y cincillos
    _buildP18EighthTriplets(),
    _buildP19QuarterTriplets(),
    _buildP20SixteenthQuintuplets(),

    // P21-P23: Dos voces y acordes
    _buildP21TwoVoicesSingleStaff(),
    _buildP22ChordsTriadsAndSevenths(),
    _buildP23GrandStaffTwoStaves(),

    // P24-P26: Instrumentos transpositores (Bb, Eb, F)
    _buildP24TransposingBbClarinet(),
    _buildP25TransposingEbAltoSax(),
    _buildP26TransposingFHorn(),

    // P27-P28: Cambios de tempo y dinamicas
    _buildP27TempoChanges(),
    _buildP28DynamicsAndHairpin(),

    // P29-P30: Percusion Canal 10 y silencios con puntillo
    _buildP29PercussionChannel10(),
    _buildP30DottedRests(),
  ];

  // -------------------------------------------------------------------------
  // Piece Builders
  // -------------------------------------------------------------------------

  static CorpusPiece _buildScalePiece({
    required String id,
    required String title,
    required String category,
    required int fifths,
    required String abcKey,
    required List<int> midiPitches,
    required List<String> spelledNames,
    required List<(String step, int alter, int octave, String? accidental)>
    xmlSteps,
    required List<String> abcBars,
  }) {
    const bpm = 120;
    final notesXml = StringBuffer();
    for (int m = 0; m < 2; m++) {
      notesXml.writeln('    <measure number="${m + 1}">');
      if (m == 0) {
        notesXml.write(
          _xmlInitialAttributes(
            divisions: 4,
            fifths: fifths,
            beats: 4,
            beatType: 4,
            bpm: bpm,
          ),
        );
      }
      for (int i = 0; i < 4; i++) {
        final s = xmlSteps[m * 4 + i];
        notesXml.write(
          _xmlNote(
            step: s.$1,
            alter: s.$2,
            octave: s.$3,
            duration: 4,
            type: 'quarter',
            accidental: s.$4,
          ),
        );
      }
      notesXml.writeln('    </measure>');
    }

    final midiEvents = <_RawMidiMsg>[];
    for (int i = 0; i < midiPitches.length; i++) {
      final start = i * 480;
      midiEvents.add(_RawMidiMsg(start, [0x90, midiPitches[i], 96]));
      midiEvents.add(_RawMidiMsg(start + 480, [0x80, midiPitches[i], 0]));
    }

    final expectedNotes = <CorpusNoteSpec>[];
    for (int i = 0; i < 8; i++) {
      expectedNotes.add(
        CorpusNoteSpec(
          measureIndex: i ~/ 4,
          startQuarter: (i % 4).toDouble(),
          durationQuarters: 1.0,
          spelledNoteName: spelledNames[i],
          midiPitch: midiPitches[i],
        ),
      );
    }

    return CorpusPiece(
      id: id,
      title: title,
      category: category,
      musicXmlInput: _wrapMusicXml(
        title: title,
        measuresBody: notesXml.toString(),
      ),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, fifths)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: abcKey,
        body: '${abcBars[0]} | ${abcBars[1]} |]',
      ),
      expected: CorpusExpectation(
        initialBpm: bpm,
        tempoMap: const [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: fifths),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: fifths),
        ],
        notes: expectedNotes,
      ),
    );
  }

  static CorpusPiece _buildP09DoubleAccidentals() {
    const title = 'Dobles Alteraciones';
    const bpm = 100;
    // Measure 1: F##4 (67), G4 (67), Bbb4 (69), A4 (69)
    // Measure 2: C##5 (74), D5 (74), Ebb4 (62), E4 (64)
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'F', alter: 2, octave: 4, duration: 4, type: 'quarter', accidental: 'double-sharp')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'B', alter: -2, octave: 4, duration: 4, type: 'quarter', accidental: 'flat-flat')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${_xmlNote(step: 'C', alter: 2, octave: 5, duration: 4, type: 'quarter', accidental: 'double-sharp')}${_xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: -2, octave: 4, duration: 4, type: 'quarter', accidental: 'flat-flat')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', accidental: 'natural')}    </measure>
''';
    const pitches = [67, 67, 69, 69, 74, 74, 62, 64];
    const names = [
      'Fa##4',
      'Sol4',
      'Sibb4',
      'La4',
      'Do##5',
      'Re5',
      'Mibb4',
      'Mi4',
    ];
    return CorpusPiece(
      id: 'P09',
      title: title,
      category: 'Dobles alteraciones y becuadros',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: 0,
        pitches: pitches,
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: '^^F G __B A | ^^c d __E =E |]',
      ),
      expected: CorpusExpectation(
        initialBpm: bpm,
        tempoMap: const [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: const [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: 0),
        ],
        notes: [
          for (int i = 0; i < 8; i++)
            CorpusNoteSpec(
              measureIndex: i ~/ 4,
              startQuarter: (i % 4).toDouble(),
              durationQuarters: 1.0,
              spelledNoteName: names[i],
              midiPitch: pitches[i],
            ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP10NaturalsAndMeasureAccidentals() {
    const title = 'Becuadros y Persistencia en Compas';
    const bpm = 100;
    // Key F (-1):
    // m1: Bb4 (70), B4 natural (71), B4 (implicit natural -> 71!), A4 (69)
    // m2: F#4 (66), F#4 (implicit sharp -> 66!), F4 natural (65), G4 (67)
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: -1, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'B', alter: -1, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter', accidental: 'natural')}${_xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${_xmlNote(step: 'F', alter: 1, octave: 4, duration: 4, type: 'quarter', accidental: 'sharp')}${_xmlNote(step: 'F', alter: 1, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', accidental: 'natural')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    const pitches = [70, 71, 71, 69, 66, 66, 65, 67];
    const names = ['Sib4', 'Si4', 'Si4', 'La4', 'Fa#4', 'Fa#4', 'Fa4', 'Sol4'];
    return CorpusPiece(
      id: 'P10',
      title: title,
      category: 'Dobles alteraciones y becuadros',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -1,
        pitches: pitches,
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'F',
        body: 'B =B B A | ^F F =F G |]',
      ),
      expected: CorpusExpectation(
        initialBpm: bpm,
        tempoMap: const [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: const [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: -1),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: -1),
        ],
        notes: [
          for (int i = 0; i < 8; i++)
            CorpusNoteSpec(
              measureIndex: i ~/ 4,
              startQuarter: (i % 4).toDouble(),
              durationQuarters: 1.0,
              spelledNoteName: names[i],
              midiPitch: pitches[i],
            ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP11IntraMeasureTie() {
    const title = 'Ligadura Intra-Compas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStop: true)}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      _RawMidiMsg(0, [0x90, 60, 96]),
      _RawMidiMsg(960, [0x80, 60, 0]),
      _RawMidiMsg(960, [0x90, 64, 96]),
      _RawMidiMsg(1920, [0x80, 64, 0]),
    ];
    return CorpusPiece(
      id: 'P11',
      title: title,
      category: 'Ligaduras intra/inter-compas',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'C- C E2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        hasTies: true,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Do4',
            midiPitch: 60,
            isTiedStart: true,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Do4',
            midiPitch: 60,
            isTiedStop: true,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0,
            durationQuarters: 2.0,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP12InterMeasureTie() {
    const title = 'Ligadura Inter-Compas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true)}    </measure>
    <measure number="2">
${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStop: true)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      _RawMidiMsg(0, [0x90, 60, 96]),
      _RawMidiMsg(480, [0x80, 60, 0]),
      _RawMidiMsg(480, [0x90, 62, 96]),
      _RawMidiMsg(960, [0x80, 62, 0]),
      _RawMidiMsg(960, [0x90, 64, 96]),
      _RawMidiMsg(1440, [0x80, 64, 0]),
      _RawMidiMsg(1440, [0x90, 65, 96]),
      _RawMidiMsg(2400, [0x80, 65, 0]), // sustained across barline (1440..2400)
      _RawMidiMsg(2400, [0x90, 67, 96]),
      _RawMidiMsg(2880, [0x80, 67, 0]),
      _RawMidiMsg(2880, [0x90, 69, 96]),
      _RawMidiMsg(3840, [0x80, 69, 0]),
    ];
    return CorpusPiece(
      id: 'P12',
      title: title,
      category: 'Ligaduras intra/inter-compas',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'C D E F- | F G A2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: 0),
        ],
        hasTies: true,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
            isTiedStart: true,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
            isTiedStop: true,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 2,
            durationQuarters: 2,
            spelledNoteName: 'La4',
            midiPitch: 69,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP13ChainedTie() {
    const title = 'Cadena de Ligaduras';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 8, type: 'half')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true)}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true, tieStop: true)}    </measure>
    <measure number="2">
${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStop: true)}${_xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      _RawMidiMsg(0, [0x90, 67, 96]),
      _RawMidiMsg(960, [0x80, 67, 0]),
      _RawMidiMsg(960, [0x90, 69, 96]),
      _RawMidiMsg(2400, [0x80, 69, 0]), // 3 tied quarters: 960..2400
      _RawMidiMsg(2400, [0x90, 71, 96]),
      _RawMidiMsg(2880, [0x80, 71, 0]),
      _RawMidiMsg(2880, [0x90, 72, 96]),
      _RawMidiMsg(3840, [0x80, 72, 0]),
    ];
    return CorpusPiece(
      id: 'P13',
      title: title,
      category: 'Ligaduras intra/inter-compas',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'G2 A- A- | A B c2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: 0),
        ],
        hasTies: true,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 2,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'La4',
            midiPitch: 69,
            isTiedStart: true,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'La4',
            midiPitch: 69,
            isTiedStart: true,
            isTiedStop: true,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'La4',
            midiPitch: 69,
            isTiedStop: true,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Si4',
            midiPitch: 71,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 2,
            durationQuarters: 2,
            spelledNoteName: 'Do5',
            midiPitch: 72,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP14Compound68() {
    const title = 'Compas Compuesto 6/8';
    const bpm = 90;
    // m1: C4(1.5q=6t) D4(0.5q=2t) E4(0.5q=2t) F4(0.5q=2t)
    // m2: G4(1.0q=4t) A4(0.5q=2t) G4(1.5q=6t)
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 6, beatType: 8, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 2, type: 'eighth')}    </measure>
    <measure number="2">
${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 720, 60),
      (720, 240, 62),
      (960, 240, 64),
      (1200, 240, 65),
      (1440, 480, 67),
      (1920, 240, 69),
      (2160, 720, 67),
    ]);
    return CorpusPiece(
      id: 'P14',
      title: title,
      category: 'Compases compuestos e irregulares',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 6, 8)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '6/8',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'C3/2 D/2 E/2 F/2 | G A/2 G3/2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 6, beatType: 8, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 6, beatType: 8, keyFifths: 0),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 1.5,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1.5,
            durationQuarters: 0.5,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0,
            durationQuarters: 0.5,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.5,
            durationQuarters: 0.5,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1.0,
            durationQuarters: 0.5,
            spelledNoteName: 'La4',
            midiPitch: 69,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1.5,
            durationQuarters: 1.5,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP15Compound98() {
    const title = 'Compas Compuesto 9/8';
    const bpm = 90;
    // m1 (4.5q = 18t): C4(1.5q) E4(1.5q) G4(1.5q)
    // m2 (4.5q = 18t): F4(0.5q) E4(0.5q) D4(0.5q) C4(1.5q) rest(1.5q)
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 9, beatType: 8, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}    </measure>
    <measure number="2">
${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${_xmlRest(duration: 6, type: 'quarter', dots: 1)}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 720, 60),
      (720, 720, 64),
      (1440, 720, 67),
      (2160, 240, 65),
      (2400, 240, 64),
      (2640, 240, 62),
      (2880, 720, 60),
    ]);
    return CorpusPiece(
      id: 'P15',
      title: title,
      category: 'Compases compuestos e irregulares',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 9, 8)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '9/8',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'C3/2 E3/2 G3/2 | F/2 E/2 D/2 C3/2 z3/2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 9, beatType: 8, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 9, beatType: 8, keyFifths: 0),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 1.5,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1.5,
            durationQuarters: 1.5,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3.0,
            durationQuarters: 1.5,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0.0,
            durationQuarters: 0.5,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0.5,
            durationQuarters: 0.5,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1.0,
            durationQuarters: 0.5,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1.5,
            durationQuarters: 1.5,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 3.0,
            durationQuarters: 1.5,
            isRest: true,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP16Irregular54() {
    const title = 'Compas Irregular 5/4';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 5, beatType: 4, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 12, type: 'half', dots: 1)}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
    <measure number="2">
${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 1440, 60),
      (1440, 960, 62),
      (2400, 480, 64),
      (2880, 480, 65),
      (3360, 480, 67),
      (3840, 480, 69),
      (4320, 480, 67),
    ]);
    return CorpusPiece(
      id: 'P16',
      title: title,
      category: 'Compases compuestos e irregulares',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 5, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '5/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'C3 D2 | E F G A G |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 5, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 5, beatType: 4, keyFifths: 0),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 3,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 2,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'La4',
            midiPitch: 69,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 4,
            durationQuarters: 1,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP17Irregular78() {
    const title = 'Compas Irregular 7/8';
    const bpm = 110;
    // m1 (3.5q = 14t): C4(q=4t) D4(q=4t) E4(dotted q=6t)
    // m2 (3.5q = 14t): F4(e=2t) G4(e=2t) A4(e=2t) G4(h=8t)
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 7, beatType: 8, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}    </measure>
    <measure number="2">
${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 480, 60),
      (480, 480, 62),
      (960, 720, 64),
      (1680, 240, 65),
      (1920, 240, 67),
      (2160, 240, 69),
      (2400, 960, 67),
    ]);
    return CorpusPiece(
      id: 'P17',
      title: title,
      category: 'Compases compuestos e irregulares',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 7, 8)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '7/8',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'C D E3/2 | F/2 G/2 A/2 G2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 7, beatType: 8, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 7, beatType: 8, keyFifths: 0),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0,
            durationQuarters: 1.5,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0.0,
            durationQuarters: 0.5,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0.5,
            durationQuarters: 0.5,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1.0,
            durationQuarters: 0.5,
            spelledNoteName: 'La4',
            midiPitch: 69,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1.5,
            durationQuarters: 2.0,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP18EighthTriplets() {
    const title = 'Tresillos de Corcheas';
    const bpm = 100;
    // divisions=12: eighth triplet = 4, quarter = 12.
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 12, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'eighth', actualNotes: 3, normalNotes: 2, tupletStart: true)}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'eighth', actualNotes: 3, normalNotes: 2)}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'eighth', actualNotes: 3, normalNotes: 2, tupletStop: true)}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 12, type: 'quarter')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 12, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 12, type: 'quarter')}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 160, 60),
      (160, 160, 62),
      (320, 160, 64),
      (480, 480, 65),
      (960, 480, 67),
      (1440, 480, 69),
    ]);
    return CorpusPiece(
      id: 'P18',
      title: title,
      category: 'Tresillos y cincillos',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/8',
        bpm: bpm,
        key: 'C',
        body: '(3CDE F2 G2 A2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        hasTuplets: true,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 1.0 / 3.0,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1.0 / 3.0,
            durationQuarters: 1.0 / 3.0,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0 / 3.0,
            durationQuarters: 1.0 / 3.0,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3.0,
            durationQuarters: 1.0,
            spelledNoteName: 'La4',
            midiPitch: 69,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP19QuarterTriplets() {
    const title = 'Tresillos de Negras';
    const bpm = 100;
    // divisions=12: quarter triplet = 8, half = 24.
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 12, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 8, type: 'quarter', actualNotes: 3, normalNotes: 2, tupletStart: true)}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 8, type: 'quarter', actualNotes: 3, normalNotes: 2)}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 8, type: 'quarter', actualNotes: 3, normalNotes: 2, tupletStop: true)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 24, type: 'half')}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 320, 60),
      (320, 320, 62),
      (640, 320, 64),
      (960, 960, 67),
    ]);
    return CorpusPiece(
      id: 'P19',
      title: title,
      category: 'Tresillos y cincillos',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: '(3CDE G2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        hasTuplets: true,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 2.0 / 3.0,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0 / 3.0,
            durationQuarters: 2.0 / 3.0,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 4.0 / 3.0,
            durationQuarters: 2.0 / 3.0,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0,
            durationQuarters: 2.0,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP20SixteenthQuintuplets() {
    const title = 'Cincillos de Semicorcheas';
    const bpm = 96;
    // divisions=20: 16th quintuplet = 4 (5 notes = 20 = 1 quarter), quarter = 20.
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 20, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4, tupletStart: true)}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4)}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4)}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4, tupletStop: true)}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 20, type: 'quarter')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 20, type: 'quarter')}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 20, type: 'quarter')}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 96, 60),
      (96, 96, 62),
      (192, 96, 64),
      (288, 96, 65),
      (384, 96, 67),
      (480, 480, 69),
      (960, 480, 67),
      (1440, 480, 72),
    ]);
    return CorpusPiece(
      id: 'P20',
      title: title,
      category: 'Tresillos y cincillos',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/16',
        bpm: bpm,
        key: 'C',
        body: '(5CDEFG A4 G4 c4 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        hasTuplets: true,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 0.2,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.2,
            durationQuarters: 0.2,
            spelledNoteName: 'Re4',
            midiPitch: 62,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.4,
            durationQuarters: 0.2,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.6,
            durationQuarters: 0.2,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.8,
            durationQuarters: 0.2,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1.0,
            durationQuarters: 1.0,
            spelledNoteName: 'La4',
            midiPitch: 69,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Do5',
            midiPitch: 72,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP21TwoVoicesSingleStaff() {
    const title = 'Dos Voces en un Pentagrama';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'E', alter: 0, octave: 5, duration: 8, type: 'half', voice: 1)}${_xmlNote(step: 'G', alter: 0, octave: 5, duration: 8, type: 'half', voice: 1)}      <backup>
        <duration>16</duration>
      </backup>
${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}    </measure>
''';
    final track1 = _midiFromTimedNotes([
      (0, 960, 76),
      (960, 960, 79),
    ], channel: 0);
    final track2 = _midiFromTimedNotes([
      (0, 480, 60),
      (480, 480, 62),
      (960, 480, 64),
      (1440, 480, 65),
    ], channel: 1);
    return CorpusPiece(
      id: 'P21',
      title: title,
      category: 'Dos voces y acordes',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 1,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [const [], track1, track2],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body:
            'V:1 clef=treble\nV:2 clef=treble\n[V:1]\ne2 g2 |]\n[V:2]\nC D E F |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 2,
            spelledNoteName: 'Mi5',
            midiPitch: 76,
            voice: 1,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 2,
            spelledNoteName: 'Sol5',
            midiPitch: 79,
            voice: 1,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Do4',
            midiPitch: 60,
            voice: 2,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Re4',
            midiPitch: 62,
            voice: 2,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
            voice: 2,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
            voice: 2,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP22ChordsTriadsAndSevenths() {
    const title = 'Acordes Triadas y Cuatriadas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'E', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'F', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}    </measure>
''';
    final midiEvents = _midiFromTimedNotes([
      (0, 480, 60),
      (0, 480, 64),
      (0, 480, 67),
      (480, 480, 65),
      (480, 480, 69),
      (480, 480, 72),
      (480, 480, 76),
      (960, 480, 67),
      (960, 480, 71),
      (960, 480, 74),
      (960, 480, 77),
      (1440, 480, 60),
      (1440, 480, 64),
      (1440, 480, 67),
    ]);
    return CorpusPiece(
      id: 'P22',
      title: title,
      category: 'Dos voces y acordes',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: '[CEG] [FAce] [GBdf] [CEG] |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'La4',
            midiPitch: 69,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Do5',
            midiPitch: 72,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Mi5',
            midiPitch: 76,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Si4',
            midiPitch: 71,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Re5',
            midiPitch: 74,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Fa5',
            midiPitch: 77,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'Do4',
            midiPitch: 60,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP23GrandStaffTwoStaves() {
    const title = 'Grand Staff Piano';
    const bpm = 90;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, staves: 2)}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}${_xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}${_xmlNote(step: 'E', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}${_xmlNote(step: 'G', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}      <backup>
        <duration>16</duration>
      </backup>
${_xmlNote(step: 'C', alter: 0, octave: 3, duration: 8, type: 'half', voice: 2, staff: 2)}${_xmlNote(step: 'G', alter: 0, octave: 3, duration: 8, type: 'half', isChord: true, voice: 2, staff: 2)}${_xmlNote(step: 'G', alter: 0, octave: 2, duration: 8, type: 'half', voice: 2, staff: 2)}${_xmlNote(step: 'D', alter: 0, octave: 3, duration: 8, type: 'half', isChord: true, voice: 2, staff: 2)}    </measure>
''';
    final staff1Track = _midiFromTimedNotes([
      (0, 480, 72),
      (480, 480, 74),
      (960, 480, 76),
      (1440, 480, 79),
    ], channel: 0);
    final staff2Track = _midiFromTimedNotes([
      (0, 960, 48),
      (0, 960, 55),
      (960, 960, 43),
      (960, 960, 50),
    ], channel: 1);
    return CorpusPiece(
      id: 'P23',
      title: title,
      category: 'Dos voces y acordes',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 1,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [const [], staff1Track, staff2Track],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body:
            'V:S1V1 clef=treble\nV:S2V2 clef=bass\n[V:S1V1]\nc d e g |]\n[V:S2V2]\n[C,G,]2 [G,,D,]2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        staffCount: 2,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Do5',
            midiPitch: 72,
            voice: 1,
            staff: 1,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Re5',
            midiPitch: 74,
            voice: 1,
            staff: 1,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Mi5',
            midiPitch: 76,
            voice: 1,
            staff: 1,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'Sol5',
            midiPitch: 79,
            voice: 1,
            staff: 1,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 2,
            spelledNoteName: 'Do3',
            midiPitch: 48,
            voice: 2,
            staff: 2,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 2,
            spelledNoteName: 'Sol3',
            midiPitch: 55,
            voice: 2,
            staff: 2,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 2,
            spelledNoteName: 'Sol2',
            midiPitch: 43,
            voice: 2,
            staff: 2,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 2,
            spelledNoteName: 'Re3',
            midiPitch: 50,
            voice: 2,
            staff: 2,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP24TransposingBbClarinet() {
    const title = 'Clarinete en Sib';
    const bpm = 100;
    // Written C4 D4 E4 F4 with transpose(-1 diatonic, -2 chromatic) -> concert Bb3 C4 D4 Eb4
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, transposeDiatonic: -1, transposeChromatic: -2)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    const concertPitches = [58, 60, 62, 63];
    const concertNames = ['Sib3', 'Do4', 'Re4', 'Mib4'];
    const writtenNames = ['Do4', 'Re4', 'Mi4', 'Fa4'];
    return CorpusPiece(
      id: 'P24',
      title: title,
      category: 'Instrumentos transpositores',
      musicXmlInput: _wrapMusicXml(
        title: title,
        measuresBody: xml,
        midiProgram: 72,
      ),
      midiInput: _buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -2,
        pitches: concertPitches,
        program: 71,
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C transpose=-2',
        body: 'C D E F |]',
      ),
      expected: CorpusExpectation(
        initialBpm: bpm,
        tempoMap: const [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: const [
          CorpusMeasureSpec(
            index: 0,
            beats: 4,
            beatType: 4,
            keyFifths: -2,
            writtenKeyFifths: 0,
          ),
        ],
        isTransposing: true,
        transposeDiatonic: -1,
        transposeChromatic: -2,
        notes: [
          for (int i = 0; i < 4; i++)
            CorpusNoteSpec(
              measureIndex: 0,
              startQuarter: i.toDouble(),
              durationQuarters: 1.0,
              spelledNoteName: concertNames[i],
              writtenNoteName: writtenNames[i],
              midiPitch: concertPitches[i],
            ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP25TransposingEbAltoSax() {
    const title = 'Saxofon Alto en Mib';
    const bpm = 100;
    // Written C5 D5 E5 F5 with transpose(-5 diatonic, -9 chromatic) -> concert Eb4 F4 G4 Ab4
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, transposeDiatonic: -5, transposeChromatic: -9)}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}${_xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 5, duration: 4, type: 'quarter')}${_xmlNote(step: 'F', alter: 0, octave: 5, duration: 4, type: 'quarter')}    </measure>
''';
    const concertPitches = [63, 65, 67, 68];
    const concertNames = ['Mib4', 'Fa4', 'Sol4', 'Lab4'];
    const writtenNames = ['Do5', 'Re5', 'Mi5', 'Fa5'];
    return CorpusPiece(
      id: 'P25',
      title: title,
      category: 'Instrumentos transpositores',
      musicXmlInput: _wrapMusicXml(
        title: title,
        measuresBody: xml,
        midiProgram: 66,
      ),
      midiInput: _buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -3,
        pitches: concertPitches,
        program: 65,
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C transpose=-9',
        body: 'c d e f |]',
      ),
      expected: CorpusExpectation(
        initialBpm: bpm,
        tempoMap: const [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: const [
          CorpusMeasureSpec(
            index: 0,
            beats: 4,
            beatType: 4,
            keyFifths: -3,
            writtenKeyFifths: 0,
          ),
        ],
        isTransposing: true,
        transposeDiatonic: -5,
        transposeChromatic: -9,
        notes: [
          for (int i = 0; i < 4; i++)
            CorpusNoteSpec(
              measureIndex: 0,
              startQuarter: i.toDouble(),
              durationQuarters: 1.0,
              spelledNoteName: concertNames[i],
              writtenNoteName: writtenNames[i],
              midiPitch: concertPitches[i],
            ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP26TransposingFHorn() {
    const title = 'Corno Frances en Fa';
    const bpm = 100;
    // Written C4 D4 E4 G4 with transpose(-4 diatonic, -7 chromatic) -> concert F3 G3 A3 C4
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, transposeDiatonic: -4, transposeChromatic: -7)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    const concertPitches = [53, 55, 57, 60];
    const concertNames = ['Fa3', 'Sol3', 'La3', 'Do4'];
    const writtenNames = ['Do4', 'Re4', 'Mi4', 'Sol4'];
    return CorpusPiece(
      id: 'P26',
      title: title,
      category: 'Instrumentos transpositores',
      musicXmlInput: _wrapMusicXml(
        title: title,
        measuresBody: xml,
        midiProgram: 61,
      ),
      midiInput: _buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -1,
        pitches: concertPitches,
        program: 60,
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C transpose=-7',
        body: 'C D E G |]',
      ),
      expected: CorpusExpectation(
        initialBpm: bpm,
        tempoMap: const [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: const [
          CorpusMeasureSpec(
            index: 0,
            beats: 4,
            beatType: 4,
            keyFifths: -1,
            writtenKeyFifths: 0,
          ),
        ],
        isTransposing: true,
        transposeDiatonic: -4,
        transposeChromatic: -7,
        notes: [
          for (int i = 0; i < 4; i++)
            CorpusNoteSpec(
              measureIndex: 0,
              startQuarter: i.toDouble(),
              durationQuarters: 1.0,
              spelledNoteName: concertNames[i],
              writtenNoteName: writtenNames[i],
              midiPitch: concertPitches[i],
            ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP27TempoChanges() {
    const title = 'Cambios de Tempo';
    // m1: 120 BPM, m2: 60 BPM, m3: 96 BPM
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: 120)}${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${_xmlTempoDirection(60)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}    </measure>
    <measure number="3">
${_xmlTempoDirection(96)}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}${_xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    const pitches = [60, 62, 64, 65, 67, 69, 71, 72, 72, 71, 69, 67];
    const names = [
      'Do4',
      'Re4',
      'Mi4',
      'Fa4',
      'Sol4',
      'La4',
      'Si4',
      'Do5',
      'Do5',
      'Si4',
      'La4',
      'Sol4',
    ];
    final midiEvents = _midiFromTimedNotes([
      for (int i = 0; i < pitches.length; i++) (i * 480, 480, pitches[i]),
    ]);
    return CorpusPiece(
      id: 'P27',
      title: title,
      category: 'Cambios de tempo y dinamicas',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, 120), (1920, 60), (3840, 96)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: 120,
        key: 'C',
        body: 'C D E F | [Q:1/4=60] G A B c | [Q:1/4=96] c B A G |]',
      ),
      expected: CorpusExpectation(
        initialBpm: 120,
        tempoMap: const [
          CorpusTempoSpec(measureIndex: 0, bpm: 120),
          CorpusTempoSpec(measureIndex: 1, bpm: 60),
          CorpusTempoSpec(measureIndex: 2, bpm: 96),
        ],
        measures: const [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 2, beats: 4, beatType: 4, keyFifths: 0),
        ],
        notes: [
          for (int i = 0; i < 12; i++)
            CorpusNoteSpec(
              measureIndex: i ~/ 4,
              startQuarter: (i % 4).toDouble(),
              durationQuarters: 1.0,
              spelledNoteName: names[i],
              midiPitch: pitches[i],
            ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP28DynamicsAndHairpin() {
    const title = 'Dinamicas Expresivas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}      <direction placement="below">
        <direction-type>
          <dynamics>
            <pp/>
          </dynamics>
        </direction-type>
        <sound dynamics="36"/>
      </direction>
${_xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}      <direction placement="below">
        <direction-type>
          <dynamics>
            <mf/>
          </dynamics>
        </direction-type>
        <sound dynamics="80"/>
      </direction>
${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${_xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
      <direction placement="below">
        <direction-type>
          <dynamics>
            <ff/>
          </dynamics>
        </direction-type>
        <sound dynamics="120"/>
      </direction>
${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 8, type: 'half')}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      _RawMidiMsg(0, [0x90, 60, 36]),
      _RawMidiMsg(480, [0x80, 60, 0]),
      _RawMidiMsg(480, [0x90, 62, 36]),
      _RawMidiMsg(960, [0x80, 62, 0]),
      _RawMidiMsg(960, [0x90, 64, 80]),
      _RawMidiMsg(1440, [0x80, 64, 0]),
      _RawMidiMsg(1440, [0x90, 65, 80]),
      _RawMidiMsg(1920, [0x80, 65, 0]),
      _RawMidiMsg(1920, [0x90, 67, 120]),
      _RawMidiMsg(2880, [0x80, 67, 0]),
      _RawMidiMsg(2880, [0x90, 72, 120]),
      _RawMidiMsg(3840, [0x80, 72, 0]),
    ];
    return CorpusPiece(
      id: 'P28',
      title: title,
      category: 'Cambios de tempo y dinamicas',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: '!pp! C D !mf! E F | !ff! G2 c2 |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: 0),
        ],
        dynamics: [
          CorpusDynamicSpec(
            measureIndex: 0,
            startQuarter: 0,
            marking: 'pp',
            midiVelocity: 36,
          ),
          CorpusDynamicSpec(
            measureIndex: 0,
            startQuarter: 2,
            marking: 'mf',
            midiVelocity: 80,
          ),
          CorpusDynamicSpec(
            measureIndex: 1,
            startQuarter: 0,
            marking: 'ff',
            midiVelocity: 120,
          ),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            spelledNoteName: 'Do4',
            midiPitch: 60,
            velocity: 36,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            spelledNoteName: 'Re4',
            midiPitch: 62,
            velocity: 36,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
            velocity: 80,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            spelledNoteName: 'Fa4',
            midiPitch: 65,
            velocity: 80,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0,
            durationQuarters: 2,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
            velocity: 120,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 2,
            durationQuarters: 2,
            spelledNoteName: 'Do5',
            midiPitch: 72,
            velocity: 120,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP29PercussionChannel10() {
    const title = 'Percusion Canal 10';
    const bpm = 110;
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, clefSign: 'percussion', clefLine: 2)}      <note>
        <unpitched>
          <display-step>F</display-step>
          <display-octave>4</display-octave>
        </unpitched>
        <duration>4</duration>
        <instrument id="P1-I36"/>
        <voice>1</voice>
        <type>quarter</type>
      </note>
      <note>
        <unpitched>
          <display-step>C</display-step>
          <display-octave>5</display-octave>
        </unpitched>
        <duration>4</duration>
        <instrument id="P1-I38"/>
        <voice>1</voice>
        <type>quarter</type>
      </note>
      <note>
        <unpitched>
          <display-step>F</display-step>
          <display-octave>4</display-octave>
        </unpitched>
        <duration>4</duration>
        <instrument id="P1-I36"/>
        <voice>1</voice>
        <type>quarter</type>
      </note>
      <note>
        <unpitched>
          <display-step>G</display-step>
          <display-octave>5</display-octave>
        </unpitched>
        <duration>4</duration>
        <instrument id="P1-I42"/>
        <voice>1</voice>
        <type>quarter</type>
        <notehead>x</notehead>
      </note>
    </measure>
''';
    final fullXml =
        '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work>
    <work-title>$title</work-title>
  </work>
  <part-list>
    <score-part id="P1">
      <part-name>Drum Kit</part-name>
      <score-instrument id="P1-I36">
        <instrument-name>Bass Drum 1</instrument-name>
      </score-instrument>
      <score-instrument id="P1-I38">
        <instrument-name>Acoustic Snare</instrument-name>
      </score-instrument>
      <score-instrument id="P1-I42">
        <instrument-name>Closed Hi-Hat</instrument-name>
      </score-instrument>
      <midi-instrument id="P1-I36">
        <midi-channel>10</midi-channel>
        <midi-program>1</midi-program>
        <midi-unpitched>36</midi-unpitched>
      </midi-instrument>
      <midi-instrument id="P1-I38">
        <midi-channel>10</midi-channel>
        <midi-program>1</midi-program>
        <midi-unpitched>38</midi-unpitched>
      </midi-instrument>
      <midi-instrument id="P1-I42">
        <midi-channel>10</midi-channel>
        <midi-program>1</midi-program>
        <midi-unpitched>42</midi-unpitched>
      </midi-instrument>
    </score-part>
  </part-list>
  <part id="P1">
$xml  </part>
</score-partwise>
''';
    // MIDI channel 9 (0-indexed = Canal 10 GM)
    final midiEvents = _midiFromTimedNotes([
      (0, 480, 36),
      (480, 480, 38),
      (960, 480, 36),
      (1440, 480, 42),
    ], channel: 9);
    return CorpusPiece(
      id: 'P29',
      title: title,
      category: 'Percusion Canal 10 y silencios con puntillo',
      musicXmlInput: fullXml,
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C clef=perc',
        body: '%%MIDI channel 10\nF c F ^g |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
        ],
        isPercussion: true,
        expectedMidiChannel: 9,
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0,
            durationQuarters: 1,
            midiPitch: 36,
            isPercussion: true,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 1,
            durationQuarters: 1,
            midiPitch: 38,
            isPercussion: true,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 2,
            durationQuarters: 1,
            midiPitch: 36,
            isPercussion: true,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3,
            durationQuarters: 1,
            midiPitch: 42,
            isPercussion: true,
          ),
        ],
      ),
    );
  }

  static CorpusPiece _buildP30DottedRests() {
    const title = 'Silencios con Puntillo';
    const bpm = 90;
    // m1 (4/4 = 16t): rest(12t dotted half) + G4(4t quarter)
    // m2 (4/4 = 16t): rest(6t dotted quarter) + E4(2t eighth) + rest(3t dotted eighth) + G4(1t 16th) + C5(4t quarter)
    final xml =
        '''    <measure number="1">
${_xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${_xmlRest(duration: 12, type: 'half', dots: 1)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${_xmlRest(duration: 6, type: 'quarter', dots: 1)}${_xmlNote(step: 'E', alter: 0, octave: 4, duration: 2, type: 'eighth')}${_xmlRest(duration: 3, type: 'eighth', dots: 1)}${_xmlNote(step: 'G', alter: 0, octave: 4, duration: 1, type: '16th')}${_xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}    </measure>
''';
    // m1 starts at 0..1920: rest 0..1440, G4 1440..1920
    // m2 starts at 1920..3840: rest 1920..2640, E4 2640..2880, rest 2880..3240, G4 3240..3360, C5 3360..3840
    final midiEvents = _midiFromTimedNotes([
      (1440, 480, 67),
      (2640, 240, 64),
      (3240, 120, 67),
      (3360, 480, 72),
    ]);
    return CorpusPiece(
      id: 'P30',
      title: title,
      category: 'Percusion Canal 10 y silencios con puntillo',
      musicXmlInput: _wrapMusicXml(title: title, measuresBody: xml),
      midiInput: _buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: _wrapAbc(
        title: title,
        meter: '4/4',
        unitLength: '1/4',
        bpm: bpm,
        key: 'C',
        body: 'z3 G | z3/2 E/2 z3/4 G/4 c |]',
      ),
      expected: const CorpusExpectation(
        initialBpm: bpm,
        tempoMap: [CorpusTempoSpec(measureIndex: 0, bpm: bpm)],
        measures: [
          CorpusMeasureSpec(index: 0, beats: 4, beatType: 4, keyFifths: 0),
          CorpusMeasureSpec(index: 1, beats: 4, beatType: 4, keyFifths: 0),
        ],
        notes: [
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 0.0,
            durationQuarters: 3.0,
            isRest: true,
          ),
          CorpusNoteSpec(
            measureIndex: 0,
            startQuarter: 3.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 0.0,
            durationQuarters: 1.5,
            isRest: true,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 1.5,
            durationQuarters: 0.5,
            spelledNoteName: 'Mi4',
            midiPitch: 64,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 2.0,
            durationQuarters: 0.75,
            isRest: true,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 2.75,
            durationQuarters: 0.25,
            spelledNoteName: 'Sol4',
            midiPitch: 67,
          ),
          CorpusNoteSpec(
            measureIndex: 1,
            startQuarter: 3.0,
            durationQuarters: 1.0,
            spelledNoteName: 'Do5',
            midiPitch: 72,
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // XML / ABC / MIDI Fixture Construction Helpers
  // -------------------------------------------------------------------------

  static String _wrapMusicXml({
    required String title,
    required String measuresBody,
    int? midiProgram,
  }) {
    final instrXml = midiProgram != null
        ? '''      <score-instrument id="P1-I1">
        <instrument-name>$title</instrument-name>
      </score-instrument>
      <midi-instrument id="P1-I1">
        <midi-channel>1</midi-channel>
        <midi-program>$midiProgram</midi-program>
      </midi-instrument>
'''
        : '';
    return '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work>
    <work-title>$title</work-title>
  </work>
  <identification>
    <creator type="composer">Tunner Golden Corpus</creator>
    <encoding>
      <software>Tunner Notation Corpus</software>
    </encoding>
  </identification>
  <part-list>
    <score-part id="P1">
      <part-name>$title</part-name>
$instrXml    </score-part>
  </part-list>
  <part id="P1">
$measuresBody  </part>
</score-partwise>
''';
  }

  static String _xmlInitialAttributes({
    required int divisions,
    required int fifths,
    required int beats,
    required int beatType,
    required int bpm,
    int staves = 1,
    String clefSign = 'G',
    int clefLine = 2,
    int? transposeDiatonic,
    int? transposeChromatic,
  }) {
    final sb = StringBuffer();
    sb.writeln('      <attributes>');
    sb.writeln('        <divisions>$divisions</divisions>');
    sb.writeln('        <key>');
    sb.writeln('          <fifths>$fifths</fifths>');
    sb.writeln('        </key>');
    sb.writeln('        <time>');
    sb.writeln('          <beats>$beats</beats>');
    sb.writeln('          <beat-type>$beatType</beat-type>');
    sb.writeln('        </time>');
    if (staves > 1) {
      sb.writeln('        <staves>$staves</staves>');
      for (int s = 1; s <= staves; s++) {
        final sign = s == 2 ? 'F' : 'G';
        final line = s == 2 ? 4 : 2;
        sb.writeln('        <clef number="$s">');
        sb.writeln('          <sign>$sign</sign>');
        sb.writeln('          <line>$line</line>');
        sb.writeln('        </clef>');
      }
    } else {
      sb.writeln('        <clef>');
      sb.writeln('          <sign>$clefSign</sign>');
      sb.writeln('          <line>$clefLine</line>');
      sb.writeln('        </clef>');
    }
    if (transposeChromatic != null) {
      sb.writeln('        <transpose>');
      if (transposeDiatonic != null) {
        sb.writeln('          <diatonic>$transposeDiatonic</diatonic>');
      }
      sb.writeln('          <chromatic>$transposeChromatic</chromatic>');
      sb.writeln('        </transpose>');
    }
    sb.writeln('      </attributes>');
    sb.write(_xmlTempoDirection(bpm));
    return sb.toString();
  }

  static String _xmlTempoDirection(int bpm) {
    return '''      <direction placement="above">
        <direction-type>
          <metronome>
            <beat-unit>quarter</beat-unit>
            <per-minute>$bpm</per-minute>
          </metronome>
        </direction-type>
        <sound tempo="$bpm"/>
      </direction>
''';
  }

  static String _xmlNote({
    required String step,
    required int alter,
    required int octave,
    required int duration,
    required String type,
    int dots = 0,
    String? accidental,
    bool isChord = false,
    bool tieStart = false,
    bool tieStop = false,
    int? actualNotes,
    int? normalNotes,
    bool tupletStart = false,
    bool tupletStop = false,
    int voice = 1,
    int? staff,
  }) {
    final sb = StringBuffer();
    sb.writeln('      <note>');
    if (isChord) {
      sb.writeln('        <chord/>');
    }
    sb.writeln('        <pitch>');
    sb.writeln('          <step>$step</step>');
    if (alter != 0) {
      sb.writeln('          <alter>$alter</alter>');
    }
    sb.writeln('          <octave>$octave</octave>');
    sb.writeln('        </pitch>');
    sb.writeln('        <duration>$duration</duration>');
    if (tieStop) {
      sb.writeln('        <tie type="stop"/>');
    }
    if (tieStart) {
      sb.writeln('        <tie type="start"/>');
    }
    sb.writeln('        <voice>$voice</voice>');
    sb.writeln('        <type>$type</type>');
    for (int d = 0; d < dots; d++) {
      sb.writeln('        <dot/>');
    }
    if (accidental != null) {
      sb.writeln('        <accidental>$accidental</accidental>');
    }
    if (actualNotes != null && normalNotes != null) {
      sb.writeln('        <time-modification>');
      sb.writeln('          <actual-notes>$actualNotes</actual-notes>');
      sb.writeln('          <normal-notes>$normalNotes</normal-notes>');
      sb.writeln('        </time-modification>');
    }
    if (staff != null) {
      sb.writeln('        <staff>$staff</staff>');
    }
    if (tieStop || tieStart || tupletStart || tupletStop) {
      sb.writeln('        <notations>');
      if (tieStop) {
        sb.writeln('          <tied type="stop"/>');
      }
      if (tieStart) {
        sb.writeln('          <tied type="start"/>');
      }
      if (tupletStart) {
        sb.writeln('          <tuplet type="start"/>');
      }
      if (tupletStop) {
        sb.writeln('          <tuplet type="stop"/>');
      }
      sb.writeln('        </notations>');
    }
    sb.writeln('      </note>');
    return sb.toString();
  }

  static String _xmlRest({
    required int duration,
    required String type,
    int dots = 0,
    int voice = 1,
  }) {
    final sb = StringBuffer();
    sb.writeln('      <note>');
    sb.writeln('        <rest/>');
    sb.writeln('        <duration>$duration</duration>');
    sb.writeln('        <voice>$voice</voice>');
    sb.writeln('        <type>$type</type>');
    for (int d = 0; d < dots; d++) {
      sb.writeln('        <dot/>');
    }
    sb.writeln('      </note>');
    return sb.toString();
  }

  static String _wrapAbc({
    required String title,
    required String meter,
    required String unitLength,
    required int bpm,
    required String key,
    required String body,
  }) {
    return '''X: 1
T: $title
C: Tunner Golden Corpus
M: $meter
L: $unitLength
Q: 1/4=$bpm
K: $key
$body
''';
  }

  static Uint8List _buildSimpleSequentialMidi({
    required int bpm,
    required int beats,
    required int beatType,
    required int fifths,
    required List<int> pitches,
    int program = 0,
  }) {
    final events = <_RawMidiMsg>[];
    if (program != 0) {
      events.add(_RawMidiMsg(0, [0xC0, program & 0x7F]));
    }
    for (int i = 0; i < pitches.length; i++) {
      final start = i * 480;
      events.add(_RawMidiMsg(start, [0x90, pitches[i], 96]));
      events.add(_RawMidiMsg(start + 480, [0x80, pitches[i], 0]));
    }
    return _buildSmf(
      format: 0,
      ppqn: 480,
      tempoMap: [(0, bpm)],
      timeSignatures: [(0, beats, beatType)],
      keySignatures: [(0, fifths)],
      tracks: [events],
    );
  }

  static List<_RawMidiMsg> _midiFromTimedNotes(
    List<(int startTick, int durationTicks, int pitch)> items, {
    int channel = 0,
    int velocity = 96,
  }) {
    final list = <_RawMidiMsg>[];
    for (final item in items) {
      list.add(
        _RawMidiMsg(item.$1, [0x90 | (channel & 0x0F), item.$3, velocity]),
      );
      list.add(
        _RawMidiMsg(item.$1 + item.$2, [0x80 | (channel & 0x0F), item.$3, 0]),
      );
    }
    return list;
  }

  static Uint8List _buildSmf({
    required int format,
    required int ppqn,
    required List<(int tick, int bpm)> tempoMap,
    required List<(int tick, int num, int den)> timeSignatures,
    required List<(int tick, int fifths)> keySignatures,
    required List<List<_RawMidiMsg>> tracks,
  }) {
    final metaEvents = <_RawMidiMsg>[];
    final trackNameBytes = utf8.encode('Tunner Golden Corpus');
    metaEvents.add(
      _RawMidiMsg(0, [
        0xFF,
        0x03,
        ..._encodeVlq(trackNameBytes.length),
        ...trackNameBytes,
      ]),
    );

    for (final t in tempoMap) {
      final us = (60000000 / t.$2).round();
      metaEvents.add(
        _RawMidiMsg(t.$1, [
          0xFF,
          0x51,
          0x03,
          (us >> 16) & 0xFF,
          (us >> 8) & 0xFF,
          us & 0xFF,
        ]),
      );
    }

    for (final ts in timeSignatures) {
      int denPow = 2;
      if (ts.$3 == 1) denPow = 0;
      if (ts.$3 == 2) denPow = 1;
      if (ts.$3 == 8) denPow = 3;
      if (ts.$3 == 16) denPow = 4;
      metaEvents.add(
        _RawMidiMsg(ts.$1, [0xFF, 0x58, 0x04, ts.$2, denPow, 24, 8]),
      );
    }

    for (final ks in keySignatures) {
      final sf = ks.$2 < 0 ? (256 + ks.$2) & 0xFF : ks.$2 & 0xFF;
      metaEvents.add(_RawMidiMsg(ks.$1, [0xFF, 0x59, 0x02, sf, 0x00]));
    }

    final encodedTracks = <Uint8List>[];
    if (format == 0) {
      final combined = <_RawMidiMsg>[...metaEvents, ...tracks.first];
      encodedTracks.add(_serializeTrack(combined));
    } else {
      encodedTracks.add(_serializeTrack(metaEvents));
      for (int i = 1; i < tracks.length; i++) {
        encodedTracks.add(_serializeTrack(tracks[i]));
      }
    }

    final out = BytesBuilder(copy: false);
    out.add([0x4D, 0x54, 0x68, 0x64]);
    out.add([0x00, 0x00, 0x00, 0x06]);
    out.add([(format >> 8) & 0xFF, format & 0xFF]);
    out.add([(encodedTracks.length >> 8) & 0xFF, encodedTracks.length & 0xFF]);
    out.add([(ppqn >> 8) & 0xFF, ppqn & 0xFF]);

    for (final trk in encodedTracks) {
      out.add([0x4D, 0x54, 0x72, 0x6B]);
      final len = trk.length;
      out.add([
        (len >> 24) & 0xFF,
        (len >> 16) & 0xFF,
        (len >> 8) & 0xFF,
        len & 0xFF,
      ]);
      out.add(trk);
    }
    return out.toBytes();
  }

  static Uint8List _serializeTrack(List<_RawMidiMsg> events) {
    final indexed = <(int idx, _RawMidiMsg msg)>[
      for (int i = 0; i < events.length; i++) (i, events[i]),
    ];
    indexed.sort((a, b) {
      final tickCmp = a.$2.tick.compareTo(b.$2.tick);
      if (tickCmp != 0) return tickCmp;
      return a.$1.compareTo(b.$1);
    });

    final builder = BytesBuilder(copy: false);
    int prevTick = 0;
    for (final entry in indexed) {
      final msg = entry.$2;
      builder.add(_encodeVlq(msg.tick - prevTick));
      builder.add(msg.bytes);
      prevTick = msg.tick;
    }
    builder.add([0x00, 0xFF, 0x2F, 0x00]);
    return builder.toBytes();
  }

  static List<int> _encodeVlq(int value) {
    if (value <= 0) return [0];
    final rev = <int>[value & 0x7F];
    int rem = value >> 7;
    while (rem > 0) {
      rev.add((rem & 0x7F) | 0x80);
      rem >>= 7;
    }
    return rev.reversed.toList();
  }
}

class _RawMidiMsg {
  final int tick;
  final List<int> bytes;

  const _RawMidiMsg(this.tick, this.bytes);
}
