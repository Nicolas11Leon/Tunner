import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:tunner/core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/universal_importer/domain/parsed_score_result_entity.dart';
import 'package:tunner/features/universal_importer/domain/omr_note_reconstructor.dart';
import 'package:tunner/features/universal_importer/domain/omr_recognition_options.dart';
import 'package:tunner/features/universal_importer/domain/omr_staff_detector.dart';
import 'package:tunner/features/universal_importer/data/json_omr_recognition_options_store.dart';
import 'package:tunner/features/universal_importer/presentation/omr_review_dialog.dart';
import 'package:tunner/features/universal_importer/domain/vector_omr_engine.dart';

void main() {
  test('reconstruye cabezas alineadas como acorde simultáneo', () {
    const staff = StaffSystem(
      lineY: [0, 10, 20, 30, 40],
      staffSpace: 10,
      startX: 0,
      endX: 100,
    );
    final notes = const OmrNoteReconstructor().findNotesInStaffRegion(
      rects: const [
        OmrRect(x: 18, y: 28, width: 8, height: 8),
        OmrRect(x: 19, y: 18, width: 8, height: 8),
        OmrRect(x: 55, y: 28, width: 8, height: 8),
      ],
      lines: const [],
      staff: staff,
      barlineXs: const [],
      startX: 0,
      endX: 100,
      maxTicks: 64,
      clef: theory.ClefType.treble,
      keySignatureFifths: 0,
      accidentals: const [],
      consumedLineIndices: const {},
      consumedRectIndices: const {},
      staffNumber: 2,
    );

    final sounding = notes.where((note) => !note.isRest).toList();
    expect(sounding, hasLength(3));
    expect(sounding[0].startTick, sounding[1].startTick);
    expect(sounding[2].startTick, greaterThan(sounding[1].startTick));
    expect(sounding.every((note) => note.staff == 2), isTrue);
    final remaining = sounding.map((note) => note.noteName).toList();
    const reference = ['Si4', 'Re5', 'Re5'];
    var truePositives = 0;
    for (final expected in reference) {
      final match = remaining.indexOf(expected);
      if (match >= 0) {
        truePositives++;
        remaining.removeAt(match);
      }
    }
    final metrics = OmrEventMetrics(
      truePositives: truePositives,
      falsePositives: remaining.length,
      falseNegatives: reference.length - truePositives,
    );
    expect(metrics.precision, 1);
    expect(metrics.recall, 1);
  });

  test('distingue dos voces simultáneas por dirección opuesta de plicas', () {
    const staff = StaffSystem(
      lineY: [0, 10, 20, 30, 40],
      staffSpace: 10,
      startX: 0,
      endX: 100,
    );
    final notes = const OmrNoteReconstructor().findNotesInStaffRegion(
      rects: const [
        OmrRect(x: 18, y: 28, width: 8, height: 8),
        OmrRect(x: 18, y: 18, width: 8, height: 8),
      ],
      lines: const [
        OmrLine(x1: 27, y1: 30, x2: 27, y2: 50),
        OmrLine(x1: 18, y1: 4, x2: 18, y2: 24),
      ],
      staff: staff,
      barlineXs: const [],
      startX: 0,
      endX: 100,
      maxTicks: 64,
      clef: theory.ClefType.treble,
      keySignatureFifths: 0,
      accidentals: const [],
      consumedLineIndices: const {},
      consumedRectIndices: const {},
    );

    final sounding = notes.where((note) => !note.isRest).toList();
    expect(sounding, hasLength(2));
    expect(sounding.map((note) => note.voice).toSet(), {1, 2});
    expect(sounding[0].startTick, sounding[1].startTick);
  });

  test('sanitiza umbral fuera de rango a default del perfil', () {
    final options = OmrRecognitionOptions(
      profile: OmrRecognitionProfile.precision,
      confidenceThreshold: 9,
    ).sanitized();
    expect(options.confidenceThreshold, 0.8);
    expect(
      options.diagnostics,
      contains('Umbral OMR inválido; se restauró el valor seguro del perfil.'),
    );
  });

  test('round-trip conserva clave independiente por pentagrama', () {
    final measure = MeasureEntity(
      index: 0,
      timeSignature: const TimeSignature(4, 4),
      notes: [
        HierarchicalNote.note(
          startTick: 0,
          durationTicks: 4,
          noteName: 'Do4',
          staff: 1,
        ),
      ],
      staffClefs: const {1: theory.ClefType.treble, 2: theory.ClefType.bass},
    );

    final decoded = MeasureEntity.fromMap(measure.toMap());
    expect(decoded.staffClefs, measure.staffClefs);
  });

  test('solo agrupa staves cuando una barra los conecta explícitamente', () {
    const staves = [
      StaffSystem(
        lineY: [50, 60, 70, 80, 90],
        staffSpace: 10,
        startX: 0,
        endX: 100,
      ),
      StaffSystem(
        lineY: [0, 10, 20, 30, 40],
        staffSpace: 10,
        startX: 0,
        endX: 100,
      ),
    ];
    const connector = OmrLine(x1: 5, y1: 0, x2: 5, y2: 90);

    expect(
      const OmrStaffDetector().groupByExplicitConnectors(staves, [connector]),
      [
        [0, 1],
      ],
    );
    expect(
      const OmrStaffDetector().groupByExplicitConnectors(staves, const []),
      [
        [0],
        [1],
      ],
    );
  });

  test('calcula precision y recall sin esconder falsos positivos', () {
    const metrics = OmrEventMetrics(
      truePositives: 3,
      falsePositives: 1,
      falseNegatives: 2,
    );
    expect(metrics.precision, 0.75);
    expect(metrics.recall, 0.6);
    expect(metrics.f1, closeTo(0.6666667, 0.000001));
  });

  test('fixture bitmap ruidoso conserva el pentagrama y baja evidencia', () {
    const width = 100;
    const height = 100;
    final pixels = Uint8List(width * height);
    for (final row in [20, 30, 40, 50, 60]) {
      for (var col = 0; col < width; col++) {
        pixels[row * width + col] = 255;
      }
    }
    for (var i = 0; i < 20; i++) {
      pixels[(i * 7 % height) * width + (i * 13 % width)] = 255;
    }
    final result = const VectorOmrEngine().analyzeBitmap(
      OmrBitmap(width: width, height: height, pixels: pixels),
    );

    expect(result.score.staffCount, 1);
    expect(result.confidence, isNotNull);
    expect(result.confidence!.score, lessThan(1));
    expect(result.confidence!.reasons, isNotEmpty);
  });

  test('fixture de gran pentagrama acoplado mantiene las notas por staff', () {
    final lines = <OmrLine>[
      for (final y in [
        60.0,
        70.0,
        80.0,
        90.0,
        100.0,
        10.0,
        20.0,
        30.0,
        40.0,
        50.0,
      ])
        OmrLine(x1: 0, y1: y, x2: 100, y2: y),
      const OmrLine(x1: 1, y1: 10, x2: 1, y2: 100),
      const OmrLine(x1: 65, y1: 10, x2: 65, y2: 100),
    ];
    final result = const VectorOmrEngine().analyzeGeometricElements(
      lines: lines,
      rects: const [
        OmrRect(x: 20, y: 78, width: 5, height: 5),
        OmrRect(x: 20, y: 28, width: 5, height: 5),
      ],
    );
    final notes = result.score.measures
        .expand((measure) => measure.notes)
        .where((note) => !note.isRest)
        .toList();

    expect(result.score.staffCount, 2);
    expect(result.score.measures.length, 2);
    expect(result.score.measures.first.staffClefs.keys, containsAll([1, 2]));
    expect(notes.map((note) => note.staff).toSet(), containsAll([1, 2]));
  });

  test('persiste opciones personalizadas por perfil local', () async {
    final directory = await Directory.systemTemp.createTemp('omr-prefs-');
    addTearDown(() => directory.delete(recursive: true));
    final store = JsonOmrRecognitionOptionsStore(
      directoryProvider: () async => directory,
    );
    const options = OmrRecognitionOptions(
      profile: OmrRecognitionProfile.precision,
      groupStaves: false,
      detectVoices: true,
      confidenceThreshold: 0.9,
    );

    await store.save(options);
    final loaded = await store.loadActive();
    expect(loaded.profile, OmrRecognitionProfile.precision);
    expect(loaded.groupStaves, isFalse);
    expect(loaded.confidenceThreshold, 0.9);
  });

  testWidgets('confirma la corrección como copia sin mutar el original', (
    tester,
  ) async {
    final source = ParsedScoreResult(
      package: SongPackage(
        id: 'fixture',
        title: 'Fixture',
        composer: '',
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.beginner,
        defaultBpm: 120,
        score: HierarchicalScore(
          title: 'Fixture',
          staffCount: 2,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: const TimeSignature(4, 4),
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'Do4',
                  staff: 1,
                ),
              ],
            ),
          ],
        ),
        tracks: const [],
      ),
      format: 'PDF',
      totalMeasures: 1,
      totalNotes: 1,
    );
    ParsedScoreResult? confirmed;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                confirmed = await showDialog<ParsedScoreResult>(
                  context: context,
                  builder: (_) => OmrReviewDialog(result: source),
                );
              },
              child: const Text('Abrir revisión'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir revisión'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compás 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('omr_staff_0_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Staff 2').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar e importar'));
    await tester.pumpAndSettle();

    expect(source.package.score.measures.single.notes.single.staff, 1);
    expect(confirmed!.package.score.measures.single.notes.single.staff, 2);
  });
}
