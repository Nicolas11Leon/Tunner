part of 'a2_us_5_2_musicxml_exporter_xsd_test.dart';

void _registerLoweringCoverageTests() {
  test('exporters produce valid rest measures for empty scores', () {
    final hierarchicalXml = exporter.exportScore(
      score: HierarchicalScore(title: 'Empty score', measures: []),
    );
    assertValidMusicXml40Xsd(
      hierarchicalXml,
      contextLabel: 'empty hierarchical score fallback',
    );
    final hierarchicalDoc = XmlDocument.parse(hierarchicalXml);
    expect(hierarchicalDoc.findAllElements('measure'), hasLength(1));
    expect(hierarchicalDoc.findAllElements('rest'), hasLength(1));

    final fullScore = theory.FullSongScore(
      metadata: const theory.SongMetadata(title: 'Empty song', initialTempo: 0),
      parts: const [],
      measures: const [],
      form: const theory.SongForm(sections: []),
      chordTrack: theory.ChordTrack(entries: const {}),
    );
    final fullXml = exporter.exportFullSongScore(fullScore);
    assertValidMusicXml40Xsd(fullXml, contextLabel: 'empty FullSongScore');
    final fullDoc = XmlDocument.parse(fullXml);
    expect(fullDoc.findAllElements('score-part'), hasLength(1));
    expect(fullDoc.findAllElements('measure'), hasLength(1));
    expect(fullDoc.findAllElements('rest'), hasLength(1));
    expect(
      fullDoc.findAllElements('sound').first.getAttribute('tempo'),
      equals('120'),
    );

    final range = theory.Range(
      minPitch: theory.SpelledPitch.parse('C2'),
      maxPitch: theory.SpelledPitch.parse('C7'),
    );
    final silentPart = theory.Part(
      id: 'silent',
      instrumentId: 'Silent part',
      gmProgram: 0,
      bank: 0,
      channel: 0,
      staves: const [],
      transposition: theory.Interval.unison,
      range: range,
    );
    final measuresWithoutNotes = [
      for (var measureNumber = 1; measureNumber <= 2; measureNumber++)
        theory.TheoryMeasure(
          measureNumber: measureNumber,
          timeSignature: theory.TimeSignature.commonTime44,
          voices: const {},
        ),
    ];
    final silentXml = exporter.exportFullSongScore(
      theory.FullSongScore(
        metadata: const theory.SongMetadata(title: 'Silent measures'),
        parts: [silentPart],
        measures: measuresWithoutNotes,
        form: const theory.SongForm(sections: []),
        chordTrack: theory.ChordTrack(entries: const {}),
      ),
    );
    assertValidMusicXml40Xsd(silentXml, contextLabel: 'measures without notes');
    expect(XmlDocument.parse(silentXml).findAllElements('rest'), isNotEmpty);
  });

  test('per-part measures and chord tracks override shared score data', () {
    final range = theory.Range(
      minPitch: theory.SpelledPitch.parse('C2'),
      maxPitch: theory.SpelledPitch.parse('C7'),
    );
    final part = theory.Part(
      id: 'solo',
      instrumentId: 'Solo instrument',
      gmProgram: 0,
      bank: 0,
      channel: 0,
      staves: const [],
      transposition: theory.Interval.unison,
      range: range,
    );
    final sharedMeasure = theory.TheoryMeasure(
      measureNumber: 1,
      timeSignature: theory.TimeSignature.commonTime44,
      voices: {
        1: [
          theory.ExpressiveNote(
            pitch: theory.SpelledPitch.parse('C4'),
            duration: theory.MusicalDuration.whole,
          ),
        ],
      },
    );
    final partMeasure = theory.TheoryMeasure(
      measureNumber: 7,
      timeSignature: theory.TimeSignature.additive([3, 2], 8),
      voices: {
        1: [
          theory.ExpressiveNote(
            pitch: theory.SpelledPitch.parse('D5'),
            duration: theory.MusicalDuration.whole,
          ),
        ],
      },
    );
    final score = theory.FullSongScore(
      metadata: const theory.SongMetadata(title: 'Part override'),
      parts: [part],
      measures: [sharedMeasure],
      form: const theory.SongForm(sections: []),
      chordTrack: theory.ChordTrack(
        entries: {1: theory.ChordSymbol.parse('Cmaj7')},
      ),
    );

    final xml = exporter.exportFullSongScore(
      score,
      partMeasures: {
        'solo': [partMeasure],
      },
      partChordTracks: {
        'solo': theory.ChordTrack(entries: {7: theory.ChordSymbol.parse('G7')}),
      },
    );
    assertValidMusicXml40Xsd(xml, contextLabel: 'per-part score overrides');
    final doc = XmlDocument.parse(xml);
    expect(doc.findAllElements('measure').first.getAttribute('number'), '7');
    expect(doc.findAllElements('step').map((e) => e.innerText), contains('D'));
    expect(doc.findAllElements('root-step').single.innerText, 'G');
    expect(
      doc.findAllElements('root-step').map((e) => e.innerText),
      isNot(contains('C')),
    );
  });

  test(
    'tempo boundaries, exact tuplets, and cross-measure duration are preserved',
    () {
      final range = theory.Range(
        minPitch: theory.SpelledPitch.parse('C2'),
        maxPitch: theory.SpelledPitch.parse('C7'),
      );
      final part = theory.Part(
        id: 'voice',
        instrumentId: 'Voice',
        gmProgram: 0,
        bank: 0,
        channel: 0,
        staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
        transposition: theory.Interval.unison,
        range: range,
      );
      final score = theory.FullSongScore(
        metadata: const theory.SongMetadata(
          title: 'Tempo and tuplets',
          initialTempo: 100,
        ),
        parts: [part],
        measures: [
          theory.TheoryMeasure(
            measureNumber: 1,
            timeSignature: theory.TimeSignature.commonTime44,
            voices: {
              1: [
                theory.ExpressiveNote(
                  pitch: theory.SpelledPitch.parse('C4'),
                  duration: theory.MusicalDuration(
                    base: theory.NoteDurationBase.eighth,
                    tuplet: theory.TupletRatio.triplet,
                  ),
                ),
                theory.ExpressiveNote(
                  pitch: theory.SpelledPitch.parse('E4'),
                  duration: theory.MusicalDuration(
                    base: theory.NoteDurationBase.whole,
                    dots: 1,
                  ),
                  dynamic: 'mf',
                  lyric: 'a',
                  articulations: const ['staccato'],
                  slur: true,
                ),
              ],
            },
          ),
          theory.TheoryMeasure(
            measureNumber: 2,
            timeSignature: theory.TimeSignature.commonTime44,
            voices: {
              1: [
                theory.ExpressiveNote(
                  pitch: theory.SpelledPitch.parse('G4'),
                  duration: theory.MusicalDuration(
                    base: theory.NoteDurationBase.whole,
                    dots: 1,
                  ),
                ),
              ],
            },
          ),
        ],
        form: const theory.SongForm(sections: []),
        chordTrack: theory.ChordTrack(entries: const {}),
      );
      final xml = exporter.exportFullSongScore(
        score,
        partMeasures: null,
        partChordTracks: null,
      );
      assertValidMusicXml40Xsd(
        xml,
        contextLabel: 'tuplet and cross-measure score',
      );
      final doc = XmlDocument.parse(xml);
      final triplet = doc.findAllElements('time-modification').first;
      expect(triplet.getElement('actual-notes')?.innerText, '3');
      expect(triplet.getElement('normal-notes')?.innerText, '2');
      expect(doc.findAllElements('measure'), hasLength(4));
      expect(
        doc.findAllElements('tie').map((e) => e.getAttribute('type')),
        contains('start'),
      );
      expect(
        doc.findAllElements('tie').map((e) => e.getAttribute('type')),
        contains('stop'),
      );
      expect(doc.findAllElements('lyric'), isNotEmpty);
    },
  );

  test(
    'hierarchical tempo events map to local ticks at measure boundaries',
    () {
      final score = HierarchicalScore(
        title: 'Tempo boundaries',
        baseBpm: 110,
        schemaVersion: HierarchicalScore.currentSchemaVersion,
        ticksPerQuarter: theory.ppq,
        tempoMap: theory.TempoMap.fromEvents([
          theory.TempoEvent(tick: 0, bpm: 100),
          theory.TempoEvent(tick: 3840, bpm: 90),
          theory.TempoEvent(tick: 7680, bpm: 80),
        ]),
        measures: [
          for (var index = 0; index < 2; index++)
            MeasureEntity(
              index: index,
              timeSignature: const TimeSignature(4, 4),
              ticksPerQuarter: theory.ppq,
              notes: [
                index == 0
                    ? HierarchicalNote.note(
                        startTick: 0,
                        durationTicks: 3840,
                        noteName: 'Do4',
                        articulation: 'staccato',
                      )
                    : HierarchicalNote.rest(startTick: 0, durationTicks: 3840),
              ],
            ),
        ],
      );
      final xml = exporter.exportScore(score: score);
      assertValidMusicXml40Xsd(
        xml,
        contextLabel: 'tempo events at measure boundaries',
      );
      final doc = XmlDocument.parse(xml);
      expect(doc.findAllElements('sound').map((e) => e.getAttribute('tempo')), [
        '100',
        '90',
        '80',
      ]);
      final directionsInSecondMeasure = doc
          .findAllElements('measure')
          .last
          .findAllElements('direction')
          .toList();
      expect(directionsInSecondMeasure, hasLength(2));
      expect(
        directionsInSecondMeasure.last.getAttribute('placement'),
        isNotNull,
      );
    },
  );

  test('a note at the exact measure boundary advances to the next measure', () {
    final range = theory.Range(
      minPitch: theory.SpelledPitch.parse('C2'),
      maxPitch: theory.SpelledPitch.parse('C7'),
    );
    final part = theory.Part(
      id: 'boundary',
      instrumentId: 'Boundary part',
      gmProgram: 0,
      bank: 0,
      channel: 0,
      staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
      transposition: theory.Interval.unison,
      range: range,
    );
    final score = theory.FullSongScore(
      metadata: const theory.SongMetadata(title: 'Exact measure boundary'),
      parts: [part],
      measures: [
        theory.TheoryMeasure(
          measureNumber: 1,
          timeSignature: theory.TimeSignature.commonTime44,
          voices: {
            1: [
              theory.ExpressiveNote(
                pitch: theory.SpelledPitch.parse('C4'),
                duration: theory.MusicalDuration.whole,
              ),
              theory.ExpressiveNote(
                pitch: theory.SpelledPitch.parse('D4'),
                duration: theory.MusicalDuration.quarter,
              ),
            ],
          },
        ),
      ],
      form: const theory.SongForm(sections: []),
      chordTrack: theory.ChordTrack(entries: const {}),
    );
    final xml = exporter.exportFullSongScore(score);
    assertValidMusicXml40Xsd(
      xml,
      contextLabel: 'note at exact measure boundary',
    );
    final measures = XmlDocument.parse(xml).findAllElements('measure').toList();
    expect(measures, hasLength(2));
    expect(measures[0].findAllElements('step').map((e) => e.innerText), ['C']);
    expect(measures[1].findAllElements('step').map((e) => e.innerText), ['D']);
  });
}
