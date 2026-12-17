import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/data/abc_score_parser.dart';
import 'package:tunner/features/universal_importer/data/midi_score_parser.dart';
import 'package:tunner/features/universal_importer/data/musicxml_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_abc_exporter.dart';
import 'package:tunner/features/universal_importer/domain/canonical_midi_exporter.dart';
import 'package:tunner/features/universal_importer/domain/canonical_musicxml_exporter.dart';

import 'musicxml_xsd_offline_validator.dart';
import 'notation_corpus_catalog.dart';
import 'notation_roundtrip_abc_helper.dart';
import 'notation_roundtrip_midi_helper.dart';
import 'notation_roundtrip_musicxml_helper.dart';

/// Verified known defects per corpus piece ID and roundtrip stage.
/// Every entry was verified by running the suite against the current parsers/exporters.
const Map<String, String> _musicXmlKnownDefects = {
  'P27':
      'Known defect TH-14 (A2-US-5.1): MusicXmlScoreParser solo conserva un BPM global y pierde cambios de tempo intra-partitura',
  'P28':
      'Known defect TH-09 (A2-US-5.1): MusicXmlScoreParser descarta <dynamics> expresivas',
  'P29':
      'Known defect TH-12 (A2-US-5.1): MusicXmlScoreParser ignora <unpitched> y clave de percusion',
};

const Map<String, String> _midiKnownDefects = {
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
  'P29':
      'Known defect TH-21 (A2-US-5.4): MidiScoreParser importa el canal 10 de percusion como notas melodicas afinadas',
};

const Map<String, String> _abcKnownDefects = {
  'P11':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser ignora ligaduras intra-compas "-" sin marcar isTied',
  'P12':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser ignora ligaduras inter-compas "-" sin marcar isTied',
  'P13':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser ignora cadenas de ligaduras "-" sin marcar isTied',
  'P21':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser concatena bloques [V:...] secuencialmente en lugar de separarlos en voces',
  'P23':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser concatena bloques [V:...] de Grand Staff en un solo pentagrama',
  'P24':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser ignora transpose= en cabecera K:/V:',
  'P25':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser ignora transpose= en cabecera K:/V:',
  'P26':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser ignora transpose= en cabecera K:/V:',
  'P27':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser descarta cambios de tempo inline [Q:1/4=...]',
  'P28':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser elimina decoraciones dinamicas !pp!/!mf!/!ff!',
  'P29':
      'Known defect TH-28 (A2-US-5.6): AbcScoreParser ignora clef=perc y %%MIDI channel 10',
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

        assertScoreMatchesExpectation(
          score: parsed1.package.score,
          piece: piece,
          format: 'MusicXML (parse)',
        );
        assertMusicXmlSpecificSemantics(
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

        assertScoreMatchesExpectation(
          score: parsed2.package.score,
          piece: piece,
          format: 'MusicXML (roundtrip)',
        );
        assertMusicXmlSpecificSemantics(
          xmlContent: exportedXml,
          score: parsed2.package.score,
          piece: piece,
          stage: 'exported',
        );

        if (piece.expected.isTransposing) {
          final pkg = parsed1.package;
          final loweredPackage = SongPackage(
            id: pkg.id,
            title: pkg.title,
            composer: pkg.composer,
            genre: pkg.genre,
            difficulty: pkg.difficulty,
            defaultBpm: pkg.defaultBpm,
            score: pkg.score,
            tracks: pkg.tracks,
            instrumentParts: pkg.instrumentParts,
          );
          final loweredXml = xmlExporter.exportToMusicXml(loweredPackage);
          final loweredXsd = xsdValidator.validateXml(loweredXml);
          expect(
            loweredXsd.isValid,
            isTrue,
            reason:
                '${piece.id} lowered MusicXML failed XSD:\n${loweredXsd.formatSummary()}',
          );
          final parsedLowered = await xmlParser.parseScoreData(
            bytes: Uint8List.fromList(utf8.encode(loweredXml)),
            fileName: '${piece.id}_lowered.musicxml',
          );
          assertScoreMatchesExpectation(
            score: parsedLowered.package.score,
            piece: piece,
            format: 'MusicXML (lowered roundtrip)',
          );
          assertMusicXmlSpecificSemantics(
            xmlContent: loweredXml,
            score: parsedLowered.package.score,
            piece: piece,
            stage: 'lowered exported',
          );
        }
      }, skip: _musicXmlKnownDefects[piece.id]);
    }
  });

  group('Corpus MusicXML Exportado vs XSD 4.0 Offline (30 piezas)', () {
    for (final piece in NotationCorpusCatalog.pieces) {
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
      });
    }
  });

  group('Corpus MIDI -> Score -> MIDI (30 piezas)', () {
    for (final piece in NotationCorpusCatalog.pieces) {
      test('${piece.id} ${piece.title}', () async {
        final parsed1 = await midiParser.parseScoreData(
          bytes: piece.midiInput,
          fileName: '${piece.id}.mid',
        );

        assertMidiParsedScore(
          score: parsed1.package.score,
          piece: piece,
          stage: 'MIDI (parse)',
        );

        final exportedMidi = midiExporter.exportToMidi(parsed1.package);
        assertExportedMidiBinary(bytes: exportedMidi, piece: piece);

        final parsed2 = await midiParser.parseScoreData(
          bytes: exportedMidi,
          fileName: '${piece.id}_roundtrip.mid',
        );

        assertMidiParsedScore(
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

        assertAbcParsedScore(
          score: parsed1.package.score,
          piece: piece,
          stage: 'ABC (parse)',
        );

        final exportedAbc = abcExporter.exportToAbc(parsed1.package);
        final parsed2 = await abcParser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exportedAbc)),
          fileName: '${piece.id}_roundtrip.abc',
        );

        assertAbcParsedScore(
          score: parsed2.package.score,
          piece: piece,
          stage: 'ABC (roundtrip)',
        );
      }, skip: _abcKnownDefects[piece.id]);
    }
  });
}
