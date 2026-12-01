import 'package:flutter_test/flutter_test.dart';
import 'musicxml_xsd_offline_validator.dart';
import 'notation_corpus_catalog.dart';

void main() {
  late MusicXmlXsdOfflineValidator validator;

  setUpAll(() {
    validator = MusicXmlXsdOfflineValidator.fromFile();
  });

  group('MusicXmlXsdOfflineValidator unit tests', () {
    test('accepts minimal valid MusicXML 4.0 score-partwise document', () {
      const xml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1">
      <part-name>Piano</part-name>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <key>
          <fifths>0</fifths>
        </key>
        <time>
          <beats>4</beats>
          <beat-type>4</beat-type>
        </time>
        <clef>
          <sign>G</sign>
          <line>2</line>
        </clef>
      </attributes>
      <direction placement="above">
        <direction-type>
          <metronome>
            <beat-unit>quarter</beat-unit>
            <per-minute>120</per-minute>
          </metronome>
        </direction-type>
        <sound tempo="120"/>
      </direction>
      <note>
        <pitch>
          <step>C</step>
          <alter>1</alter>
          <octave>4</octave>
        </pitch>
        <duration>6</duration>
        <tie type="start"/>
        <voice>1</voice>
        <type>quarter</type>
        <dot/>
        <accidental>sharp</accidental>
        <time-modification>
          <actual-notes>3</actual-notes>
          <normal-notes>2</normal-notes>
        </time-modification>
        <stem>up</stem>
        <notehead>normal</notehead>
        <staff>1</staff>
        <beam number="1">begin</beam>
        <notations>
          <tied type="start"/>
        </notations>
        <lyric number="1">
          <syllabic>single</syllabic>
          <text>Do</text>
        </lyric>
      </note>
    </measure>
  </part>
</score-partwise>''';

      final result = validator.validateXml(xml);
      expect(result.isValid, isTrue, reason: result.formatSummary());
    });

    test(
      'rejects <note> with <accidental> before <duration> (canonical XSD order)',
      () {
        const invalidOrderXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1">
      <part-name>Test</part-name>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <note>
        <pitch>
          <step>F</step>
          <alter>1</alter>
          <octave>4</octave>
        </pitch>
        <accidental>sharp</accidental>
        <duration>4</duration>
        <voice>1</voice>
        <type>quarter</type>
      </note>
    </measure>
  </part>
</score-partwise>''';

        final result = validator.validateXml(invalidOrderXml);
        expect(result.isValid, isFalse);
        expect(
          result.errors.any((e) => e.message.contains('<accidental>')),
          isTrue,
        );
      },
    );

    test('rejects <note> with <staff> before <type>', () {
      const invalidOrderXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1">
      <part-name>Test</part-name>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <note>
        <pitch>
          <step>C</step>
          <octave>4</octave>
        </pitch>
        <duration>4</duration>
        <staff>1</staff>
        <type>quarter</type>
      </note>
    </measure>
  </part>
</score-partwise>''';

      final result = validator.validateXml(invalidOrderXml);
      expect(result.isValid, isFalse);
      expect(result.errors.isNotEmpty, isTrue);
    });

    test('rejects <direction> missing required <direction-type>', () {
      const invalidDirectionXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1">
      <part-name>Test</part-name>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <direction placement="above">
        <sound tempo="120"/>
      </direction>
      <note>
        <rest/>
        <duration>4</duration>
      </note>
    </measure>
  </part>
</score-partwise>''';

      final result = validator.validateXml(invalidDirectionXml);
      expect(result.isValid, isFalse);
      expect(
        result.errors.any((e) => e.message.contains('direction-type')),
        isTrue,
      );
    });

    test('rejects missing required attributes and dangling IDREF', () {
      const missingAttrsXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1">
      <part-name>Test</part-name>
    </score-part>
  </part-list>
  <part id="P99">
    <measure>
      <note>
        <rest/>
        <duration>4</duration>
        <tie/>
      </note>
    </measure>
  </part>
</score-partwise>''';

      final result = validator.validateXml(missingAttrsXml);
      expect(result.isValid, isFalse);
      expect(
        result.errors.any(
          (e) => e.message.contains('Missing required attribute "number"'),
        ),
        isTrue,
      );
      expect(
        result.errors.any(
          (e) => e.message.contains('Missing required attribute "type"'),
        ),
        isTrue,
      );
      expect(
        result.errors.any((e) => e.message.contains('IDREF "P99"')),
        isTrue,
      );
    });

    test('rejects invalid simpleType values and malformed XML', () {
      const badPitchXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1">
      <part-name>Test</part-name>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <note>
        <pitch>
          <step>H</step>
          <octave>12</octave>
        </pitch>
        <duration>4</duration>
        <type>invalid_type</type>
      </note>
    </measure>
  </part>
</score-partwise>''';

      final badPitchResult = validator.validateXml(badPitchXml);
      expect(badPitchResult.isValid, isFalse);
      expect(badPitchResult.errors.length, greaterThanOrEqualTo(3));

      final malformedResult = validator.validateXml('<score-partwise>');
      expect(malformedResult.isValid, isFalse);
      expect(malformedResult.errors.first.message, contains('Malformed XML'));
    });

    test(
      'accepts grace note, chord, unpitched percussion, and all 30 corpus MusicXML fixtures',
      () {
        const graceAndChordXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list>
    <score-part id="P1">
      <part-name>Solo</part-name>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <note>
        <grace slash="yes"/>
        <pitch>
          <step>D</step>
          <octave>4</octave>
        </pitch>
        <type>eighth</type>
      </note>
      <note>
        <pitch>
          <step>C</step>
          <octave>4</octave>
        </pitch>
        <duration>4</duration>
        <type>quarter</type>
      </note>
      <note>
        <chord/>
        <pitch>
          <step>E</step>
          <octave>4</octave>
        </pitch>
        <duration>4</duration>
        <type>quarter</type>
      </note>
    </measure>
  </part>
</score-partwise>''';

        final graceResult = validator.validateXml(graceAndChordXml);
        expect(
          graceResult.isValid,
          isTrue,
          reason: graceResult.formatSummary(),
        );

        expect(NotationCorpusCatalog.pieces.length, equals(30));
        for (final piece in NotationCorpusCatalog.pieces) {
          final res = validator.validateXml(piece.musicXmlInput);
          expect(
            res.isValid,
            isTrue,
            reason:
                '${piece.id} (${piece.title}) failed XSD:\n${res.formatSummary()}',
          );
        }
      },
    );
  });
}
