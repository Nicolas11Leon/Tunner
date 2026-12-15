import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/domain/compressed_musicxml_exporter.dart';
import 'package:tunner/features/universal_importer/data/compressed_musicxml_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_musicxml_exporter.dart';

const scoreXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work><work-title>Ensemble</work-title></work>
  <part-list>
    <score-part id="P1"><part-name>Flute</part-name>
      <score-instrument id="I1"><instrument-name>Flute</instrument-name></score-instrument>
      <midi-instrument id="I1"><midi-channel>1</midi-channel><midi-program>74</midi-program></midi-instrument>
    </score-part>
    <score-part id="P2"><part-name>Clarinet</part-name>
      <score-instrument id="I2"><instrument-name>Clarinet</instrument-name></score-instrument>
      <midi-instrument id="I2"><midi-channel>2</midi-channel><midi-program>72</midi-program></midi-instrument>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1"><attributes><divisions>4</divisions>
      <time><beats>3+2+2</beats><beat-type>8</beat-type></time>
      <clef><sign>G</sign><line>2</line></clef></attributes>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>2</duration>
        <notations><articulations><staccato/></articulations></notations></note>
    </measure>
    <measure number="2"><attributes><clef><sign>F</sign><line>4</line></clef></attributes>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>2</duration></note>
    </measure>
  </part>
  <part id="P2">
    <measure number="1"><attributes><divisions>4</divisions>
      <time><beats>3+2+2</beats><beat-type>8</beat-type></time>
      <clef><sign>F</sign><line>4</line></clef>
      <transpose><diatonic>-1</diatonic><chromatic>-2</chromatic></transpose></attributes>
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>2</duration></note>
    </measure>
    <measure number="2"><note><pitch><step>D</step><octave>4</octave></pitch><duration>2</duration></note></measure>
  </part>
</score-partwise>''';

void main() {
  const encoder = CompressedMusicXmlExporter();
  const parser = CompressedMusicXmlParser();
  const exporter = CanonicalMusicXmlExporter();

  test(
    'MXL preserves the score and part metadata through persistence',
    () async {
      final bytes = encoder.encode(scoreXml);
      final archive = ZipDecoder().decodeBytes(bytes);
      expect(archive.files.first.name, 'mimetype');
      expect(archive.files.first.compression, CompressionType.none);
      expect(
        utf8.decode(archive.files.first.content as List<int>),
        'application/vnd.recordare.musicxml',
      );
      expect(archive.findFile('META-INF/container.xml'), isNotNull);
      final result = await parser.parseScoreData(
        bytes: bytes,
        fileName: 'ensemble.mxl',
      );
      final package = SongPackage.fromMap(result.package.toMap());
      expect(package.instrumentParts, hasLength(2));
      expect(package.instrumentParts.last.instrumentName, 'Clarinet');
      expect(package.instrumentParts.last.midiProgram, 72);
      expect(package.instrumentParts.last.transpositionSemitones, -2);
      expect(
        package
            .instrumentParts
            .first
            .score
            .measures
            .first
            .timeSignature
            .additiveGroups,
        [3, 2, 2],
      );
      expect(
        package
            .instrumentParts
            .first
            .score
            .measures
            .first
            .notes
            .first
            .articulation,
        'staccato',
      );
      expect(exporter.exportToMusicXml(package), scoreXml);
    },
  );

  test('edited aggregate exports all parts, clefs and articulations', () async {
    final result = await parser.parseScoreData(
      bytes: encoder.encode(scoreXml),
      fileName: 'ensemble.mxl',
    );
    final package = result.package;
    final changed = package.copyWith(
      title: 'Edited',
      score: package.score.copyWith(
        measures: package.score.measures
            .map(
              (m) => m.copyWith(
                notes: m.notes
                    .map((n) => n.isRest ? n : n.copyWith(noteName: 'Re4'))
                    .toList(),
              ),
            )
            .toList(),
      ),
    );
    final xml = exporter.exportToMusicXml(changed);
    final doc = XmlDocument.parse(xml);
    expect(doc.findAllElements('score-part'), hasLength(2));
    expect(doc.findAllElements('part'), hasLength(2));
    expect(
      doc.findAllElements('midi-program').map((e) => e.innerText),
      contains('72'),
    );
    expect(doc.findAllElements('staccato'), isNotEmpty);
    expect(
      doc.findAllElements('beats').map((e) => e.innerText),
      contains('3+2+2'),
    );
    final roundTrip = await parser.parseScoreData(
      bytes: encoder.encode(xml),
      fileName: 'edited.mxl',
    );
    expect(roundTrip.package.instrumentParts, hasLength(2));
    expect(roundTrip.package.instrumentParts.last.transpositionSemitones, -2);
  });

  test('unsafe archive paths are rejected', () async {
    final archive = Archive()..addFile(ArchiveFile('../score.xml', 1, [0]));
    await expectLater(
      parser.parseScoreData(
        bytes: Uint8List.fromList(ZipEncoder().encode(archive)),
        fileName: 'bad.mxl',
      ),
      throwsFormatException,
    );
  });
}
