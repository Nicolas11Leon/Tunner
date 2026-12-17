import 'notation_corpus_builders.dart';
import 'notation_corpus_models.dart';

class NotationCorpusPart2 {
  const NotationCorpusPart2._();

  static CorpusPiece buildP14Compound68() {
    const title = 'Compas Compuesto 6/8';
    const bpm = 90;
    // m1: C4(1.5q=6t) D4(0.5q=2t) E4(0.5q=2t) F4(0.5q=2t)
    // m2: G4(1.0q=4t) A4(0.5q=2t) G4(1.5q=6t)
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 6, beatType: 8, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 2, type: 'eighth')}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 6, 8)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP15Compound98() {
    const title = 'Compas Compuesto 9/8';
    const bpm = 90;
    // m1 (4.5q = 18t): C4(1.5q) E4(1.5q) G4(1.5q)
    // m2 (4.5q = 18t): F4(0.5q) E4(0.5q) D4(0.5q) C4(1.5q) rest(1.5q)
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 9, beatType: 8, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}${NotationCorpusBuilders.xmlRest(duration: 6, type: 'quarter', dots: 1)}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 9, 8)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP16Irregular54() {
    const title = 'Compas Irregular 5/4';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 5, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 12, type: 'half', dots: 1)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 5, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP17Irregular78() {
    const title = 'Compas Irregular 7/8';
    const bpm = 110;
    // m1 (3.5q = 14t): C4(q=4t) D4(q=4t) E4(dotted q=6t)
    // m2 (3.5q = 14t): F4(e=2t) G4(e=2t) A4(e=2t) G4(h=8t)
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 7, beatType: 8, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 6, type: 'quarter', dots: 1)}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 7, 8)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP18EighthTriplets() {
    const title = 'Tresillos de Corcheas';
    const bpm = 100;
    // divisions=12: eighth triplet = 4, quarter = 12.
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 12, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'eighth', actualNotes: 3, normalNotes: 2, tupletStart: true)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'eighth', actualNotes: 3, normalNotes: 2)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'eighth', actualNotes: 3, normalNotes: 2, tupletStop: true)}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 12, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 12, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 12, type: 'quarter')}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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
}
