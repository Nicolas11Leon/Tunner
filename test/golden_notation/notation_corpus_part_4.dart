import 'notation_corpus_builders.dart';
import 'notation_corpus_models.dart';

class NotationCorpusPart4 {
  const NotationCorpusPart4._();

  static CorpusPiece buildP23GrandStaffTwoStaves() {
    const title = 'Grand Staff Piano';
    const bpm = 90;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, staves: 2)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 5, duration: 4, type: 'quarter', voice: 1, staff: 1)}      <backup>
        <duration>16</duration>
      </backup>
${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 3, duration: 8, type: 'half', voice: 2, staff: 2)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 3, duration: 8, type: 'half', isChord: true, voice: 2, staff: 2)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 2, duration: 8, type: 'half', voice: 2, staff: 2)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 3, duration: 8, type: 'half', isChord: true, voice: 2, staff: 2)}    </measure>
''';
    final staff1Track = NotationCorpusBuilders.midiFromTimedNotes([
      (0, 480, 72),
      (480, 480, 74),
      (960, 480, 76),
      (1440, 480, 79),
    ], channel: 0);
    final staff2Track = NotationCorpusBuilders.midiFromTimedNotes([
      (0, 960, 48),
      (0, 960, 55),
      (960, 960, 43),
      (960, 960, 50),
    ], channel: 1);
    return CorpusPiece(
      id: 'P23',
      title: title,
      category: 'Dos voces y acordes',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 1,
        ppqn: 480,
        tempoMap: [(0, bpm)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [const [], staff1Track, staff2Track],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP24TransposingBbClarinet() {
    const title = 'Clarinete en Sib';
    const bpm = 100;
    // Written C4 D4 E4 F4 with transpose(-1 diatonic, -2 chromatic) -> concert Bb3 C4 D4 Eb4
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, transposeDiatonic: -1, transposeChromatic: -2)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    const concertPitches = [58, 60, 62, 63];
    const concertNames = ['Sib3', 'Do4', 'Re4', 'Mib4'];
    const writtenNames = ['Do4', 'Re4', 'Mi4', 'Fa4'];
    return CorpusPiece(
      id: 'P24',
      title: title,
      category: 'Instrumentos transpositores',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
        midiProgram: 72,
      ),
      midiInput: NotationCorpusBuilders.buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -2,
        pitches: concertPitches,
        program: 71,
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP25TransposingEbAltoSax() {
    const title = 'Saxofon Alto en Mib';
    const bpm = 100;
    // Written C5 D5 E5 F5 with transpose(-5 diatonic, -9 chromatic) -> concert Eb4 F4 G4 Ab4
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, transposeDiatonic: -5, transposeChromatic: -9)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 5, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 5, duration: 4, type: 'quarter')}    </measure>
''';
    const concertPitches = [63, 65, 67, 68];
    const concertNames = ['Mib4', 'Fa4', 'Sol4', 'Lab4'];
    const writtenNames = ['Do5', 'Re5', 'Mi5', 'Fa5'];
    return CorpusPiece(
      id: 'P25',
      title: title,
      category: 'Instrumentos transpositores',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
        midiProgram: 66,
      ),
      midiInput: NotationCorpusBuilders.buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -3,
        pitches: concertPitches,
        program: 65,
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP26TransposingFHorn() {
    const title = 'Corno Frances en Fa';
    const bpm = 100;
    // Written C4 D4 E4 G4 with transpose(-4 diatonic, -7 chromatic) -> concert F3 G3 A3 C4
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, transposeDiatonic: -4, transposeChromatic: -7)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
''';
    const concertPitches = [53, 55, 57, 60];
    const concertNames = ['Fa3', 'Sol3', 'La3', 'Do4'];
    const writtenNames = ['Do4', 'Re4', 'Mi4', 'Sol4'];
    return CorpusPiece(
      id: 'P26',
      title: title,
      category: 'Instrumentos transpositores',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
        midiProgram: 61,
      ),
      midiInput: NotationCorpusBuilders.buildSimpleSequentialMidi(
        bpm: bpm,
        beats: 4,
        beatType: 4,
        fifths: -1,
        pitches: concertPitches,
        program: 60,
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP27TempoChanges() {
    const title = 'Cambios de Tempo';
    // m1: 120 BPM, m2: 60 BPM, m3: 96 BPM
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: 120)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlTempoDirection(60)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}    </measure>
    <measure number="3">
${NotationCorpusBuilders.xmlTempoDirection(96)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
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
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
      for (int i = 0; i < pitches.length; i++) (i * 480, 480, pitches[i]),
    ]);
    return CorpusPiece(
      id: 'P27',
      title: title,
      category: 'Cambios de tempo y dinamicas',
      musicXmlInput: NotationCorpusBuilders.wrapMusicXml(
        title: title,
        measuresBody: xml,
      ),
      midiInput: NotationCorpusBuilders.buildSmf(
        format: 0,
        ppqn: 480,
        tempoMap: [(0, 120), (1920, 60), (3840, 96)],
        timeSignatures: [(0, 4, 4)],
        keySignatures: [(0, 0)],
        tracks: [midiEvents],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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
}
