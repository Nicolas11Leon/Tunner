import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/features/sheet_music/domain/score_tree.dart';
import 'package:tunner/features/universal_importer/data/abc_score_parser.dart';
import 'package:tunner/features/universal_importer/domain/canonical_abc_exporter.dart';

void main() {
  const parser = AbcScoreParser();
  const exporter = CanonicalAbcExporter();

  group('A2-US-5.5: Emision de becuadros (=) y estado de compas en exportador', () {
    test(
      'Si natural en Fa mayor (K:F) se exporta como =B y al reimportar vuelve a Si4, nunca Sib4',
      () async {
        final score = HierarchicalScore(
          title: 'Becuadro en Fa Mayor',
          baseBpm: 100,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              keySignatureFifths: -1, // K: F (Sib por armadura)
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Sib4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Si4',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Si4',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'La4',
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              keySignatureFifths: -1,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Sib4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Do5',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Fa4',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Fa4',
                ),
              ],
            ),
          ],
        );

        final exportedAbc = exporter.exportScore(
          score: score,
          title: score.title,
        );
        expect(exportedAbc, contains('K: F'));
        expect(exportedAbc, contains('=B'));
        // La primera nota Sib4 sigue la armadura y no necesita prefijo redundante _B
        expect(exportedAbc, contains('B =B B A'));
        // En el segundo compas, la barra | reinicio el estado y Sib4 no lleva _
        expect(exportedAbc, contains('B c F F'));

        final reparsed = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exportedAbc)),
          fileName: 'becuadro_f_major.abc',
        );

        final m0Notes = reparsed.package.score.measures[0].notes;
        expect(
          m0Notes.map((n) => n.noteName).toList(),
          equals(['Sib4', 'Si4', 'Si4', 'La4']),
        );
        expect(
          reparsed.package.score.measures[0].keySignatureFifths,
          equals(-1),
        );

        final m1Notes = reparsed.package.score.measures[1].notes;
        expect(
          m1Notes.map((n) => n.noteName).toList(),
          equals(['Sib4', 'Do5', 'Fa4', 'Fa4']),
        );
      },
    );

    test(
      'Cancelacion de sostenidos, bemoles y dobles alteraciones intra-compas emite = y round-trip exacto',
      () async {
        final score = HierarchicalScore(
          title: 'Cancelaciones Intra-Compas',
          baseBpm: 96,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              keySignatureFifths: 0, // K: C
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Fa#4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Fa#4',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Fa4',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Fa4',
                ),
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              keySignatureFifths: 0,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Mibb4',
                ),
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'Mi4',
                ),
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: 'Do##5',
                ),
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: 'Do5',
                ),
              ],
            ),
          ],
        );

        final exported = exporter.exportScore(score: score, title: score.title);
        expect(exported, contains('^F F =F F'));
        expect(exported, contains('__E =E ^^c =c'));

        final reparsed = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exported)),
          fileName: 'cancel_intra_bar.abc',
        );
        expect(
          reparsed.package.score.measures[0].notes
              .map((n) => n.noteName)
              .toList(),
          equals(['Fa#4', 'Fa#4', 'Fa4', 'Fa4']),
        );
        expect(
          reparsed.package.score.measures[1].notes
              .map((n) => n.noteName)
              .toList(),
          equals(['Mibb4', 'Mi4', 'Do##5', 'Do5']),
        );
      },
    );
  });

  group('A2-US-5.5: Persistencia por (step, octave) hasta barra | en parser ABC', () {
    test(
      'Persistencia aislada por (step, octave) y reinicio tras barra de compas |',
      () async {
        const abc = '''X: 1
T: Persistencia por Step y Octava
M: 4/4
L: 1/4
K: F
^F F f =F | F B =B B | B _E E =E |]''';

        final result = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(abc)),
          fileName: 'bar_persistence.abc',
        );
        final measures = result.package.score.measures;
        expect(measures.length, equals(3));

        // Compas 1: ^F (Fa#4) persiste en F (Fa#4), NO afecta f (Fa5 -> Fa5), luego =F (Fa4)
        expect(
          measures[0].notes.map((n) => n.noteName).toList(),
          equals(['Fa#4', 'Fa#4', 'Fa5', 'Fa4']),
        );

        // Compas 2: tras | la F vuelve a Fa4, B es Sib4 por K:F, =B es Si4 y persiste en el ultimo B -> Si4
        expect(
          measures[1].notes.map((n) => n.noteName).toList(),
          equals(['Fa4', 'Sib4', 'Si4', 'Si4']),
        );

        // Compas 3: tras | la B vuelve a Sib4 por K:F, _E -> Mib4 persiste en E -> Mib4, luego =E -> Mi4
        expect(
          measures[2].notes.map((n) => n.noteName).toList(),
          equals(['Sib4', 'Mib4', 'Mib4', 'Mi4']),
        );
      },
    );

    test(
      'Persistencia de alteraciones dentro y despues de acordes [ ... ] por (step, octave)',
      () async {
        const abc = '''X: 1
T: Acordes con Alteraciones
M: 4/4
L: 1/4
K: G
[=FA] F [fA] B | F2 z2 |]''';

        final result = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(abc)),
          fileName: 'chord_accidentals.abc',
        );
        final m0 = result.package.score.measures[0];
        final m1 = result.package.score.measures[1];

        // En K:G, [=FA] cancela F4 a Fa4; siguiente F (octava 4) persiste Fa4; f (octava 5) sigue en armadura Fa#5
        expect(
          m0.notes.map((n) => n.noteName).toList(),
          equals(['Fa4', 'La4', 'Fa4', 'Fa#5', 'La4', 'Si4']),
        );
        // En compas 2 se reinicia a la armadura K:G -> Fa#4
        expect(m1.notes.first.noteName, equals('Fa#4'));
      },
    );
  });

  group(
    'A2-US-5.5: Armadura importada y modos (K:Am, K:Ddor, K:F, K:Bb, inline [K:])',
    () {
      test(
        'Importa armaduras y modos con keySignatureFifths y keyMap fieles en ida y vuelta',
        () async {
          final cases =
              <
                ({
                  String abcKey,
                  int expectedFifths,
                  theory.KeyMode expectedMode,
                  List<String> expectedNotes,
                })
              >[
                (
                  abcKey: 'Am',
                  expectedFifths: 0,
                  expectedMode: theory.KeyMode.minor,
                  expectedNotes: [
                    'La4',
                    'Si4',
                    'Do5',
                    'Re5',
                    'Mi5',
                    'Fa5',
                    'Sol5',
                  ],
                ),
                (
                  abcKey: 'Ddor',
                  expectedFifths: 0,
                  expectedMode: theory.KeyMode.dorian,
                  expectedNotes: [
                    'Re4',
                    'Mi4',
                    'Fa4',
                    'Sol4',
                    'La4',
                    'Si4',
                    'Do5',
                  ],
                ),
                (
                  abcKey: 'F',
                  expectedFifths: -1,
                  expectedMode: theory.KeyMode.major,
                  expectedNotes: [
                    'Fa4',
                    'Sol4',
                    'La4',
                    'Sib4',
                    'Do5',
                    'Re5',
                    'Mi5',
                  ],
                ),
                (
                  abcKey: 'Bb',
                  expectedFifths: -2,
                  expectedMode: theory.KeyMode.major,
                  expectedNotes: [
                    'Sib3',
                    'Do4',
                    'Re4',
                    'Mib4',
                    'Fa4',
                    'Sol4',
                    'La4',
                  ],
                ),
                (
                  abcKey: 'Gmix',
                  expectedFifths: 0,
                  expectedMode: theory.KeyMode.mixolydian,
                  expectedNotes: [
                    'Sol4',
                    'La4',
                    'Si4',
                    'Do5',
                    'Re5',
                    'Mi5',
                    'Fa5',
                  ],
                ),
                (
                  abcKey: 'Edor',
                  expectedFifths: 2,
                  expectedMode: theory.KeyMode.dorian,
                  expectedNotes: [
                    'Mi4',
                    'Fa#4',
                    'Sol4',
                    'La4',
                    'Si4',
                    'Do#5',
                    'Re5',
                  ],
                ),
                (
                  abcKey: 'Flyd',
                  expectedFifths: 0,
                  expectedMode: theory.KeyMode.lydian,
                  expectedNotes: [
                    'Fa4',
                    'Sol4',
                    'La4',
                    'Si4',
                    'Do5',
                    'Re5',
                    'Mi5',
                  ],
                ),
                (
                  abcKey: 'Ephryg',
                  expectedFifths: 0,
                  expectedMode: theory.KeyMode.phrygian,
                  expectedNotes: [
                    'Mi4',
                    'Fa4',
                    'Sol4',
                    'La4',
                    'Si4',
                    'Do5',
                    'Re5',
                  ],
                ),
              ];

          for (final c in cases) {
            final noteBody = switch (c.abcKey) {
              'Am' => 'A B c d e f g',
              'Ddor' => 'D E F G A B c',
              'F' => 'F G A B c d e',
              'Bb' => 'B, C D E F G A',
              'Gmix' => 'G A B c d e f',
              'Edor' => 'E F G A B c d',
              'Flyd' => 'F G A B c d e',
              'Ephryg' => 'E F G A B c d',
              _ => 'C D E F G A B',
            };
            final abc =
                '''X: 1
T: Modo ${c.abcKey}
M: 7/4
L: 1/4
K: ${c.abcKey}
$noteBody |]''';

            final parsed1 = await parser.parseScoreData(
              bytes: Uint8List.fromList(utf8.encode(abc)),
              fileName: 'mode_${c.abcKey}.abc',
            );

            final score1 = parsed1.package.score;
            expect(
              score1.measures.first.keySignatureFifths,
              equals(c.expectedFifths),
              reason: 'fifths incorrecto en K:${c.abcKey}',
            );
            expect(
              score1.keyMap?.keyAtTick(0).mode,
              equals(c.expectedMode),
              reason: 'mode incorrecto en K:${c.abcKey}',
            );
            expect(
              score1.measures.first.notes.map((n) => n.noteName).toList(),
              equals(c.expectedNotes),
              reason: 'notas incorrectas en K:${c.abcKey}',
            );

            final exported = exporter.exportToAbc(parsed1.package);
            final parsed2 = await parser.parseScoreData(
              bytes: Uint8List.fromList(utf8.encode(exported)),
              fileName: 'mode_${c.abcKey}_rt.abc',
            );
            final score2 = parsed2.package.score;
            expect(
              score2.measures.first.keySignatureFifths,
              equals(c.expectedFifths),
            );
            expect(score2.keyMap?.keyAtTick(0).mode, equals(c.expectedMode));
            expect(
              score2.measures.first.notes.map((n) => n.noteName).toList(),
              equals(c.expectedNotes),
            );
          }
        },
      );

      test(
        'Soporta cambio de armadura inline [K:...] entre compases con round-trip fiel',
        () async {
          const abc = '''X: 1
T: Cambio Inline de Armadura
M: 4/4
L: 1/4
K: F
F G A B | [K:D] D E F G |]''';

          final parsed1 = await parser.parseScoreData(
            bytes: Uint8List.fromList(utf8.encode(abc)),
            fileName: 'inline_key.abc',
          );
          expect(parsed1.package.score.measures.length, equals(2));
          expect(
            parsed1.package.score.measures[0].keySignatureFifths,
            equals(-1),
          );
          expect(
            parsed1.package.score.measures[1].keySignatureFifths,
            equals(2),
          );
          expect(
            parsed1.package.score.measures[0].notes
                .map((n) => n.noteName)
                .toList(),
            equals(['Fa4', 'Sol4', 'La4', 'Sib4']),
          );
          expect(
            parsed1.package.score.measures[1].notes
                .map((n) => n.noteName)
                .toList(),
            equals(['Re4', 'Mi4', 'Fa#4', 'Sol4']),
          );

          final exported = exporter.exportToAbc(parsed1.package);
          expect(exported, contains('K: F'));
          expect(exported, contains('[K:D]'));

          final parsed2 = await parser.parseScoreData(
            bytes: Uint8List.fromList(utf8.encode(exported)),
            fileName: 'inline_key_rt.abc',
          );
          expect(
            parsed2.package.score.measures[0].keySignatureFifths,
            equals(-1),
          );
          expect(
            parsed2.package.score.measures[1].keySignatureFifths,
            equals(2),
          );
          expect(
            parsed2.package.score.measures[1].notes
                .map((n) => n.noteName)
                .toList(),
            equals(['Re4', 'Mi4', 'Fa#4', 'Sol4']),
          );
        },
      );
    },
  );

  group('A2-US-5.5: Grupos irregulares (3, (3:2:3, (5 en PPQ 960 con ida y vuelta', () {
    test(
      'Tresillos de corcheas (3 y (3:2:3 con armadura y alteraciones intra-compas',
      () async {
        const abc = '''X: 1
T: Tresillos Con Alteraciones
M: 4/4
L: 1/8
K: F
(3B=BB (3:2:3^FGA G2 c2 |]''';

        final parsed1 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(abc)),
          fileName: 'triplets_acc.abc',
        );
        final score1 = parsed1.package.score;
        expect(
          score1.schemaVersion,
          equals(HierarchicalScore.currentSchemaVersion),
        );
        expect(score1.ticksPerQuarter, equals(theory.ppq));

        final m0 = score1.measures.first;
        expect(m0.ticksPerQuarter, equals(theory.ppq));
        expect(m0.keySignatureFifths, equals(-1));
        expect(m0.isValidMeasure, isTrue);
        expect(m0.notes.length, equals(8));

        // Primer tresillo: B (=Sib4), =B (=Si4), B (=Si4 por persistencia!) -> 320 ticks cada uno
        expect(m0.notes[0].noteName, equals('Sib4'));
        expect(m0.notes[0].startTick, equals(0));
        expect(m0.notes[0].durationTicks, equals(320));
        expect(m0.notes[1].noteName, equals('Si4'));
        expect(m0.notes[1].startTick, equals(320));
        expect(m0.notes[1].durationTicks, equals(320));
        expect(m0.notes[2].noteName, equals('Si4'));
        expect(m0.notes[2].startTick, equals(640));
        expect(m0.notes[2].durationTicks, equals(320));

        // Segundo tresillo (3:2:3): ^F G A -> 320 ticks cada uno en 960, 1280, 1600
        expect(m0.notes[3].noteName, equals('Fa#4'));
        expect(m0.notes[3].startTick, equals(960));
        expect(m0.notes[3].durationTicks, equals(320));
        expect(m0.notes[4].noteName, equals('Sol4'));
        expect(m0.notes[4].startTick, equals(1280));
        expect(m0.notes[4].durationTicks, equals(320));
        expect(m0.notes[5].noteName, equals('La4'));
        expect(m0.notes[5].startTick, equals(1600));
        expect(m0.notes[5].durationTicks, equals(320));

        // G2, c2 -> 960 ticks cada uno en 1920, 2880
        expect(m0.notes[6].noteName, equals('Sol4'));
        expect(m0.notes[6].startTick, equals(1920));
        expect(m0.notes[6].durationTicks, equals(960));
        expect(m0.notes[7].noteName, equals('Do5'));
        expect(m0.notes[7].startTick, equals(2880));
        expect(m0.notes[7].durationTicks, equals(960));

        // Exportar y reimportar: debe conservar tanto becuadros como duraciones PPQ 960
        final exported = exporter.exportToAbc(parsed1.package);
        expect(exported, contains('=B'));
        expect(exported, contains('(3'));

        final parsed2 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exported)),
          fileName: 'triplets_acc_rt.abc',
        );
        final m0Rt = parsed2.package.score.measures.first;
        expect(m0Rt.isValidMeasure, isTrue);
        expect(m0Rt.keySignatureFifths, equals(-1));
        expect(
          m0Rt.notes
              .map((n) => (n.noteName, n.startTick, n.durationTicks))
              .toList(),
          equals(
            m0.notes
                .map((n) => (n.noteName, n.startTick, n.durationTicks))
                .toList(),
          ),
        );
      },
    );

    test(
      'Quintillos (5 y tresillos de negras (3:2:3 con ligadura de expresion (CDE) sin colisionar',
      () async {
        const abc = '''X: 1
T: Quintillos y Ligadura Expresiva
M: 4/4
L: 1/16
K: Bb
(5CDEFG (3:2:3B4=B4c4 (A2G2) |]''';

        final parsed1 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(abc)),
          fileName: 'quintuplets_slur.abc',
        );
        final m0 = parsed1.package.score.measures.first;
        expect(m0.ticksPerQuarter, equals(theory.ppq));
        expect(m0.keySignatureFifths, equals(-2));
        expect(m0.isValidMeasure, isTrue);
        expect(m0.notes.length, equals(10));

        // 5 semicorcheas en quintillo = 192 ticks cada una (5 * 192 = 960 = 1 negra)
        for (int i = 0; i < 5; i++) {
          expect(m0.notes[i].startTick, equals(i * 192));
          expect(m0.notes[i].durationTicks, equals(192));
        }
        expect(
          m0.notes.sublist(0, 5).map((n) => n.noteName).toList(),
          equals(['Do4', 'Re4', 'Mib4', 'Fa4', 'Sol4']),
        );

        // Tresillo de negras (3:2:3 sobre B4 = 1 negra): 640 ticks cada una (3 * 640 = 1920 = 2 negras)
        expect(m0.notes[5].noteName, equals('Sib4'));
        expect(m0.notes[5].startTick, equals(960));
        expect(m0.notes[5].durationTicks, equals(640));
        expect(m0.notes[6].noteName, equals('Si4'));
        expect(m0.notes[6].startTick, equals(1600));
        expect(m0.notes[6].durationTicks, equals(640));
        expect(m0.notes[7].noteName, equals('Do5'));
        expect(m0.notes[7].startTick, equals(2240));
        expect(m0.notes[7].durationTicks, equals(640));

        // Ligadura de expresion (A2G2) NO debe tratarse como tupla: 480 ticks cada corchea
        expect(m0.notes[8].noteName, equals('La4'));
        expect(m0.notes[8].startTick, equals(2880));
        expect(m0.notes[8].durationTicks, equals(480));
        expect(m0.notes[9].noteName, equals('Sol4'));
        expect(m0.notes[9].startTick, equals(3360));
        expect(m0.notes[9].durationTicks, equals(480));

        final exported = exporter.exportToAbc(parsed1.package);
        expect(exported, contains('(5'));
        expect(exported, contains('(3'));
        expect(exported, contains('=B'));

        final parsed2 = await parser.parseScoreData(
          bytes: Uint8List.fromList(utf8.encode(exported)),
          fileName: 'quintuplets_slur_rt.abc',
        );
        final m0Rt = parsed2.package.score.measures.first;
        expect(m0Rt.isValidMeasure, isTrue);
        expect(
          m0Rt.notes
              .map((n) => (n.noteName, n.startTick, n.durationTicks))
              .toList(),
          equals(
            m0.notes
                .map((n) => (n.noteName, n.startTick, n.durationTicks))
                .toList(),
          ),
        );
      },
    );
  });
}
