import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/data/abc_score_parser.dart';
import 'package:tunner/features/universal_importer/data/midi_score_parser.dart';
import 'package:tunner/features/universal_importer/data/musicxml_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_abc_exporter.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';
import 'package:tunner/features/universal_importer/domain/canonical_musicxml_exporter.dart';
import 'package:tunner/features/universal_importer/domain/canonical_pitch_notation_codec.dart';
import 'package:xml/xml.dart';

import 'musicxml_xsd_offline_validator.dart';
import 'notation_corpus_catalog.dart';

/// Verified known defects per corpus piece ID and roundtrip stage.
/// Every entry was verified by running the suite against the current parsers/exporters.
const Map<String, String> _musicXmlKnownDefects = {
  'P05':
      'Known defect TH-04 (A2-US-5.1): MusicXmlScoreParser destruye ortografia de bemoles al mapear step/alter via escala cromatica en sostenidos',
  'P06':
      'Known defect TH-04 (A2-US-5.1): MusicXmlScoreParser destruye ortografia de bemoles al mapear step/alter via escala cromatica en sostenidos',
  'P07':
      'Known defect TH-04 (A2-US-5.1): MusicXmlScoreParser destruye ortografia de bemoles al mapear step/alter via escala cromatica en sostenidos',
  'P08':
      'Known defect TH-04 (A2-US-5.1): MusicXmlScoreParser destruye ortografia de bemoles al mapear step/alter via escala cromatica en sostenidos',
  'P09':
      'Known defect TH-04 (A2-US-5.1): MusicXmlScoreParser destruye dobles alteraciones al mapear step/alter via escala cromatica',
  'P10':
      'Known defect TH-04 (A2-US-5.1): MusicXmlScoreParser destruye ortografia de bemoles y CanonicalMusicXmlExporter omite estado de becuadros (TH-11, A2-US-5.2)',
  'P11':
      'Known defect TH-05 (A2-US-5.2): CanonicalMusicXmlExporter solo emite <tie type="start"/> y omite <tie type="stop"/>',
  'P12':
      'Known defect TH-05 (A2-US-5.2): CanonicalMusicXmlExporter solo emite <tie type="start"/> y omite <tie type="stop"/>',
  'P13':
      'Known defect TH-05 (A2-US-5.2): CanonicalMusicXmlExporter solo emite <tie type="start"/> y omite <tie type="stop"/>',
  'P18':
      'Known defect TH-07 (A2-US-5.1): MusicXmlScoreParser redondea duraciones a rejilla de semicorcheas (TH-02) sin <time-modification> en tresillos',
  'P19':
      'Known defect TH-07 (A2-US-5.1): MusicXmlScoreParser redondea duraciones a rejilla de semicorcheas (TH-02) sin <time-modification> en tresillos de negras',
  'P20':
      'Known defect TH-07 (A2-US-5.1): MusicXmlScoreParser redondea duraciones a rejilla de semicorcheas (TH-02) sin <time-modification> en cincillos',
  'P24':
      'Known defect TH-06 (A2-US-5.1): MusicXmlScoreParser ignora <transpose> para partes transpositoras en Sib',
  'P25':
      'Known defect TH-06 (A2-US-5.1): MusicXmlScoreParser ignora <transpose> para partes transpositoras en Mib',
  'P26':
      'Known defect TH-06 (A2-US-5.1): MusicXmlScoreParser ignora <transpose> para partes transpositoras en Fa',
  'P27':
      'Known defect TH-14 (A2-US-5.1): MusicXmlScoreParser solo conserva un BPM global y pierde cambios de tempo intra-partitura',
  'P28':
      'Known defect TH-09 (A2-US-5.2): MusicXmlScoreParser y CanonicalMusicXmlExporter descartan <dynamics> expresivas',
  'P29':
      'Known defect TH-12 (A2-US-5.2): MusicXmlScoreParser ignora <unpitched> y CanonicalMusicXmlExporter fija clave de Sol sin soporte de percusion',
};

const String _musicXmlXsdDefectWithDirectionOnly =
    'Known defect TH-09 (A2-US-5.2): CanonicalMusicXmlExporter emite <direction> sin <direction-type>';

const String _musicXmlXsdDefectWithAccidentalOrder =
    'Known defect TH-09 (A2-US-5.2): CanonicalMusicXmlExporter emite <direction> sin <direction-type> y <accidental> antes de <duration>';

