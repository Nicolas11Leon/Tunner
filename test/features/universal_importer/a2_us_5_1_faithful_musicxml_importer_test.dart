import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/data/musicxml_score_parser.dart';
import 'package:tunner/features/universal_importer/data/compressed_musicxml_parser.dart';
import 'package:archive/archive.dart';

void main() {
  group('A2-US-5.1 Faithful MusicXML Importer Tests', () {
    const parser = MusicXmlScoreParser();
    const compressedParser = CompressedMusicXmlParser();

    test(
      '1. Direct SpelledPitch spelling without MIDI loss (Bb4 vs A#4, Cb4 vs B3)',
      () async {
        const xmlString = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <time><beats>4</beats><beat-type>4</beat-type></time>
      </attributes>
      <!-- Bb4: step B, alter -1, octave 4 -->
      <note>
        <pitch><step>B</step><alter>-1</alter><octave>4</octave></pitch>
        <duration>4</duration>
      </note>
      <!-- A#4: step A, alter 1, octave 4 -->
      <note>
        <pitch><step>A</step><alter>1</alter><octave>4</octave></pitch>
        <duration>4</duration>
      </note>
      <!-- Cb4: step C, alter -1, octave 4 -->
      <note>
        <pitch><step>C</step><alter>-1</alter><octave>4</octave></pitch>
        <duration>4</duration>
      </note>
    </measure>
  </part>
</score-partwise>''';

        final bytes = Uint8List.fromList(utf8.encode(xmlString));
        final result = await parser.parseScoreData(
          bytes: bytes,
          fileName: 'spelling.xml',
        );
        final measure = result.package.score.measures.first;

        expect(measure.notes[0].noteName, equals('Sib4'));
        expect(measure.notes[1].noteName, equals('La#4'));
        expect(measure.notes[2].noteName, equals('Dob4'));
      },
    );

    test('2. Transpose element conversion to concert pitch', () async {
      const xmlString = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <part id="P1">
    <attributes>
      <transpose>
        <diatonic>-1</diatonic>
        <chromatic>-2</chromatic>
        <octave-change>0</octave-change>
      </transpose>
    </attributes>
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <time><beats>4</beats><beat-type>4</beat-type></time>
      </attributes>
      <!-- Written C5 (Clarinet in Bb transposition: sounds Bb4 / Sib4) -->
      <note>
        <pitch><step>C</step><octave>5</octave></pitch>
        <duration>4</duration>
      </note>
    </measure>
  </part>
</score-partwise>''';

      final bytes = Uint8List.fromList(utf8.encode(xmlString));
      final result = await parser.parseScoreData(
        bytes: bytes,
        fileName: 'transpose.xml',
      );
      final measure = result.package.score.measures.first;

      expect(measure.notes[0].noteName, equals('Sib4'));
    });

    test(
      '3. Time-modification tuplets over PPQ=960 and fine time signatures like 3/32',
      () async {
        const xmlString = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>960</divisions>
        <time><beats>3</beats><beat-type>32</beat-type></time>
      </attributes>
      <!-- Triplet: 3 notes in time of 2 (actual-notes 3, normal-notes 2) -->
      <note>
        <pitch><step>C</step><octave>4</octave></pitch>
        <duration>320</duration>
        <time-modification>
          <actual-notes>3</actual-notes>
          <normal-notes>2</normal-notes>
        </time-modification>
      </note>
      <note>
        <pitch><step>D</step><octave>4</octave></pitch>
        <duration>320</duration>
        <time-modification>
          <actual-notes>3</actual-notes>
          <normal-notes>2</normal-notes>
        </time-modification>
      </note>
      <note>
        <pitch><step>E</step><octave>4</octave></pitch>
        <duration>320</duration>
        <time-modification>
          <actual-notes>3</actual-notes>
          <normal-notes>2</normal-notes>
        </time-modification>
      </note>
    </measure>
  </part>
</score-partwise>''';

        final bytes = Uint8List.fromList(utf8.encode(xmlString));
        final result = await parser.parseScoreData(
          bytes: bytes,
          fileName: 'tuplets_332.xml',
        );
        final measure = result.package.score.measures.first;

        expect(measure.timeSignature.numerator, equals(3));
        expect(measure.timeSignature.denominator, equals(32));
        expect(measure.notes.length, equals(3));
        expect(measure.notes[0].durationTicks, equals(320));
        expect(measure.notes[1].durationTicks, equals(320));
        expect(measure.notes[2].durationTicks, equals(320));
      },
    );

    test(
      '4. TempoMap with sound tempo and key mode, plus compressed .mxl support',
      () async {
        const xmlString = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Compressed Suite</work-title></work>
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <key><fifths>-2</fifths><mode>minor</mode></key>
        <time><beats>3</beats><beat-type>4</beat-type></time>
      </attributes>
      <sound tempo="132"/>
      <note>
        <pitch><step>C</step><octave>4</octave></pitch>
        <duration>4</duration>
      </note>
    </measure>
  </part>
</score-partwise>''';

        // Crear archivo .mxl comprimido en memoria
        final archive = Archive();
        final containerBytes = utf8.encode(
          '''<?xml version="1.0"?>
<container><rootfiles><rootfile full-path="score.musicxml"/></rootfiles></container>''',
        );
        archive.addFile(
          ArchiveFile(
            'META-INF/container.xml',
            containerBytes.length,
            containerBytes,
          ),
        );
        final scoreBytes = utf8.encode(xmlString);
        archive.addFile(
          ArchiveFile('score.musicxml', scoreBytes.length, scoreBytes),
        );
        final mxlBytes = Uint8List.fromList(ZipEncoder().encode(archive));

        final result = await compressedParser.parseScoreData(
          bytes: mxlBytes,
          fileName: 'suite.mxl',
        );

        expect(result.format, equals('MusicXML'));
        expect(result.package.title, equals('Compressed Suite'));
        expect(result.package.defaultBpm, equals(132));
        expect(result.totalMeasures, equals(1));
        expect(
          result.package.score.measures.first.timeSignature,
          equals(TimeSignature.waltzTime34),
        );
      },
    );
  });
}
