import 'notation_corpus_builders.dart';
import 'notation_corpus_models.dart';

class NotationCorpusPart3 {
  const NotationCorpusPart3._();

  static CorpusPiece buildP19QuarterTriplets() {
    const title = 'Tresillos de Negras';
    const bpm = 100;
    // divisions=12: quarter triplet = 8, half = 24.
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 12, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 8, type: 'quarter', actualNotes: 3, normalNotes: 2, tupletStart: true)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 8, type: 'quarter', actualNotes: 3, normalNotes: 2)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 8, type: 'quarter', actualNotes: 3, normalNotes: 2, tupletStop: true)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 24, type: 'half')}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
      (0, 320, 60),
      (320, 320, 62),
      (640, 320, 64),
      (960, 960, 67),
    ]);
    return CorpusPiece(
      id: 'P19',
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

  static CorpusPiece buildP20SixteenthQuintuplets() {
    const title = 'Cincillos de Semicorcheas';
    const bpm = 96;
    // divisions=20: 16th quintuplet = 4 (5 notes = 20 = 1 quarter), quarter = 20.
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 20, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4, tupletStart: true)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4)}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: '16th', actualNotes: 5, normalNotes: 4, tupletStop: true)}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 20, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 20, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 20, type: 'quarter')}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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

  static CorpusPiece buildP21TwoVoicesSingleStaff() {
    const title = 'Dos Voces en un Pentagrama';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 5, duration: 8, type: 'half', voice: 1)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 5, duration: 8, type: 'half', voice: 1)}      <backup>
        <duration>16</duration>
      </backup>
${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter', voice: 2)}    </measure>
''';
    final track1 = NotationCorpusBuilders.midiFromTimedNotes([
      (0, 960, 76),
      (960, 960, 79),
    ], channel: 0);
    final track2 = NotationCorpusBuilders.midiFromTimedNotes([
      (0, 480, 60),
      (480, 480, 62),
      (960, 480, 64),
      (1440, 480, 65),
    ], channel: 1);
    return CorpusPiece(
      id: 'P21',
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
        tracks: [const [], track1, track2],
      ),
      abcInput: NotationCorpusBuilders.wrapAbc(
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

  static CorpusPiece buildP22ChordsTriadsAndSevenths() {
    const title = 'Acordes Triadas y Cuatriadas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'A', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'B', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 5, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter', isChord: true)}    </measure>
''';
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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
}