const Set<String> _piecesExportingAccidentalBeforeDuration = {
  'P01',
  'P02',
  'P03',
  'P04',
  'P05',
  'P06',
  'P07',
  'P08',
  'P10',
};

const Map<String, String> _midiKnownDefects = {
  'P01':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de Sol Mayor)',
  'P02':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de Re Mayor)',
  'P03':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de La Mayor)',
  'P04':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de Mi Mayor)',
  'P05':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de Fa Mayor) y deletrea en sostenidos',
  'P06':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de Sib Mayor) y deletrea en sostenidos',
  'P07':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de Mib Mayor) y deletrea en sostenidos',
  'P08':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de Lab Mayor) y deletrea en sostenidos',
  'P10':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura)',
  'P12':
      'Known defect TH-22 (A2-US-5.4): MidiScoreParser trunca notas que cruzan la barra de compas sin dividirlas con ligadura (TH-16 A2-US-5.3)',
  'P13':
      'Known defect TH-22 (A2-US-5.4): MidiScoreParser trunca cadena ligada al cruzar la barra de compas sin ligadura (TH-16 A2-US-5.3)',
  'P18':
      'Known defect TH-24 (A2-US-5.4): MidiScoreParser cuantiza a semicorcheas enteras destruyendo tresillos de corcheas',
  'P19':
      'Known defect TH-24 (A2-US-5.4): MidiScoreParser cuantiza a semicorcheas enteras destruyendo tresillos de negras',
  'P20':
      'Known defect TH-24 (A2-US-5.4): MidiScoreParser cuantiza a semicorcheas enteras destruyendo cincillos de semicorcheas',
  'P21':
      'Known defect TH-21 (A2-US-5.4): MidiScoreParser colapsa multiples pistas/canales en voz 1 y pentagrama 1',
  'P23':
      'Known defect TH-21 (A2-US-5.4): MidiScoreParser colapsa pistas de Grand Staff en un solo pentagrama y voz',
  'P24':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de concierto) en instrumento transpositor Sib',
  'P25':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de concierto) en instrumento transpositor Mib',
  'P26':
      'Known defect TH-23 (A2-US-5.4): MidiScoreParser ignora meta evento 0x59 (armadura de concierto) en instrumento transpositor Fa',
  'P27':
      'Known defect TH-19 (A2-US-5.4): MidiScoreParser sobrescribe el BPM global con el ultimo meta evento 0x51 destruyendo el tempo map',
  'P28':
      'Known defect TH-18 (A2-US-5.3): CanonicalMidiExporter fija velocity=96 descartando dinamicas expresivas',
  'P29':
      'Known defect TH-21 (A2-US-5.4): MidiScoreParser importa el canal 10 de percusion como notas melodicas afinadas',
};

