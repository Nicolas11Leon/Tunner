import 'notation_corpus_builders.dart';
import 'notation_corpus_models.dart';

class NotationCorpusPart5 {
  const NotationCorpusPart5._();

  static CorpusPiece buildP28DynamicsAndHairpin() {
    const title = 'Dinamicas Expresivas';
    const bpm = 100;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}      <direction placement="below">
        <direction-type>
          <dynamics>
            <pp/>
          </dynamics>
        </direction-type>
        <sound dynamics="36"/>
      </direction>
${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'D', alter: 0, octave: 4, duration: 4, type: 'quarter')}      <direction placement="below">
        <direction-type>
          <dynamics>
            <mf/>
          </dynamics>
        </direction-type>
        <sound dynamics="80"/>
      </direction>
${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 4, type: 'quarter')}${NotationCorpusBuilders.xmlNote(step: 'F', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
      <direction placement="below">
        <direction-type>
          <dynamics>
            <ff/>
          </dynamics>
        </direction-type>
        <sound dynamics="120"/>
      </direction>
${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 8, type: 'half')}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 8, type: 'half')}    </measure>
''';
    final midiEvents = [
      RawMidiMsg(0, [0x90, 60, 36]),
      RawMidiMsg(480, [0x80, 60, 0]),
      RawMidiMsg(480, [0x90, 62, 36]),
      RawMidiMsg(960, [0x80, 62, 0]),
      RawMidiMsg(960, [0x90, 64, 80]),
      RawMidiMsg(1440, [0x80, 64, 0]),
      RawMidiMsg(1440, [0x90, 65, 80]),
      RawMidiMsg(1920, [0x80, 65, 0]),
      RawMidiMsg(1920, [0x90, 67, 120]),
      RawMidiMsg(2880, [0x80, 67, 0]),
      RawMidiMsg(2880, [0x90, 72, 120]),
      RawMidiMsg(3840, [0x80, 72, 0]),
    ];
    return CorpusPiece(
      id: 'P28',
      title: title,
      category: 'Cambios de tempo y dinamicas',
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

  static CorpusPiece buildP29PercussionChannel10() {
    const title = 'Percusion Canal 10';
    const bpm = 110;
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm, clefSign: 'percussion', clefLine: 2)}      <note>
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
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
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

  static CorpusPiece buildP30DottedRests() {
    const title = 'Silencios con Puntillo';
    const bpm = 90;
    // m1 (4/4 = 16t): rest(12t dotted half) + G4(4t quarter)
    // m2 (4/4 = 16t): rest(6t dotted quarter) + E4(2t eighth) + rest(3t dotted eighth) + G4(1t 16th) + C5(4t quarter)
    final xml =
        '''    <measure number="1">
${NotationCorpusBuilders.xmlInitialAttributes(divisions: 4, fifths: 0, beats: 4, beatType: 4, bpm: bpm)}${NotationCorpusBuilders.xmlRest(duration: 12, type: 'half', dots: 1)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 4, type: 'quarter')}    </measure>
    <measure number="2">
${NotationCorpusBuilders.xmlRest(duration: 6, type: 'quarter', dots: 1)}${NotationCorpusBuilders.xmlNote(step: 'E', alter: 0, octave: 4, duration: 2, type: 'eighth')}${NotationCorpusBuilders.xmlRest(duration: 3, type: 'eighth', dots: 1)}${NotationCorpusBuilders.xmlNote(step: 'G', alter: 0, octave: 4, duration: 1, type: '16th')}${NotationCorpusBuilders.xmlNote(step: 'C', alter: 0, octave: 5, duration: 4, type: 'quarter')}    </measure>
''';
    // m1 starts at 0..1920: rest 0..1440, G4 1440..1920
    // m2 starts at 1920..3840: rest 1920..2640, E4 2640..2880, rest 2880..3240, G4 3240..3360, C5 3360..3840
    final midiEvents = NotationCorpusBuilders.midiFromTimedNotes([
      (1440, 480, 67),
      (2640, 240, 64),
      (3240, 120, 67),
      (3360, 480, 72),
    ]);
    return CorpusPiece(
      id: 'P30',
      title: title,
      category: 'Percusion Canal 10 y silencios con puntillo',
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
}
