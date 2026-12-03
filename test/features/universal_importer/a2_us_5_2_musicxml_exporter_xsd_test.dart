import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/domain/canonical_musicxml_exporter.dart';
import 'package:xml/xml.dart';

import '../../golden_notation/musicxml_xsd_offline_validator.dart';

void main() {
  const exporter = CanonicalMusicXmlExporter();
  late MusicXmlXsdOfflineValidator offlineValidator;
  late bool hasXmllint;

  setUpAll(() {
    offlineValidator = MusicXmlXsdOfflineValidator.fromFile();
    hasXmllint = _isXmllintAvailable();
  });

  void assertValidMusicXml40Xsd(String xml, {required String contextLabel}) {
    final offlineResult = offlineValidator.validateXml(xml);
    expect(
      offlineResult.isValid,
      isTrue,
      reason:
          '$contextLabel failed offline XSD 4.0 validation:\n${offlineResult.formatSummary()}',
    );

    if (hasXmllint) {
      final tempDir = Directory.systemTemp.createTempSync('tunner_xsd_test_');
      try {
        final xmlFile = File('${tempDir.path}/exported.musicxml');
        xmlFile.writeAsStringSync(xml);
        final xsdPath = _resolveXsdPath();
        final proc = Process.runSync('xmllint', [
          '--noout',
          '--schema',
          xsdPath,
          xmlFile.path,
        ]);
        expect(
          proc.exitCode,
          equals(0),
          reason:
              '$contextLabel failed xmllint XSD 4.0 validation (exit ${proc.exitCode}):\n${proc.stderr}\n${proc.stdout}',
        );
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    }
  }

  group('A2-US-5.2: Exportador MusicXML 4.0 Valido contra XSD', () {
    test(
      'Emite tie start/stop y tied start/stop en ligaduras intra-compas, inter-compas y encadenadas',
      () {
        final score = HierarchicalScore(
          title: 'Ligaduras Completas',
          baseBpm: 100,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                  isTied: true,
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Do4',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'La4',
                  isTied: true,
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'La4',
                  isTied: true,
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'La4',
                ),
                HierarchicalNote.rest(startTick: 4, durationTicks: 12),
              ],
            ),
          ],
        );

        final xml = exporter.exportScore(score: score, title: score.title);
        assertValidMusicXml40Xsd(xml, contextLabel: 'Ties score');

        final doc = XmlDocument.parse(xml);
        final notes = doc.findAllElements('note').toList();

        // Nota 0: Do4 tie start
        expect(
          notes[0].findElements('tie').map((e) => e.getAttribute('type')),
          equals(['start']),
        );
        expect(
          notes[0]
              .getElement('notations')!
              .findElements('tied')
              .map((e) => e.getAttribute('type')),
          equals(['start']),
        );

        // Nota 1: Do4 tie stop
        expect(
          notes[1].findElements('tie').map((e) => e.getAttribute('type')),
          equals(['stop']),
        );
        expect(
          notes[1]
              .getElement('notations')!
              .findElements('tied')
              .map((e) => e.getAttribute('type')),
          equals(['stop']),
        );

        // Nota 2: La4 inicio de cadena (start)
        expect(
          notes[2].findElements('tie').map((e) => e.getAttribute('type')),
          equals(['start']),
        );

        // Nota 3: La4 eslabon intermedio (stop + start en orden XSD)
        expect(
          notes[3].findElements('tie').map((e) => e.getAttribute('type')),
          equals(['stop', 'start']),
        );
        expect(
          notes[3]
              .getElement('notations')!
              .findElements('tied')
              .map((e) => e.getAttribute('type')),
          equals(['stop', 'start']),
        );

        // Nota 4 (compas 2): La4 fin de cadena (stop)
        expect(
          notes[4].findElements('tie').map((e) => e.getAttribute('type')),
          equals(['stop']),
        );
        expect(
          notes[4]
              .getElement('notations')!
              .findElements('tied')
              .map((e) => e.getAttribute('type')),
          equals(['stop']),
        );
      },
    );

    test(
      'Particiona metricamente figuras que cruzan la barra de compas y duraciones irregulares o tuplas',
      () {
        final score = HierarchicalScore(
          title: 'Particion Metrica y Tuplas',
          baseBpm: 96,
          schemaVersion: HierarchicalScore.currentSchemaVersion,
          ticksPerQuarter: theory.ppq,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              notes: [
                // 3 tresillos de corchea (320 * 3 = 960 ticks)
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 320,
                  noteName: 'Do4',
                ),
                HierarchicalNote.note(
                  startTick: 320,
                  durationTicks: 320,
                  noteName: 'Re4',
                ),
                HierarchicalNote.note(
                  startTick: 640,
                  durationTicks: 320,
                  noteName: 'Mi4',
                ),
                // Figura compuesta irregular: 1200 ticks (negra 960 + semicorchea 240)
                HierarchicalNote.note(
                  startTick: 960,
                  durationTicks: 1200,
                  noteName: 'Fa4',
                ),
                // Silencio 720 (corchea con puntillo)
                HierarchicalNote.rest(startTick: 2160, durationTicks: 720),
                // Nota que cruza el compas: inicia en 2880 (tiempo 4) con duracion 1920 (blanca)
                // -> 960 en compas 1 (tie start) + 960 en compas 2 (tie stop)
                HierarchicalNote.note(
                  startTick: 2880,
                  durationTicks: 1920,
                  noteName: 'Sol4',
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              ticksPerQuarter: theory.ppq,
              notes: [
                // El tiempo 0..960 lo llena la continuacion ligada desde compas 1
                HierarchicalNote.note(
                  startTick: 960,
                  durationTicks: 2880,
                  noteName: 'Do5',
                ),
              ],
            ),
          ],
        );

        final xml = exporter.exportScore(score: score, title: score.title);
        assertValidMusicXml40Xsd(
          xml,
          contextLabel: 'Metric split & tuplets score',
        );

        final doc = XmlDocument.parse(xml);
        final measures = doc.findAllElements('measure').toList();
        expect(measures.length, equals(2));

        // Verificar tresillos con <time-modification> 3/2
        final timeMods = measures[0]
            .findAllElements('time-modification')
            .toList();
        expect(timeMods.length, equals(3));
        for (final tm in timeMods) {
          expect(tm.getElement('actual-notes')?.innerText.trim(), equals('3'));
          expect(tm.getElement('normal-notes')?.innerText.trim(), equals('2'));
        }

        // Verificar particion de Fa4 (1200 -> 960 + 240 ligadas)
        final m0Notes = measures[0].findElements('note').toList();
        final faNotes = m0Notes
            .where(
              (n) =>
                  n.getElement('pitch')?.getElement('step')?.innerText == 'F',
            )
            .toList();
        expect(faNotes.length, equals(2));
        expect(
          faNotes[0].getElement('duration')?.innerText.trim(),
          equals('960'),
        );
        expect(
          faNotes[0].getElement('type')?.innerText.trim(),
          equals('quarter'),
        );
        expect(
          faNotes[0].getElement('tie')?.getAttribute('type'),
          equals('start'),
        );
        expect(
          faNotes[1].getElement('duration')?.innerText.trim(),
          equals('240'),
        );
        expect(faNotes[1].getElement('type')?.innerText.trim(), equals('16th'));
        expect(
          faNotes[1].getElement('tie')?.getAttribute('type'),
          equals('stop'),
        );

        // Verificar particion de Sol4 que cruza compas 1 -> compas 2
        final solM0 = m0Notes.last;
        expect(
          solM0.getElement('pitch')?.getElement('step')?.innerText,
          equals('G'),
        );
        expect(solM0.getElement('duration')?.innerText.trim(), equals('960'));
        expect(solM0.getElement('tie')?.getAttribute('type'), equals('start'));
        expect(
          solM0
              .getElement('notations')
              ?.getElement('tied')
              ?.getAttribute('type'),
          equals('start'),
        );

        final m1Notes = measures[1].findElements('note').toList();
        final solM1 = m1Notes.first;
        expect(
          solM1.getElement('pitch')?.getElement('step')?.innerText,
          equals('G'),
        );
        expect(solM1.getElement('duration')?.innerText.trim(), equals('960'));
        expect(solM1.getElement('tie')?.getAttribute('type'), equals('stop'));
        expect(
          solM1
              .getElement('notations')
              ?.getElement('tied')
              ?.getAttribute('type'),
          equals('stop'),
        );
      },
    );

    test(
      'Voces multiples con <backup> y <forward> positivos sin duraciones cero',
      () {
        final score = HierarchicalScore(
          title: 'Polifonia Voces y Huecos',
          baseBpm: 110,
          staffCount: 2,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                // Voz 1 Staff 1: silencio implicito/hueco inicial de 4 ticks, luego blanca en tick 4 y negra en tick 12
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 8,
                  noteName: 'Mi5',
                  voice: 1,
                  staff: 1,
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Sol5',
                  voice: 1,
                  staff: 1,
                ),
                // Voz 2 Staff 2: acorde en tick 0 (redonda)
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 16,
                  noteName: 'Do3',
                  voice: 2,
                  staff: 2,
                ),
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 16,
                  noteName: 'Sol3',
                  voice: 2,
                  staff: 2,
                ),
              ],
            ),
          ],
        );

        final xml = exporter.exportScore(score: score, title: score.title);
        assertValidMusicXml40Xsd(
          xml,
          contextLabel: 'Multi-voice backup/forward',
        );

        final doc = XmlDocument.parse(xml);
        final measure = doc.findAllElements('measure').first;
        final backups = measure.findElements('backup').toList();
        final forwards = measure.findElements('forward').toList();

        expect(backups.length, equals(1));
        expect(
          int.parse(backups.first.getElement('duration')!.innerText.trim()),
          equals(16),
        );
        expect(forwards.length, equals(1));
        expect(
          int.parse(forwards.first.getElement('duration')!.innerText.trim()),
          equals(4),
        );
        expect(measure.findAllElements('chord').length, equals(1));
      },
    );

    test(
      'Maquina de alteraciones por compas emite becuadros al cancelar previa o armadura y omite redundantes',
      () {
        final score = HierarchicalScore(
          title: 'Alteraciones y Becuadros',
          baseBpm: 100,
          measures: [
            // Compas 1 en Fa Mayor (fifths = -1 -> Bb en armadura)
            MeasureEntity(
              index: 0,
              keySignatureFifths: -1,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                // Sib4 pertenece a la armadura -> sin accidental
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Sib4',
                ),
                // Si4 cancela la armadura -> accidental=natural
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Si4',
                ),
                // Si4 repetido en el mismo compas -> sin accidental
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Si4',
                ),
                // Sib4 vuelve a bemol en el mismo compas -> accidental=flat
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Sib4',
                ),
              ],
            ),
            // Compas 2 en Fa Mayor: estado reiniciado, ademas independencia de octava
            MeasureEntity(
              index: 1,
              keySignatureFifths: -1,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                // Fa#4 -> sharp
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Fa#4',
                ),
                // Fa5 (octava diferente) sigue natural segun armadura -> sin accidental
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Fa5',
                ),
                // Fa4 (misma octava que Fa#4) -> natural
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Fa4',
                ),
                // Sib4 (estado reiniciado a armadura) -> sin accidental
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Sib4',
                ),
              ],
            ),
          ],
        );

        final xml = exporter.exportScore(score: score, title: score.title);
        assertValidMusicXml40Xsd(xml, contextLabel: 'Accidental state machine');

        final doc = XmlDocument.parse(xml);
        final measures = doc.findAllElements('measure').toList();

        final m0Notes = measures[0].findElements('note').toList();
        expect(m0Notes[0].getElement('accidental'), isNull);
        expect(
          m0Notes[1].getElement('accidental')?.innerText.trim(),
          equals('natural'),
        );
        expect(m0Notes[2].getElement('accidental'), isNull);
        expect(
          m0Notes[3].getElement('accidental')?.innerText.trim(),
          equals('flat'),
        );

        final m1Notes = measures[1].findElements('note').toList();
        expect(
          m1Notes[0].getElement('accidental')?.innerText.trim(),
          equals('sharp'),
        );
        expect(m1Notes[1].getElement('accidental'), isNull);
        expect(
          m1Notes[2].getElement('accidental')?.innerText.trim(),
          equals('natural'),
        );
        expect(m1Notes[3].getElement('accidental'), isNull);
      },
    );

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
          chordTrack: const theory.ChordTrack(entries: {}),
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
  });
}