const Map<String, String> _abcKnownDefects = {
  'P01':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P02':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P03':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P04':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P05':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P06':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P07':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P08':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser nunca asigna keySignatureFifths en MeasureEntity',
  'P10':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser omite keySignatureFifths y persistencia de alteraciones en compas (TH-27) y CanonicalAbcExporter omite becuadro (TH-26)',
  'P11':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser ignora ligaduras intra-compas "-" sin marcar isTied',
  'P12':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser ignora ligaduras inter-compas "-" sin marcar isTied',
  'P13':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser ignora cadenas de ligaduras "-" sin marcar isTied',
  'P18':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser no soporta grupos irregulares (3 en tresillos de corcheas',
  'P19':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser no soporta grupos irregulares (3 en tresillos de negras',
  'P20':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser no soporta grupos irregulares (5 en cincillos de semicorcheas',
  'P21':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser concatena bloques [V:...] secuencialmente en lugar de separarlos en voces',
  'P23':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser concatena bloques [V:...] de Grand Staff en un solo pentagrama',
  'P24':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser ignora transpose= en cabecera K:/V:',
  'P25':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser ignora transpose= en cabecera K:/V:',
  'P26':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser ignora transpose= en cabecera K:/V:',
  'P27':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser descarta cambios de tempo inline [Q:1/4=...]',
  'P28':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser elimina decoraciones dinamicas !pp!/!mf!/!ff!',
  'P29':
      'Known defect TH-28 (A2-US-5.5): AbcScoreParser ignora clef=perc y %%MIDI channel 10',
};

void main() {
  const xmlParser = MusicXmlScoreParser();
  const xmlExporter = CanonicalMusicXmlExporter();
  const midiParser = MidiScoreParser();
  const midiExporter = CanonicalMidiExporter();
  const abcParser = AbcScoreParser();
  const abcExporter = CanonicalAbcExporter();
  late MusicXmlXsdOfflineValidator xsdValidator;

  setUpAll(() {
    xsdValidator = MusicXmlXsdOfflineValidator.fromFile();
  });

  group('Corpus MusicXML -> Score -> MusicXML (30 piezas)', () {
    for (final piece in NotationCorpusCatalog.pieces) {
      test('${piece.id} ${piece.title}', () async {
        final inputBytes = Uint8List.fromList(utf8.encode(piece.musicXmlInput));
        final parsed1 = await xmlParser.parseScoreData(
          bytes: inputBytes,
          fileName: '${piece.id}.musicxml',
        );

        _assertScoreMatchesExpectation(
          score: parsed1.package.score,
          piece: piece,
          format: 'MusicXML (parse)',
        );
        _assertMusicXmlSpecificSemantics(
          xmlContent: piece.musicXmlInput,
          score: parsed1.package.score,
          piece: piece,
          stage: 'input',
        );

        final exportedXml = xmlExporter.exportToMusicXml(parsed1.package);
        final parsed2 = await xmlParser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exportedXml)),
          fileName: '${piece.id}_roundtrip.musicxml',
        );

        _assertScoreMatchesExpectation(
          score: parsed2.package.score,
          piece: piece,
          format: 'MusicXML (roundtrip)',
        );
        _assertMusicXmlSpecificSemantics(
          xmlContent: exportedXml,
          score: parsed2.package.score,
          piece: piece,
          stage: 'exported',
        );
      }, skip: _musicXmlKnownDefects[piece.id]);
    }
  });

  group('Corpus MusicXML Exportado vs XSD 4.0 Offline (30 piezas)', () {
    for (final piece in NotationCorpusCatalog.pieces) {
      final skipReason =
          _piecesExportingAccidentalBeforeDuration.contains(piece.id)
          ? _musicXmlXsdDefectWithAccidentalOrder
          : _musicXmlXsdDefectWithDirectionOnly;
      test('${piece.id} ${piece.title} [XSD 4.0]', () async {
        final inputBytes = Uint8List.fromList(utf8.encode(piece.musicXmlInput));
        final parsed = await xmlParser.parseScoreData(
          bytes: inputBytes,
          fileName: '${piece.id}.musicxml',
        );
        final exportedXml = xmlExporter.exportToMusicXml(parsed.package);
        final xsdResult = xsdValidator.validateXml(exportedXml);
        expect(
          xsdResult.isValid,
          isTrue,
          reason:
              '${piece.id} exported MusicXML failed XSD:\n${xsdResult.formatSummary()}',
        );
      }, skip: skipReason);
    }
  });

  group('Corpus MIDI -> Score -> MIDI (30 piezas)', () {
    for (final piece in NotationCorpusCatalog.pieces) {
      test('${piece.id} ${piece.title}', () async {
        final parsed1 = await midiParser.parseScoreData(
          bytes: piece.midiInput,
          fileName: '${piece.id}.mid',
        );

        _assertMidiParsedScore(
          score: parsed1.package.score,
          piece: piece,
          stage: 'MIDI (parse)',
        );

        final exportedMidi = midiExporter.exportToMidi(parsed1.package);
        _assertExportedMidiBinary(bytes: exportedMidi, piece: piece);

        final parsed2 = await midiParser.parseScoreData(
          bytes: exportedMidi,
          fileName: '${piece.id}_roundtrip.mid',
        );

        _assertMidiParsedScore(
          score: parsed2.package.score,
          piece: piece,
          stage: 'MIDI (roundtrip)',
        );
      }, skip: _midiKnownDefects[piece.id]);
    }
  });

  group('Corpus ABC -> Score -> ABC (30 piezas)', () {
    for (final piece in NotationCorpusCatalog.pieces) {
      test('${piece.id} ${piece.title}', () async {
        final inputBytes = Uint8List.fromList(utf8.encode(piece.abcInput));
        final parsed1 = await abcParser.parseScoreData(
          bytes: inputBytes,
          fileName: '${piece.id}.abc',
        );

        _assertAbcParsedScore(
          score: parsed1.package.score,
          piece: piece,
          stage: 'ABC (parse)',
        );

        final exportedAbc = abcExporter.exportToAbc(parsed1.package);
        final parsed2 = await abcParser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exportedAbc)),
          fileName: '${piece.id}_roundtrip.abc',
        );

        _assertAbcParsedScore(
          score: parsed2.package.score,
          piece: piece,
          stage: 'ABC (roundtrip)',
        );
      }, skip: _abcKnownDefects[piece.id]);
    }
  });
}

