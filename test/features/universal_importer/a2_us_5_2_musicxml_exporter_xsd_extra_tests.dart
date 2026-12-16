part of 'a2_us_5_2_musicxml_exporter_xsd_test.dart';

void _registerAdvancedMusicXmlTests() {
  test(
    'Orden estricto XSD 4.0 en score-partwise, part, measure, attributes, note, direction y harmony',
    () {
      final fullSong = _buildMultiPartFullSongScore();
      final xml = exporter.exportFullSongScore(fullSong);
      assertValidMusicXml40Xsd(
        xml,
        contextLabel: 'FullSongScore strict XSD order',
      );

      final doc = XmlDocument.parse(xml);
      final root = doc.rootElement;
      expect(root.name.local, equals('score-partwise'));
      expect(root.getAttribute('version'), equals('4.0'));

      // Orden en <score-partwise>: work, identification, part-list, part+
      final rootTags = root.childElements.map((e) => e.name.local).toList();
      expect(
        rootTags.sublist(0, 4),
        equals(['work', 'identification', 'part-list', 'part']),
      );

      // Orden en <direction>: direction-type antes de sound
      for (final dir in doc.findAllElements('direction')) {
        final children = dir.childElements.map((e) => e.name.local).toList();
        expect(children, contains('direction-type'));
        final dtIdx = children.indexOf('direction-type');
        final soundIdx = children.indexOf('sound');
        if (soundIdx != -1) {
          expect(dtIdx, lessThan(soundIdx));
        }
      }

      // Orden en <note>: accidental siempre despues de type/dot y antes de time-modification/staff/notations
      for (final note in doc.findAllElements('note')) {
        final tags = note.childElements.map((e) => e.name.local).toList();
        final accIdx = tags.indexOf('accidental');
        final durIdx = tags.indexOf('duration');
        final typeIdx = tags.indexOf('type');
        final tmIdx = tags.indexOf('time-modification');
        final staffIdx = tags.indexOf('staff');
        final notIdx = tags.indexOf('notations');
        if (accIdx != -1) {
          if (durIdx != -1) expect(accIdx, greaterThan(durIdx));
          if (typeIdx != -1) expect(accIdx, greaterThan(typeIdx));
          if (tmIdx != -1) expect(accIdx, lessThan(tmIdx));
          if (staffIdx != -1) expect(accIdx, lessThan(staffIdx));
          if (notIdx != -1) expect(accIdx, lessThan(notIdx));
        }
      }
    },
  );

  test(
    'Exporta todas las partes de FullSongScore con clave real, score-instrument, midi-instrument y harmony',
    () {
      final fullSong = _buildMultiPartFullSongScore();
      final xml = exporter.exportFullSongScore(fullSong);
      assertValidMusicXml40Xsd(
        xml,
        contextLabel: 'FullSongScore multi-part export',
      );

      final doc = XmlDocument.parse(xml);
      final scoreParts = doc.findAllElements('score-part').toList();
      final parts = doc.findAllElements('part').toList();

      expect(scoreParts.length, equals(4));
      expect(parts.length, equals(4));

      // Verificar instrumentos y programas MIDI (1-based en MusicXML)
      final midiPrograms = scoreParts
          .map(
            (sp) => sp
                .getElement('midi-instrument')
                ?.getElement('midi-program')
                ?.innerText
                .trim(),
          )
          .toList();
      expect(midiPrograms, equals(['1', '43', '74', '1']));

      final scoreInstrNames = scoreParts
          .map(
            (sp) => sp
                .getElement('score-instrument')
                ?.getElement('instrument-name')
                ?.innerText
                .trim(),
          )
          .toList();
      expect(
        scoreInstrNames,
        equals(['piano_grand', 'cello_solo', 'flute_solo', 'drum_kit']),
      );

      // Verificar clave real por parte
      final partClefs = parts.map((p) {
        return p
            .findElements('measure')
            .first
            .getElement('attributes')!
            .findElements('clef')
            .map(
              (c) =>
                  '${c.getElement('sign')?.innerText.trim()}:${c.getElement('line')?.innerText.trim() ?? ''}',
            )
            .toList();
      }).toList();

      expect(partClefs[0], equals(['G:2', 'F:4'])); // Piano Grand Staff
      expect(partClefs[1], equals(['F:4'])); // Cello (bass)
      expect(partClefs[2], equals(['G:2'])); // Flute (treble)
      expect(partClefs[3], equals(['percussion:2'])); // Drums (percussion)

      // Verificar <harmony> exportado por parte desde ChordTrack
      for (final part in parts) {
        final harmonies = part.findAllElements('harmony').toList();
        expect(harmonies.length, equals(2));
        expect(
          harmonies[0].getElement('root')?.getElement('root-step')?.innerText,
          equals('C'),
        );
        expect(
          harmonies[0].getElement('kind')?.innerText.trim(),
          equals('major-seventh'),
        );
        expect(
          harmonies[1].getElement('root')?.getElement('root-step')?.innerText,
          equals('G'),
        );
        expect(
          harmonies[1].getElement('bass')?.getElement('bass-step')?.innerText,
          equals('B'),
        );
      }

      // Verificar percusion con <unpitched> y canal MIDI 10
      final drumsMidiChannel = scoreParts[3]
          .getElement('midi-instrument')
          ?.getElement('midi-channel')
          ?.innerText
          .trim();
      expect(drumsMidiChannel, equals('10'));
      expect(parts[3].findAllElements('unpitched'), isNotEmpty);
    },
  );

  test(
    'Rastrea alteraciones cronologicamente entre multiples voces del mismo pentagrama',
    () {
      final score = HierarchicalScore(
        title: 'Alteraciones Multi-Voz Cronologicas',
        baseBpm: 90,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: TimeSignature.commonTime44,
            notes: [
              // Voz 1 en tick 0: Do#4 (sharp), en tick 8: Do4 (ya cancelado por Voz 2 en tick 4 -> sin natural)
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: 8,
                noteName: 'Do#4',
                voice: 1,
              ),
              HierarchicalNote.note(
                startTick: 8,
                durationTicks: 8,
                noteName: 'Do4',
                voice: 1,
              ),
              // Voz 2 en tick 4: Do4 (cancela el Do#4 de Voz 1 -> natural), en tick 12: Do#4 (sharp)
              HierarchicalNote.rest(startTick: 0, durationTicks: 4, voice: 2),
              HierarchicalNote.note(
                startTick: 4,
                durationTicks: 8,
                noteName: 'Do4',
                voice: 2,
              ),
              HierarchicalNote.note(
                startTick: 12,
                durationTicks: 4,
                noteName: 'Do#4',
                voice: 2,
              ),
            ],
          ),
        ],
      );

      final xml = exporter.exportScore(score: score, title: score.title);
      assertValidMusicXml40Xsd(
        xml,
        contextLabel: 'Multi-voice chronological accidentals',
      );

      final doc = XmlDocument.parse(xml);
      final pitched = doc
          .findAllElements('note')
          .where((n) => n.getElement('pitch') != null)
          .toList();
      expect(pitched.length, equals(4));

      // Orden en XML: Voz 1 (tick 0 Do#4, tick 8 Do4), luego Voz 2 (tick 4 Do4, tick 12 Do#4)
      expect(
        pitched[0].getElement('accidental')?.innerText.trim(),
        equals('sharp'),
      );
      expect(pitched[1].getElement('accidental'), isNull);
      expect(
        pitched[2].getElement('accidental')?.innerText.trim(),
        equals('natural'),
      );
      expect(
        pitched[3].getElement('accidental')?.innerText.trim(),
        equals('sharp'),
      );
    },
  );

  test(
    'FullSongScore soporta claves alto/tenor, transpose, notas de gracia y particion de compas',
    () {
      final range = theory.Range(
        minPitch: theory.SpelledPitch.parse('C2'),
        maxPitch: theory.SpelledPitch.parse('C7'),
      );
      final song = theory.FullSongScore(
        metadata: const theory.SongMetadata(
          title: 'Cuerdas y Vientos',
          composer: 'Tunner Test',
          initialTempo: 84.0,
        ),
        parts: [
          theory.Part(
            id: 'viola',
            instrumentId: 'Viola',
            gmProgram: 41,
            bank: 0,
            channel: 0,
            staves: const [theory.StaveConfig(clef: theory.ClefType.alto)],
            transposition: theory.Interval.unison,
            range: range,
          ),
          theory.Part(
            id: 'clarinet',
            instrumentId: 'Clarinet in Bb',
            gmProgram: 71,
            bank: 0,
            channel: 1,
            staves: const [theory.StaveConfig(clef: theory.ClefType.tenor)],
            transposition: const theory.Interval(-1, -2),
            range: range,
          ),
        ],
        measures: [
          theory.TheoryMeasure(
            measureNumber: 1,
            timeSignature: theory.TimeSignature.commonTime44,
            voices: {
              1: [
                theory.ExpressiveNote(
                  pitch: theory.SpelledPitch.parse('D4'),
                  duration: theory.MusicalDuration.eighth,
                  grace: true,
                ),
                theory.ExpressiveNote(
                  pitch: theory.SpelledPitch.parse('C4'),
                  duration: theory.MusicalDuration.dottedHalf,
                ),
                // Blanca en el tiempo 4 (1920 ticks) -> cruza a compas 2 (960 + 960 ligadas)
                theory.ExpressiveNote(
                  pitch: theory.SpelledPitch.parse('E4'),
                  duration: theory.MusicalDuration.half,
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
                  pitch: null,
                  duration: theory.MusicalDuration.dottedHalf,
                ),
              ],
            },
          ),
        ],
        form: const theory.SongForm(sections: []),
        chordTrack: theory.ChordTrack(entries: {}),
      );

      final xml = exporter.exportFullSongScore(song);
      assertValidMusicXml40Xsd(
        xml,
        contextLabel: 'FullSongScore alto/tenor/transpose/grace/split',
      );

      final doc = XmlDocument.parse(xml);
      final parts = doc.findAllElements('part').toList();
      expect(parts.length, equals(2));

      // Viola: clave de Do en 3a (C:3)
      final violaClef = parts[0]
          .findElements('measure')
          .first
          .getElement('attributes')!
          .getElement('clef')!;
      expect(violaClef.getElement('sign')?.innerText.trim(), equals('C'));
      expect(violaClef.getElement('line')?.innerText.trim(), equals('3'));

      // Clarinete: clave de Do en 4a (C:4) y <transpose>
      final clarAttrs = parts[1]
          .findElements('measure')
          .first
          .getElement('attributes')!;
      expect(
        clarAttrs.getElement('clef')?.getElement('sign')?.innerText.trim(),
        equals('C'),
      );
      expect(
        clarAttrs.getElement('clef')?.getElement('line')?.innerText.trim(),
        equals('4'),
      );
      expect(
        clarAttrs
            .getElement('transpose')
            ?.getElement('chromatic')
            ?.innerText
            .trim(),
        equals('-2'),
      );

      // Nota de gracia sin <duration>
      final graceNotes = parts[0]
          .findAllElements('note')
          .where((n) => n.getElement('grace') != null)
          .toList();
      expect(graceNotes.length, equals(1));
      expect(graceNotes.first.getElement('duration'), isNull);

      // Nota E4 que cruza compas 1 -> compas 2 ligada
      final m0LastNote = parts[0]
          .findElements('measure')
          .elementAt(0)
          .findElements('note')
          .last;
      final m1FirstNote = parts[0]
          .findElements('measure')
          .elementAt(1)
          .findElements('note')
          .first;
      expect(
        m0LastNote.getElement('tie')?.getAttribute('type'),
        equals('start'),
      );
      expect(
        m1FirstNote.getElement('tie')?.getAttribute('type'),
        equals('stop'),
      );
    },
  );
}