bool _isXmllintAvailable() {
  try {
    final result = Process.runSync('which', ['xmllint']);
    return result.exitCode == 0;
  } catch (_) {
    return false;
  }
}

String _resolveXsdPath() {
  const relative = 'test/fixtures/musicxml/musicxml_4_0.xsd';
  if (File(relative).existsSync()) return relative;
  var dir = Directory.current;
  for (int i = 0; i < 6; i++) {
    final candidate = '${dir.path}${Platform.pathSeparator}$relative';
    if (File(candidate).existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return relative;
}

theory.FullSongScore _buildMultiPartFullSongScore() {
  final defaultRange = theory.Range(
    minPitch: theory.SpelledPitch.parse('C2'),
    maxPitch: theory.SpelledPitch.parse('C7'),
  );
  return theory.FullSongScore(
    metadata: const theory.SongMetadata(
      title: 'Cuarteto Concertante XSD 4.0',
      composer: 'Compositor Tunner',
      lyricist: 'Letrista Tunner',
      copyright: '2026 Tunner Project',
      initialTempo: 108.0,
    ),
    parts: [
      theory.Part(
        id: 'piano',
        instrumentId: 'piano_grand',
        gmProgram: 0,
        bank: 0,
        channel: 0,
        staves: const [
          theory.StaveConfig(clef: theory.ClefType.treble),
          theory.StaveConfig(clef: theory.ClefType.bass),
        ],
        transposition: theory.Interval.unison,
        range: defaultRange,
      ),
      theory.Part(
        id: 'cello',
        instrumentId: 'cello_solo',
        gmProgram: 42,
        bank: 0,
        channel: 1,
        staves: const [theory.StaveConfig(clef: theory.ClefType.bass)],
        transposition: theory.Interval.unison,
        range: defaultRange,
      ),
      theory.Part(
        id: 'flute',
        instrumentId: 'flute_solo',
        gmProgram: 73,
        bank: 0,
        channel: 2,
        staves: const [theory.StaveConfig(clef: theory.ClefType.treble)],
        transposition: theory.Interval.unison,
        range: defaultRange,
      ),
      theory.Part(
        id: 'drums',
        instrumentId: 'drum_kit',
        gmProgram: 0,
        bank: 127,
        channel: 9,
        staves: const [theory.StaveConfig(clef: theory.ClefType.percussion)],
        transposition: theory.Interval.unison,
        range: defaultRange,
      ),
    ],
    measures: [
      theory.TheoryMeasure(
        measureNumber: 1,
        timeSignature: theory.TimeSignature.commonTime44,
        voices: {
          1: [
            theory.ExpressiveNote(
              pitch: theory.SpelledPitch.parse('C4'),
              duration: theory.MusicalDuration.half,
              voice: 1,
              dynamic: 'mf',
              articulations: const ['tenuto'],
              lyric: 'Sol',
            ),
            theory.ExpressiveNote(
              pitch: theory.SpelledPitch.parse('F#4'),
              duration: theory.MusicalDuration.quarter,
              voice: 1,
            ),
            theory.ExpressiveNote(
              pitch: theory.SpelledPitch.parse('F4'),
              duration: theory.MusicalDuration.quarter,
              voice: 1,
              tie: const theory.NoteTie(start: true),
            ),
          ],
          2: [
            theory.ExpressiveNote(
              pitch: theory.SpelledPitch.parse('C3'),
              duration: theory.MusicalDuration.whole,
              voice: 2,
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
              pitch: theory.SpelledPitch.parse('F4'),
              duration: theory.MusicalDuration.quarter,
              voice: 1,
              tie: const theory.NoteTie(stop: true),
            ),
            theory.ExpressiveNote(
              pitch: null,
              duration: theory.MusicalDuration.quarter,
              voice: 1,
            ),
            theory.ExpressiveNote(
              pitch: theory.SpelledPitch.parse('G4'),
              duration: theory.MusicalDuration.half,
              voice: 1,
            ),
          ],
        },
      ),
    ],
    form: const theory.SongForm(sections: []),
    chordTrack: theory.ChordTrack(
      entries: {
        1: theory.ChordSymbol.parse('Cmaj7'),
        2: theory.ChordSymbol.parse('G7/B'),
      },
    ),
  );
}