// ---------------------------------------------------------------------------
// Semantic Assertion Helpers
// ---------------------------------------------------------------------------

void _assertScoreMatchesExpectation({
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String format,
}) {
  final exp = piece.expected;
  expect(
    score.baseBpm,
    equals(exp.initialBpm),
    reason: '${piece.id} [$format] initial BPM mismatch',
  );
  expect(
    score.measures.length,
    equals(exp.measures.length),
    reason: '${piece.id} [$format] measure count mismatch',
  );
  expect(
    score.staffCount,
    equals(exp.staffCount),
    reason: '${piece.id} [$format] staffCount mismatch',
  );

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final expectedMeasure = exp.measures[mIdx];
    final actualMeasure = score.measures[mIdx];
    expect(
      actualMeasure.timeSignature.numerator,
      equals(expectedMeasure.beats),
      reason: '${piece.id} [$format] measure $mIdx beats mismatch',
    );
    expect(
      actualMeasure.timeSignature.denominator,
      equals(expectedMeasure.beatType),
      reason: '${piece.id} [$format] measure $mIdx beatType mismatch',
    );
    expect(
      actualMeasure.keySignatureFifths,
      equals(expectedMeasure.keyFifths),
      reason: '${piece.id} [$format] measure $mIdx keyFifths mismatch',
    );
  }

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final expectedNotes = exp.notes
        .where((n) => n.measureIndex == mIdx)
        .toList();
    final actualNotes = score.measures[mIdx].notes;

    expect(
      actualNotes.length,
      equals(expectedNotes.length),
      reason:
          '${piece.id} [$format] measure $mIdx note count mismatch: actual=${actualNotes.map((n) => "${n.noteName}@${n.startTick}+${n.durationTicks}").toList()}',
    );

    for (int i = 0; i < expectedNotes.length; i++) {
      final en = expectedNotes[i];
      final an = actualNotes[i];

      expect(
        an.isRest,
        equals(en.isRest),
        reason: '${piece.id} [$format] m$mIdx[$i] isRest mismatch',
      );
      expect(
        an.voice,
        equals(en.voice),
        reason: '${piece.id} [$format] m$mIdx[$i] voice mismatch',
      );
      expect(
        an.staff,
        equals(en.staff),
        reason: '${piece.id} [$format] m$mIdx[$i] staff mismatch',
      );

      final expectedStartTicks = (en.startQuarter * 4.0);
      final expectedDurTicks = (en.durationQuarters * 4.0);
      expect(
        an.startTick.toDouble(),
        closeTo(expectedStartTicks, 0.01),
        reason:
            '${piece.id} [$format] m$mIdx[$i] startTick=${an.startTick}, expected rational=$expectedStartTicks',
      );
      expect(
        an.durationTicks.toDouble(),
        closeTo(expectedDurTicks, 0.01),
        reason:
            '${piece.id} [$format] m$mIdx[$i] durationTicks=${an.durationTicks}, expected rational=$expectedDurTicks',
      );

      if (!en.isRest && !en.isPercussion) {
        expect(
          an.noteName,
          equals(en.spelledNoteName),
          reason: '${piece.id} [$format] m$mIdx[$i] spelled noteName mismatch',
        );
        if (en.midiPitch != null) {
          final parsedMidi = CanonicalPitchNotationCodec.noteNameToMidi(
            an.noteName,
          );
          expect(
            parsedMidi,
            equals(en.midiPitch),
            reason: '${piece.id} [$format] m$mIdx[$i] MIDI pitch mismatch',
          );
        }
      }
      if (en.isTiedStart) {
        expect(
          an.isTied,
          isTrue,
          reason: '${piece.id} [$format] m$mIdx[$i] expected isTied=true',
        );
      }
    }
  }
}

