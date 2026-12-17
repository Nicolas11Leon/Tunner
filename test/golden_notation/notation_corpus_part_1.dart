import 'notation_corpus_builders.dart';
import 'notation_corpus_models.dart';

class NotationCorpusPart1 {
  const NotationCorpusPart1._();

  static CorpusPiece buildScalePiece({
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
          NotationCorpusBuilders.xmlInitialAttributes(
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
          NotationCorpusBuilders.xmlNote(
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

    final midiEvents = <RawMidiMsg>[];
    for (int i = 0; i < midiPitches.length; i++) {
      final start = i * 480;
      midiEvents.add(RawMidiMsg(start, [0x90, midiPitches[i], 96]));
      midiEvents.add(RawMidiMsg(start + 480, [0x80, midiPitches[i], 0]));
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
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: notesXml.toString(),
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, fifths)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP09DoubleAccidentals() {
    const title = 'Dobles Alteraciones';
    const bpm = 100;
    // Measure 1: F##4 (67), G4 (67), Bbb4 (69), A4 (69)
    // Measure 2: C##5 (74), D5 (74), Ebb4 (62), E4 (64)
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 2, octave: 4, duration: 4, type: 'quarter', accidental: 'double-sharp')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'B', alter: -2, octave: 4, duration: 4, type: 'quarter', accidental: 'flat-flat')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'C', alter: 2, octave: 5, duration: 4, type: 'quarter', accidental: 'double-sharp')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: -2, octave: 4, duration: 4, type: 'quarter', accidental: 'flat-flat')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', accidental: 'natural')}    </measure>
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
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: 0,
        pitches: pitches,
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP10NaturalsAndMeasureAccidentals() {
    const title = 'Becuadros y Persistencia en Compas';
    const bpm = 100;
    // Key F (-1):
    // m1: Bb4 (70), B4 natural (71), B4 (implicit natural -> 71!), A4 (69)
    // m2: F#4 (66), F#4 (implicit sharp -> 66!), F4 natural (65), G4 (67)
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: -1, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'B', alter: -1, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter', accidental: 'natural')}${NotationCorpusBuilders.xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'F', alter: 1, octave: 4, duration: 4, type: 'quarter', accidental: 'sharp')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 1, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', accidental: 'natural')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    const pitches = [70, 71, 71, 69, 66, 66, 65, 67];
    const names = ['Sib4', 'Si4', 'Si4', 'La4', 'Fa#4', 'Fa#4', 'Fa4', 'Sol4'];
    return CorpusPiece(
      id: 'P10',
      title: title,
      category: 'Dobles alteraciones y becuadros',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -1,
        pitches: pitches,
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP11IntraMeasureTie() {
    const title = 'Ligadura Intra-Compas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStop: true)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      RawMidiMsg(0, [0x90, 60, 96]),
      RawMidiMsg(960, [0x80, 60, 0]),
      RawMidiMsg(960, [0x90, 64, 96]),
      RawMidiMsg(1920, [0x80, 64, 0]),
    ];
    return CorpusPiece(
      id: 'P11',
      title: title,
      category: 'Ligaduras intra/inter-compas',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP12InterMeasureTie() {
    const title = 'Ligadura Inter-Compas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true)}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStop: true)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      RawMidiMsg(0, [0x90, 60, 96]),
      RawMidiMsg(480, [0x80, 60, 0]),
      RawMidiMsg(480, [0x90, 62, 96]),
      RawMidiMsg(960, [0x80, 62, 0]),
      RawMidiMsg(960, [0x90, 64, 96]),
      RawMidiMsg(1440, [0x80, 64, 0]),
      RawMidiMsg(1440, [0x90, 65, 96]),
      RawMidiMsg(2400, [0x80, 65, 0]), // sustained across barline (1440..2400)
      RawMidiMsg(2400, [0x90, 67, 96]),
      RawMidiMsg(2880, [0x80, 67, 0]),
      RawMidiMsg(2880, [0x90, 69, 96]),
      RawMidiMsg(3840, [0x80, 69, 0]),
    ];
    return CorpusPiece(
      id: 'P12',
      title: title,
      category: 'Ligaduras intra/inter-compas',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP13ChainedTie() {
    const title = 'Cadena de Ligaduras';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 8, type: 'half')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true)}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStart: true, tieStop: true)}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', tieStop: true)}${NotationCorpusBuilders.xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      RawMidiMsg(0, [0x90, 67, 96]),
      RawMidiMsg(960, [0x80, 67, 0]),
      RawMidiMsg(960, [0x90, 69, 96]),
      RawMidiMsg(2400, [0x80, 69, 0]), // 3 tied quarters: 960..2400
      RawMidiMsg(2400, [0x90, 71, 96]),
      RawMidiMsg(2880, [0x80, 71, 0]),
      RawMidiMsg(2880, [0x90, 72, 96]),
      RawMidiMsg(3840, [0x80, 72, 0]),
    ];
    return CorpusPiece(
      id: 'P13',
      title: title,
      category: 'Ligaduras intra/inter-compas',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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
}
