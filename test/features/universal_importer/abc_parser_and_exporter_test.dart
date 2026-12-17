import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/instrument_clef.dart';
import 'package:tunner/features/universal_importer/data/abc_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_abc_exporter.dart';

void main() {
  group('ABC Notation Parser & Exporter Tests', () {
    const parser = AbcScoreParser();
    const exporter = CanonicalAbcExporter();

    const sampleAbc = '''X: 1
T: Himno a la Alegria
C: Ludwig van Beethoven
M: 4/4
L: 1/4
Q: 1/4=120
K: C
E E F G | G F E D | C C D E | E3/2 D/2 D2 |]''';

    test('canParse identifies .abc extension and ABC header lines', () {
      expect(parser.canParse('song.abc', Uint8List(0)), isTrue);
      expect(parser.canParse('song.ABC', Uint8List(0)), isTrue);
      expect(
        parser.canParse(
          'text.txt',
          Uint8List.fromList(utf8.encode('X: 1\nT: Test\nK: C')),
        ),
        isTrue,
      );
      expect(
        parser.canParse('other.bin', Uint8List.fromList([1, 2, 3])),
        isFalse,
      );
    });

    test(
      'parseScoreData decodes headers, measures, notes and durations',
      () async {
        final bytes = Uint8List.fromList(utf8.encode(sampleAbc));
        final result = await parser.parseScoreData(
          bytes: bytes,
          fileName: 'joy.abc',
        );

        expect(result.package.title, equals('Himno a la Alegria'));
        expect(result.package.composer, equals('Ludwig van Beethoven'));
        expect(result.package.defaultBpm, equals(120));
        expect(result.totalMeasures, equals(4));

        // First measure: E E F G (4 quarter notes = 4 ticks each)
        final m1 = result.package.score.measures[0];
        expect(m1.notes.length, equals(4));
        expect(m1.notes[0].noteName, equals('Mi4'));
        expect(m1.notes[0].durationTicks, equals(4));
        expect(m1.notes[3].noteName, equals('Sol4'));

        // Measure 4 has duration fractions: E3/2 D/2 D2
        final m4 = result.package.score.measures[3];
        expect(m4.notes.length, equals(3));
        expect(m4.notes[0].noteName, equals('Mi4'));
        expect(m4.notes[0].durationTicks, equals(6));
        expect(m4.notes[1].noteName, equals('Re4'));
        expect(m4.notes[1].durationTicks, equals(2));
        expect(m4.notes[2].noteName, equals('Re4'));
        expect(m4.notes[2].durationTicks, equals(8));
      },
    );

    test(
      'CanonicalAbcExporter exports HierarchicalScore to formatted ABC text',
      () async {
        final bytes = Uint8List.fromList(utf8.encode(sampleAbc));
        final result = await parser.parseScoreData(
          bytes: bytes,
          fileName: 'joy.abc',
        );

        final exportedAbc = exporter.exportScore(
          score: result.package.score,
          title: result.package.title,
          composer: result.package.composer,
        );

        expect(exportedAbc, contains('X: 1'));
        expect(exportedAbc, contains('T: Himno a la Alegria'));
        expect(exportedAbc, contains('C: Ludwig van Beethoven'));
        expect(exportedAbc, contains('M: 4/4'));
        expect(exportedAbc, contains('Q: 1/4=120'));
        expect(exportedAbc, contains('E'));
        expect(exportedAbc, contains('|]'));
      },
    );

    test('Parser handles rests and accidentals correctly', () async {
      const abcWithRests = '''X: 2
T: Prueba Silencios
M: 4/4
L: 1/4
K: C
^C _B =F z2 |]''';

      final bytes = Uint8List.fromList(utf8.encode(abcWithRests));
      final result = await parser.parseScoreData(
        bytes: bytes,
        fileName: 'rests.abc',
      );

      final notes = result.package.score.measures[0].notes;
      expect(notes.length, equals(4));
      // ^C (C#4)
      expect(notes[0].noteName, equals('Do#4'));
      // _B (Bb4)
      expect(notes[1].noteName, equals('Sib4'));
      // =F (F4)
      expect(notes[2].noteName, equals('Fa4'));
      // z2 (half rest = 8 ticks)
      expect(notes[3].isRest, isTrue);
      expect(notes[3].durationTicks, equals(8));
    });

    test(
      'preserves bar-start and mid-bar [Q:...] tempo changes on parse and roundtrip',
      () async {
        const abcWithTempos = '''X: 3
T: Tempo Local
M: 4/4
L: 1/4
Q: 1/4=120
K: C
C D [Q:1/4=72] E F | [Q:1/4=96] G A B c |
Q: 1/4=140
c B A G |]''';

        final parsed1 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(abcWithTempos)),
          fileName: 'local_tempo.abc',
        );
        final score1 = parsed1.package.score;
        expect(score1.baseBpm, equals(120));
        expect(score1.tempoMap, isNotNull);
        expect(
          score1.tempoMap!.events.map((e) => (e.tick, e.quarterBpm.round())),
          equals([(0, 120), (1920, 72), (3840, 96), (7680, 140)]),
        );

        final exportedAbc = exporter.exportToAbc(parsed1.package);
        expect(exportedAbc, contains('Q: 1/4=120'));
        expect(exportedAbc, contains('[Q:1/4=72]'));
        expect(exportedAbc, contains('[Q:1/4=96]'));
        expect(exportedAbc, contains('[Q:1/4=140]'));

        final parsed2 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exportedAbc)),
          fileName: 'local_tempo_roundtrip.abc',
        );
        final score2 = parsed2.package.score;
        expect(
          score2.tempoMap!.events.map((e) => (e.tick, e.quarterBpm.round())),
          equals([(0, 120), (1920, 72), (3840, 96), (7680, 140)]),
        );
      },
    );

    test(
      'Parser and exporter preserve intra-bar, cross-bar, chained, and chord ties',
      () async {
        const abcWithTies = '''X: 3
T: Prueba Ligaduras
M: 4/4
L: 1/4
K: C
C- C E2 | G2 A- A- | A B [C-EG] [CEG]- | [CEG] z3 |]''';

        final bytes = Uint8List.fromList(utf8.encode(abcWithTies));
        final parsed1 = await parser.parseScoreData(
          bytes: bytes,
          fileName: 'ties.abc',
        );

        final m0 = parsed1.package.score.measures[0].notes;
        expect(m0[0].isTied, isTrue);
        expect(m0[0].tieStop, isFalse);
        expect(m0[1].isTied, isFalse);
        expect(m0[1].tieStop, isTrue);
        expect(m0[2].isTied, isFalse);
        expect(m0[2].tieStop, isFalse);

        final m1 = parsed1.package.score.measures[1].notes;
        expect(m1[0].isTied, isFalse);
        expect(m1[1].isTied, isTrue);
        expect(m1[1].tieStop, isFalse);
        expect(m1[2].isTied, isTrue);
        expect(m1[2].tieStop, isTrue);

        final m2 = parsed1.package.score.measures[2].notes;
        expect(m2[0].isTied, isFalse);
        expect(m2[0].tieStop, isTrue);
        // [C-EG] -> only Do4 is tied
        expect(m2[2].noteName, equals('Do4'));
        expect(m2[2].isTied, isTrue);
        expect(m2[3].noteName, equals('Mi4'));
        expect(m2[3].isTied, isFalse);
        expect(m2[4].noteName, equals('Sol4'));
        expect(m2[4].isTied, isFalse);
        // [CEG]- -> all notes tied, Do4 also closes previous tie
        expect(m2[5].noteName, equals('Do4'));
        expect(m2[5].isTied, isTrue);
        expect(m2[5].tieStop, isTrue);
        expect(m2[6].isTied, isTrue);
        expect(m2[7].isTied, isTrue);

        final m3 = parsed1.package.score.measures[3].notes;
        expect(m3[0].tieStop, isTrue);
        expect(m3[1].tieStop, isTrue);
        expect(m3[2].tieStop, isTrue);

        final exported = exporter.exportToAbc(parsed1.package);
        final parsed2 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exported)),
          fileName: 'ties_roundtrip.abc',
        );

        expect(parsed2.package.score.measures[0].notes[0].isTied, isTrue);
        expect(parsed2.package.score.measures[1].notes[1].isTied, isTrue);
        expect(parsed2.package.score.measures[1].notes[2].isTied, isTrue);
        expect(parsed2.package.score.measures[2].notes[0].tieStop, isTrue);
        expect(parsed2.package.score.measures[2].notes[2].isTied, isTrue);
        expect(parsed2.package.score.measures[2].notes[3].isTied, isFalse);
      },
    );

    test(
      'Parser aligns simultaneous V: voices on single staff and grand staff',
      () async {
        const singleStaffPoly = '''X: 3
T: Two Voices Single Staff
M: 4/4
L: 1/4
K: C
V:1 clef=treble
V:2 clef=treble
[V:1]
e2 g2 |]
[V:2]
C D E F |]''';

        final polyResult = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(singleStaffPoly)),
          fileName: 'poly.abc',
        );
        expect(polyResult.package.score.measures.length, equals(1));
        expect(polyResult.package.score.staffCount, equals(1));
        final polyNotes = polyResult.package.score.measures.first.notes;
        expect(polyNotes.length, equals(6));
        expect(
          polyNotes.where((n) => n.voice == 1 && n.staff == 1).length,
          equals(2),
        );
        expect(
          polyNotes.where((n) => n.voice == 2 && n.staff == 1).length,
          equals(4),
        );

        const grandStaff = '''X: 4
T: Grand Staff
M: 4/4
L: 1/4
K: C
V:S1V1 clef=treble
V:S2V2 clef=bass
[V:S1V1]
c d e g |]
[V:S2V2]
[C,G,]2 [G,,D,]2 |]''';

        final gsResult = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(grandStaff)),
          fileName: 'grand.abc',
        );
        expect(gsResult.package.score.measures.length, equals(1));
        expect(gsResult.package.score.staffCount, equals(2));
        final gsNotes = gsResult.package.score.measures.first.notes;
        expect(gsNotes.length, equals(8));
        expect(
          gsNotes.where((n) => n.staff == 1 && n.voice == 1).length,
          equals(4),
        );
        expect(
          gsNotes.where((n) => n.staff == 2 && n.voice == 2).length,
          equals(4),
        );
      },
    );

    test(
      'parses Q: beat units like 3/8=80 into equivalent quarterBpm',
      () async {
        const abcCompoundTempo = '''X: 4
T: Compound Tempo
M: 6/8
L: 1/8
Q: 3/8=80
K: C
C D E F G A | [Q:1/8=180] G F E D C2 |]''';

        final parsed = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(abcCompoundTempo)),
          fileName: 'compound_tempo.abc',
        );
        final score = parsed.package.score;
        expect(score.baseBpm, equals(120));
        expect(
          score.tempoMap!.events.map((e) => (e.tick, e.quarterBpm.round())),
          equals([(0, 120), (2880, 90)]),
        );
      },
    );

    test(
      'Parser merges interleaved [V:...] blocks and mixed tuplet voices',
      () async {
        const interleavedAbc = '''X: 5
T: Interleaved Voices
M: 4/4
L: 1/4
K: C
V:1 clef=treble
V:2 clef=bass
[V:1] (3c/2d/2e/2 f g a |
[V:2] C,2 G,,2 |
[V:1] b c' d' e' |
[V:2] C,4 |''';

        final result = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(interleavedAbc)),
          fileName: 'interleaved.abc',
        );
        final score = result.package.score;
        expect(score.measures.length, equals(2));
        expect(score.staffCount, equals(2));
        expect(score.ticksPerQuarter, equals(960));
        expect(
          score.measures[0].notes.where((n) => n.staff == 1).length,
          equals(6),
        );
        expect(
          score.measures[0].notes.where((n) => n.staff == 2).length,
          equals(2),
        );
        expect(
          score.measures[1].notes.where((n) => n.staff == 1).length,
          equals(4),
        );
        expect(
          score.measures[1].notes.where((n) => n.staff == 2).length,
          equals(1),
        );
      },
    );

    test(
      'preserves clef=perc and %%MIDI channel 10 on parse and roundtrip',
      () async {
        const percAbc = '''X: 6
T: Drum Groove
M: 4/4
L: 1/4
Q: 1/4=110
K: C clef=perc
%%MIDI channel 10
F c F ^g |]''';

        final parsed1 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(percAbc)),
          fileName: 'drum.abc',
        );
        final pkg1 = parsed1.package;
        expect(pkg1.tracks.single.isPercussion, isTrue);
        expect(pkg1.tracks.single.midiChannel, equals(10));
        expect(pkg1.instrumentParts.single.clef, InstrumentClef.percussion);
        expect(pkg1.instrumentParts.single.midiChannel, equals(10));

        final notes1 = pkg1.score.measures.single.notes;
        expect(notes1.length, equals(4));
        expect(notes1.every((n) => n.isPercussion), isTrue);
        expect(notes1.map((n) => n.midiPitch), equals([36, 38, 36, 42]));

        final exported = exporter.exportToAbc(pkg1);
        expect(exported, contains('clef=perc'));
        expect(exported, contains('%%MIDI channel 10'));

        final parsed2 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exported)),
          fileName: 'drum_roundtrip.abc',
        );
        final notes2 = parsed2.package.score.measures.single.notes;
        expect(notes2.length, equals(4));
        expect(notes2.every((n) => n.isPercussion), isTrue);
        expect(notes2.map((n) => n.midiPitch), equals([36, 38, 36, 42]));
      },
    );

    test(
      'preserves multi-voice percussion V: clef=perc alongside melodic voice',
      () async {
        const multiAbc = '''X: 7
T: Melody and Drums
M: 4/4
L: 1/4
K: C
V:1 clef=treble
V:2 clef=perc
[V:1] C D E F |]
[V:2]
%%MIDI channel 10
F c F ^g |]''';

        final parsed1 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(multiAbc)),
          fileName: 'multi_perc.abc',
        );
        final pkg1 = parsed1.package;
        expect(pkg1.score.staffCount, equals(2));
        expect(pkg1.tracks.length, equals(2));
        expect(pkg1.tracks[0].isPercussion, isFalse);
        expect(pkg1.tracks[1].isPercussion, isTrue);
        expect(pkg1.tracks[1].midiChannel, equals(10));
        expect(pkg1.instrumentParts[0].clef, InstrumentClef.treble);
        expect(pkg1.instrumentParts[1].clef, InstrumentClef.percussion);

        final m0 = pkg1.score.measures.single.notes;
        final staff1 = m0.where((n) => n.staff == 1).toList();
        final staff2 = m0.where((n) => n.staff == 2).toList();
        expect(staff1.every((n) => !n.isPercussion), isTrue);
        expect(staff2.every((n) => n.isPercussion), isTrue);
        expect(staff2.map((n) => n.midiPitch), equals([36, 38, 36, 42]));

        final exported = exporter.exportToAbc(pkg1);
        expect(exported, contains('clef=perc'));
        expect(exported, contains('%%MIDI channel 10'));

        final parsed2 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exported)),
          fileName: 'multi_perc_roundtrip.abc',
        );
        final staff2Rt = parsed2.package.score.measures.single.notes
            .where((n) => n.staff == 2)
            .toList();
        expect(staff2Rt.every((n) => n.isPercussion), isTrue);
        expect(staff2Rt.map((n) => n.midiPitch), equals([36, 38, 36, 42]));
      },
    );

    test(
      'Parser and Exporter preserve expressive dynamic decorations across roundtrip',
      () async {
        const dynamicsAbc = '''X: 6
T: Expressive Dynamics
M: 4/4
L: 1/4
Q: 1/4=100
K: C
!ppp! C !p! D !mp! E !mf! F | !f! [G B d]2 !fermata! !ff! c2 | !sfz! G2 !fp! C2 |]''';

        final parsed1 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(dynamicsAbc)),
          fileName: 'dynamics.abc',
        );
        final score1 = parsed1.package.score;
        expect(score1.measures.length, equals(3));

        final m0 = score1.measures[0].notes;
        expect(
          m0.map((n) => n.dynamicMarking).toList(),
          equals(['ppp', 'p', 'mp', 'mf']),
        );

        final m1 = score1.measures[1].notes;
        expect(m1.first.dynamicMarking, equals('f'));
        expect(m1.last.dynamicMarking, equals('ff'));

        final m2 = score1.measures[2].notes;
        expect(m2.map((n) => n.dynamicMarking).toList(), equals(['sfz', 'fp']));

        final exported = exporter.exportToAbc(parsed1.package);
        for (final dyn in ['ppp', 'p', 'mp', 'mf', 'f', 'ff', 'sfz', 'fp']) {
          expect(exported, contains('!$dyn!'));
        }

        final parsed2 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exported)),
          fileName: 'dynamics_rt.abc',
        );
        final score2 = parsed2.package.score;
        expect(
          score2.measures[0].notes.map((n) => n.dynamicMarking).toList(),
          equals(['ppp', 'p', 'mp', 'mf']),
        );
        expect(score2.measures[1].notes.first.dynamicMarking, equals('f'));
        expect(score2.measures[1].notes.last.dynamicMarking, equals('ff'));
        expect(
          score2.measures[2].notes.map((n) => n.dynamicMarking).toList(),
          equals(['sfz', 'fp']),
        );
      },
    );
  });
}