void _assertMusicXmlSpecificSemantics({
  required String xmlContent,
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String stage,
}) {
  final doc = XmlDocument.parse(xmlContent);
  final exp = piece.expected;

  if (exp.hasTies) {
    final tieTypes = doc
        .findAllElements('tie')
        .map((e) => e.getAttribute('type'))
        .toList();
    expect(
      tieTypes.where((t) => t == 'start').length,
      greaterThan(0),
      reason: '${piece.id} [MusicXML $stage] missing <tie type="start"/>',
    );
    expect(
      tieTypes.where((t) => t == 'stop').length,
      equals(tieTypes.where((t) => t == 'start').length),
      reason:
          '${piece.id} [MusicXML $stage] unbalanced tie start/stop in XML: $tieTypes',
    );
  }

  if (exp.tempoMap.length > 1) {
    final tempos = doc
        .findAllElements('sound')
        .map((s) => double.tryParse(s.getAttribute('tempo') ?? '')?.round())
        .whereType<int>()
        .toList();
    expect(
      tempos,
      equals(exp.tempoMap.map((t) => t.bpm).toList()),
      reason: '${piece.id} [MusicXML $stage] tempo map lost in XML: $tempos',
    );
  }

  if (exp.dynamics.isNotEmpty) {
    final dynTags = doc
        .findAllElements('dynamics')
        .expand((d) => d.childElements.map((c) => c.name.local))
        .toList();
    expect(
      dynTags,
      equals(exp.dynamics.map((d) => d.marking).toList()),
      reason:
          '${piece.id} [MusicXML $stage] dynamics markings lost in XML: $dynTags',
    );
  }

  if (exp.isPercussion) {
    final clefSigns = doc
        .findAllElements('sign')
        .map((e) => e.innerText.trim())
        .toList();
    expect(
      clefSigns,
      contains('percussion'),
      reason: '${piece.id} [MusicXML $stage] missing percussion clef',
    );
    final unpitched = doc.findAllElements('unpitched').toList();
    expect(
      unpitched.length,
      equals(exp.notes.length),
      reason:
          '${piece.id} [MusicXML $stage] expected ${exp.notes.length} <unpitched> notes, got ${unpitched.length}',
    );
  }

  if (exp.hasTuplets) {
    final timeMods = doc.findAllElements('time-modification').toList();
    expect(
      timeMods,
      isNotEmpty,
      reason: '${piece.id} [MusicXML $stage] missing <time-modification>',
    );
  }

  if (piece.id == 'P10' && stage == 'exported') {
    final accidentals = doc
        .findAllElements('accidental')
        .map((e) => e.innerText.trim())
        .toList();
    expect(
      accidentals,
      contains('natural'),
      reason:
          '${piece.id} [MusicXML exported] missing <accidental>natural</accidental>',
    );
  }
}

void _assertMidiParsedScore({
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String stage,
}) {
  final exp = piece.expected;

  expect(
    score.baseBpm,
    equals(exp.initialBpm),
    reason: '${piece.id} [$stage] initial BPM mismatch',
  );
  expect(
    score.measures.length,
    equals(exp.measures.length),
    reason: '${piece.id} [$stage] measure count mismatch',
  );
  expect(
    score.staffCount,
    equals(exp.staffCount),
    reason: '${piece.id} [$stage] staffCount mismatch',
  );

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final em = exp.measures[mIdx];
    final am = score.measures[mIdx];
    expect(
      am.timeSignature.numerator,
      equals(em.beats),
      reason: '${piece.id} [$stage] m$mIdx beats',
    );
    expect(
      am.timeSignature.denominator,
      equals(em.beatType),
      reason: '${piece.id} [$stage] m$mIdx beatType',
    );
    expect(
      am.keySignatureFifths,
      equals(em.keyFifths),
      reason: '${piece.id} [$stage] m$mIdx keyFifths',
    );
  }

  if (exp.isPercussion) {
    final pitchedNotes = score.measures
        .expand((m) => m.notes)
        .where((n) => !n.isRest)
        .toList();
    expect(
      pitchedNotes.any((n) => n.noteName == 'Do2'),
      isFalse,
      reason:
          '${piece.id} [$stage] Channel 10 percussion imported as melodic Do2/Re2/Fa#2 notes',
    );
    return;
  }

  final expectedMidiSounding = _expectedMidiSoundingEvents(exp);
  final actualPitched =
      <
        ({
          int measureIndex,
          double startQuarter,
          double durationQuarters,
          int? midiPitch,
          String noteName,
          int voice,
          int staff,
        })
      >[];

  for (int mIdx = 0; mIdx < score.measures.length; mIdx++) {
    for (final n in score.measures[mIdx].notes) {
      if (n.isRest) continue;
      actualPitched.add((
        measureIndex: mIdx,
        startQuarter: n.startTick / 4.0,
        durationQuarters: n.durationTicks / 4.0,
        midiPitch: CanonicalPitchNotationCodec.noteNameToMidi(n.noteName),
        noteName: n.noteName,
        voice: n.voice,
        staff: n.staff,
      ));
    }
  }

  expect(
    actualPitched.length,
    equals(expectedMidiSounding.length),
    reason:
        '${piece.id} [$stage] sounding note count mismatch: actual=${actualPitched.length}, expected=${expectedMidiSounding.length}',
  );

  for (int i = 0; i < expectedMidiSounding.length; i++) {
    final en = expectedMidiSounding[i];
    final an = actualPitched[i];
    expect(
      an.measureIndex,
      equals(en.measureIndex),
      reason: '${piece.id} [$stage] note[$i] measureIndex',
    );
    expect(
      an.startQuarter,
      closeTo(en.startQuarter, 0.01),
      reason: '${piece.id} [$stage] note[$i] startQuarter',
    );
    expect(
      an.durationQuarters,
      closeTo(en.durationQuarters, 0.01),
      reason: '${piece.id} [$stage] note[$i] durationQuarters',
    );
    expect(
      an.midiPitch,
      equals(en.midiPitch),
      reason: '${piece.id} [$stage] note[$i] midiPitch',
    );
    expect(
      an.voice,
      equals(en.voice),
      reason: '${piece.id} [$stage] note[$i] voice',
    );
    expect(
      an.staff,
      equals(en.staff),
      reason: '${piece.id} [$stage] note[$i] staff',
    );
    if (en.spelledNoteName != null &&
        en.spelledNoteName!.contains('b') &&
        !en.spelledNoteName!.contains('bb')) {
      expect(
        an.noteName,
        equals(en.spelledNoteName),
        reason: '${piece.id} [$stage] note[$i] flat spelling lost',
      );
    }
  }
}

void _assertExportedMidiBinary({
  required Uint8List bytes,
  required CorpusPiece piece,
}) {
  expect(String.fromCharCodes(bytes.sublist(0, 4)), equals('MThd'));
  final parsedSmf = _inspectSmf(bytes);
  final exp = piece.expected;

  for (int t = 0; t < parsedSmf.tracks.length; t++) {
    final tick0Events = parsedSmf.tracks[t].where((e) => e.tick == 0).toList();
    bool seenNoteOn = false;
    for (final ev in tick0Events) {
      if (ev.isNoteOn) {
        seenNoteOn = true;
      } else if (ev.isMeta || ev.isProgramChange) {
        expect(
          seenNoteOn,
          isFalse,
          reason:
              '${piece.id} [MIDI binary] Track $t has Meta/ProgramChange after NoteOn at tick 0',
        );
      }
    }
  }

  if (exp.hasTies) {
    final noteOnCount = parsedSmf.noteEvents.length;
    final expectedSoundingCount = _expectedMidiSoundingEvents(exp).length;
    expect(
      noteOnCount,
      equals(expectedSoundingCount),
      reason:
          '${piece.id} [MIDI binary] tied notes were re-articulated: NoteOn=$noteOnCount, expected=$expectedSoundingCount',
    );
  }

  if (exp.dynamics.isNotEmpty) {
    final velocities = parsedSmf.noteEvents.map((n) => n.velocity).toList();
    final expectedVelocities = exp.notes
        .where((n) => !n.isRest)
        .map((n) => n.velocity)
        .toList();
    expect(
      velocities,
      equals(expectedVelocities),
      reason:
          '${piece.id} [MIDI binary] dynamic velocities lost: $velocities vs $expectedVelocities',
    );
  }

  if (exp.isPercussion && exp.expectedMidiChannel != null) {
    final channels = parsedSmf.noteEvents.map((n) => n.channel).toSet();
    expect(
      channels,
      contains(exp.expectedMidiChannel),
      reason:
          '${piece.id} [MIDI binary] expected percussion channel ${exp.expectedMidiChannel}, got $channels',
    );
  }

  if (exp.tempoMap.length > 1) {
    expect(
      parsedSmf.tempos,
      equals(exp.tempoMap.map((t) => t.bpm).toList()),
      reason: '${piece.id} [MIDI binary] tempo map lost: ${parsedSmf.tempos}',
    );
  }
}

void _assertAbcParsedScore({
  required HierarchicalScore score,
  required CorpusPiece piece,
  required String stage,
}) {
  final exp = piece.expected;
  expect(
    score.baseBpm,
    equals(exp.initialBpm),
    reason: '${piece.id} [$stage] initial BPM mismatch',
  );
  expect(
    score.measures.length,
    equals(exp.measures.length),
    reason: '${piece.id} [$stage] measure count mismatch',
  );
  expect(
    score.staffCount,
    equals(exp.staffCount),
    reason: '${piece.id} [$stage] staffCount mismatch',
  );

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final em = exp.measures[mIdx];
    final am = score.measures[mIdx];
    expect(
      am.timeSignature.numerator,
      equals(em.beats),
      reason: '${piece.id} [$stage] m$mIdx beats',
    );
    expect(
      am.timeSignature.denominator,
      equals(em.beatType),
      reason: '${piece.id} [$stage] m$mIdx beatType',
    );
    expect(
      am.keySignatureFifths,
      equals(em.keyFifths),
      reason: '${piece.id} [$stage] m$mIdx keyFifths',
    );
  }

  if (exp.isPercussion) {
    fail(
      '${piece.id} [$stage] ABC parser does not distinguish clef=perc / %%MIDI channel 10',
    );
  }
  if (exp.isTransposing) {
    fail(
      '${piece.id} [$stage] ABC parser ignores transpose= parameter in K:/V:',
    );
  }
  if (exp.tempoMap.length > 1) {
    fail(
      '${piece.id} [$stage] ABC parser collapses inline [Q:1/4=...] tempo changes',
    );
  }
  if (exp.dynamics.isNotEmpty) {
    fail('${piece.id} [$stage] ABC parser strips !pp!/!mf!/!ff! dynamics');
  }

  for (int mIdx = 0; mIdx < exp.measures.length; mIdx++) {
    final expectedNotes = exp.notes
        .where((n) => n.measureIndex == mIdx)
        .toList();
    final actualNotes = score.measures[mIdx].notes;

    expect(
      actualNotes.length,
      equals(expectedNotes.length),
      reason:
          '${piece.id} [$stage] measure $mIdx note count mismatch: actual=${actualNotes.map((n) => "${n.noteName}@${n.startTick}+${n.durationTicks}").toList()}',
    );

    for (int i = 0; i < expectedNotes.length; i++) {
      final en = expectedNotes[i];
      final an = actualNotes[i];
      expect(
        an.isRest,
        equals(en.isRest),
        reason: '${piece.id} [$stage] m$mIdx[$i] isRest',
      );
      expect(
        an.voice,
        equals(en.voice),
        reason: '${piece.id} [$stage] m$mIdx[$i] voice',
      );
      expect(
        an.staff,
        equals(en.staff),
        reason: '${piece.id} [$stage] m$mIdx[$i] staff',
      );
      expect(
        an.startTick.toDouble(),
        closeTo(en.startQuarter * 4.0, 0.01),
        reason: '${piece.id} [$stage] m$mIdx[$i] startTick',
      );
      expect(
        an.durationTicks.toDouble(),
        closeTo(en.durationQuarters * 4.0, 0.01),
        reason: '${piece.id} [$stage] m$mIdx[$i] durationTicks',
      );
      if (!en.isRest) {
        expect(
          an.noteName,
          equals(en.spelledNoteName),
          reason: '${piece.id} [$stage] m$mIdx[$i] noteName',
        );
      }
      if (en.isTiedStart) {
        expect(
          an.isTied,
          isTrue,
          reason: '${piece.id} [$stage] m$mIdx[$i] expected isTied=true',
        );
      }
    }
  }
}

List<CorpusNoteSpec> _expectedMidiSoundingEvents(CorpusExpectation exp) {
  final result = <CorpusNoteSpec>[];
  final pitched = exp.notes.where((n) => !n.isRest).toList();
  for (int i = 0; i < pitched.length; i++) {
    final n = pitched[i];
    if (n.isTiedStop) {
      continue;
    }
    if (n.isTiedStart) {
      double totalQuarters = n.durationQuarters;
      for (int j = i + 1; j < pitched.length; j++) {
        final next = pitched[j];
        if (next.midiPitch == n.midiPitch && next.voice == n.voice) {
          totalQuarters += next.durationQuarters;
          if (!next.isTiedStart) break;
        }
      }
      result.add(
        CorpusNoteSpec(
          measureIndex: n.measureIndex,
          startQuarter: n.startQuarter,
          durationQuarters: totalQuarters,
          spelledNoteName: n.spelledNoteName,
          midiPitch: n.midiPitch,
          voice: n.voice,
          staff: n.staff,
          isTiedStart: true,
        ),
      );
      continue;
    }
    result.add(n);
  }
  return result;
}

// ---------------------------------------------------------------------------
// Minimal Binary MIDI Inspector
// ---------------------------------------------------------------------------

class _SmfEvent {
  final int tick;
  final bool isMeta;
  final bool isProgramChange;
  final bool isNoteOn;

  const _SmfEvent({
    required this.tick,
    this.isMeta = false,
    this.isProgramChange = false,
    this.isNoteOn = false,
  });
}

class _SmfNote {
  final int channel;
  final int pitch;
  final int velocity;
  final int startTick;
  final int durationTicks;

  const _SmfNote({
    required this.channel,
    required this.pitch,
    required this.velocity,
    required this.startTick,
    required this.durationTicks,
  });
}

class _SmfInspection {
  final List<List<_SmfEvent>> tracks;
  final List<_SmfNote> noteEvents;
  final List<int> tempos;

  const _SmfInspection({
    required this.tracks,
    required this.noteEvents,
    required this.tempos,
  });
}

_SmfInspection _inspectSmf(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  final headerLen = bd.getUint32(4);
  final numTracks = bd.getUint16(10);
  int offset = 8 + headerLen;

  final tracks = <List<_SmfEvent>>[];
  final notes = <_SmfNote>[];
  final tempos = <int>[];

  for (int t = 0; t < numTracks && offset + 8 <= bytes.length; t++) {
    final trackLen = bd.getUint32(offset + 4);
    offset += 8;
    final trackEnd = (offset + trackLen).clamp(0, bytes.length);
    int cursor = offset;
    int absTick = 0;
    int runningStatus = 0;
    final trackEvents = <_SmfEvent>[];
    final active = <(int ch, int pitch), (int tick, int vel)>{};

    while (cursor < trackEnd) {
      int delta = 0;
      for (int i = 0; i < 4 && cursor < trackEnd; i++) {
        final b = bytes[cursor++];
        delta = (delta << 7) | (b & 0x7F);
        if ((b & 0x80) == 0) break;
      }
      absTick += delta;
      if (cursor >= trackEnd) break;

      int status = bytes[cursor];
      if (status < 0x80) {
        if (runningStatus == 0) break;
        status = runningStatus;
      } else {
        cursor++;
        runningStatus = status >= 0xF0 ? 0 : status;
      }

      if (status == 0xFF) {
        if (cursor >= trackEnd) break;
        final metaType = bytes[cursor++];
        int len = 0;
        for (int i = 0; i < 4 && cursor < trackEnd; i++) {
          final b = bytes[cursor++];
          len = (len << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        final dataEnd = (cursor + len).clamp(0, trackEnd);
        if (metaType == 0x51 && dataEnd - cursor >= 3) {
          final us =
              (bytes[cursor] << 16) |
              (bytes[cursor + 1] << 8) |
              bytes[cursor + 2];
          if (us > 0) tempos.add((60000000 / us).round());
        }
        trackEvents.add(_SmfEvent(tick: absTick, isMeta: true));
        cursor = dataEnd;
      } else if (status == 0xF0 || status == 0xF7) {
        int len = 0;
        for (int i = 0; i < 4 && cursor < trackEnd; i++) {
          final b = bytes[cursor++];
          len = (len << 7) | (b & 0x7F);
          if ((b & 0x80) == 0) break;
        }
        cursor = (cursor + len).clamp(0, trackEnd);
      } else {
        final type = status & 0xF0;
        final ch = status & 0x0F;
        if (type == 0xC0 || type == 0xD0) {
          if (cursor < trackEnd) cursor++;
          if (type == 0xC0) {
            trackEvents.add(_SmfEvent(tick: absTick, isProgramChange: true));
          }
        } else if (type == 0x90 || type == 0x80) {
          if (cursor + 1 >= trackEnd) break;
          final pitch = bytes[cursor++];
          final vel = bytes[cursor++];
          if (type == 0x90 && vel > 0) {
            trackEvents.add(_SmfEvent(tick: absTick, isNoteOn: true));
            active[(ch, pitch)] = (absTick, vel);
          } else {
            final start = active.remove((ch, pitch));
            if (start != null) {
              notes.add(
                _SmfNote(
                  channel: ch,
                  pitch: pitch,
                  velocity: start.$2,
                  startTick: start.$1,
                  durationTicks: absTick - start.$1,
                ),
              );
            }
          }
        } else {
          if (cursor + 1 < trackEnd) cursor += 2;
        }
      }
    }

    tracks.add(trackEvents);
    offset = trackEnd;
  }

  return _SmfInspection(tracks: tracks, noteEvents: notes, tempos: tempos);
}
