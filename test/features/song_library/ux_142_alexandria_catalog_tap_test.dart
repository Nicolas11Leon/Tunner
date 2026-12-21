import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/song_library/domain/alexandria_library_catalog.dart';
import 'package:tunner/features/song_library/domain/score_notation_serializer.dart';
import 'package:tunner/features/song_library/domain/song_decomposer_service.dart';
import 'package:tunner/features/song_library/presentation/alexandria_song_catalog_list.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

const String _kDummyInitialNotation =
    'Do4:4 Re4:4 Mi4:4 Fa4:4 | Sol4:4 Sol4:4 Fa4:4 Mi4:4 | Re4:4 Re4:4 Do4:8';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _FakeMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

Set<String> _measurePitchedSignatures(MeasureEntity measure) {
  return measure.notes
      .where((n) => !n.isRest && n.noteName.isNotEmpty)
      .map((n) => '${n.startTick}:${n.durationTicks}:${n.noteName}')
      .toSet();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ScoreNotationSerializer (UX-142)', () {
    test(
      'serializes all Alexandria catalog presets losslessly and roundtrips through parser',
      () {
        for (final preset in AlexandriaLibraryCatalog.presets) {
          final serialized = ScoreNotationSerializer.serializeAlexandriaPreset(
            preset,
          );
          final sourceMeasures = preset.buildDocument().tracks['piano']!;

          expect(serialized.notation, isNotEmpty);
          expect(serialized.notation, isNot(_kDummyInitialNotation));
          expect(serialized.bpm, preset.bpm.round().clamp(40, 220));

          final reparsed = SongDecomposerService.parseMelodyText(
            serialized.notation,
            serialized.timeSignature,
          );

          expect(reparsed.length, sourceMeasures.length);
          for (int i = 0; i < sourceMeasures.length; i++) {
            expect(reparsed[i].isValidMeasure, isTrue);
            expect(
              _measurePitchedSignatures(reparsed[i]),
              equals(_measurePitchedSignatures(sourceMeasures[i])),
            );
          }
        }
      },
    );

    test('preserves polyphonic chords, multi-staff layers, and rests', () {
      final measures = [
        MeasureEntity(
          index: 0,
          timeSignature: TimeSignature.waltzTime34,
          notes: [
            HierarchicalNote.rest(startTick: 0, durationTicks: 4, staff: 1),
            HierarchicalNote.note(
              startTick: 4,
              durationTicks: 4,
              noteName: 'Mi4',
              staff: 1,
            ),
            HierarchicalNote.note(
              startTick: 4,
              durationTicks: 4,
              noteName: 'Sol4',
              staff: 1,
            ),
            HierarchicalNote.note(
              startTick: 8,
              durationTicks: 4,
              noteName: 'Si4',
              staff: 1,
            ),
            HierarchicalNote.note(
              startTick: 0,
              durationTicks: 4,
              noteName: 'Do3',
              staff: 2,
            ),
          ],
        ),
      ];

      final serialized = ScoreNotationSerializer.serializeMeasures(measures);
      final reparsed = SongDecomposerService.parseMelodyText(
        serialized,
        TimeSignature.waltzTime34,
      );

      expect(reparsed, hasLength(1));
      expect(reparsed.first.isValidMeasure, isTrue);
      expect(
        _measurePitchedSignatures(reparsed.first),
        equals(_measurePitchedSignatures(measures.first)),
      );
    });
  });

  group('AlexandriaSongCatalogList tap in SongDecomposerModal (UX-142)', () {
    late TunerViewModel viewModel;

    setUp(() {
      viewModel = TunerViewModel(
        pitchService: _FakePitchService(),
        metronomeService: _FakeMetroService(),
      );
    });

    void configureViewport(WidgetTester tester) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 760);
      final previous = WidgetController.hitTestWarningShouldBeFatal;
      WidgetController.hitTestWarningShouldBeFatal = true;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        WidgetController.hitTestWarningShouldBeFatal = previous;
      });
    }

    Widget buildModal() {
      return MaterialApp(
        home: StudioThemeScope(
          controller: StudioThemeController(
            initialTokens: StudioDesignTokens.studioOledMonochrome,
          ),
          child: Scaffold(body: SongDecomposerModal(viewModel: viewModel)),
        ),
      );
    }

    Finder notationFieldFinder() => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.maxLines == 2,
    );

    testWidgets(
      'tapping an Alexandria song replaces dummy notation with real score and decomposes accurately',
      (tester) async {
        configureViewport(tester);
        await tester.pumpWidget(buildModal());
        await tester.pumpAndSettle();

        final initialNotation = tester
            .widget<TextField>(notationFieldFinder())
            .controller!
            .text;
        expect(initialNotation, _kDummyInitialNotation);

        final firstPreset = AlexandriaLibraryCatalog.presets[1]; // Pop Dance
        final expectedFirst = ScoreNotationSerializer.serializeAlexandriaPreset(
          firstPreset,
        );

        await tester.tap(find.text('Plantillas'));
        await tester.pumpAndSettle();

        expect(find.byType(AlexandriaSongCatalogList), findsOneWidget);
        final firstCard = find.byKey(
          Key('alexandria_song_card_${firstPreset.id}'),
        );
        await tester.ensureVisible(firstCard);
        await tester.pumpAndSettle();
        await tester.tap(firstCard);
        await tester.pumpAndSettle();

        final notationAfterFirstTap = tester
            .widget<TextField>(notationFieldFinder())
            .controller!
            .text;
        expect(notationAfterFirstTap, isNot(_kDummyInitialNotation));
        expect(notationAfterFirstTap, expectedFirst.notation);

        final textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(textFields[0].controller!.text, firstPreset.title);
        expect(
          textFields[1].controller!.text,
          'Alejandría • ${firstPreset.genre}',
        );
        expect(find.text('${firstPreset.bpm.round()} BPM'), findsOneWidget);

        final decomposeBtn = find.textContaining(
          'Descomponer y Cargar al Estudio',
        );
        await tester.ensureVisible(decomposeBtn);
        await tester.pumpAndSettle();
        await tester.tap(decomposeBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        final decomposed = viewModel.activePackage;
        expect(decomposed.title, firstPreset.title);
        expect(decomposed.composer, 'Alejandría • ${firstPreset.genre}');
        expect(decomposed.defaultBpm, firstPreset.bpm.round());

        final sourcePiano = firstPreset.buildDocument().tracks['piano']!;
        expect(decomposed.score.measures.length, sourcePiano.length);
        for (int i = 0; i < sourcePiano.length; i++) {
          expect(
            _measurePitchedSignatures(decomposed.score.measures[i]),
            equals(_measurePitchedSignatures(sourcePiano[i])),
          );
        }
      },
    );

    testWidgets(
      'tapping a second Alexandria song updates notation to distinct score and restores time signature',
      (tester) async {
        configureViewport(tester);
        await tester.pumpWidget(buildModal());
        await tester.pumpAndSettle();

        // Switch editor meter to 3/4 to verify Alexandria selection resets it to 4/4.
        await tester.tap(find.byType(DropdownButton<TimeSignature>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('3/4 (Vals)').last);
        await tester.pumpAndSettle();
        expect(find.text('3/4 (Vals)'), findsOneWidget);

        final firstPreset = AlexandriaLibraryCatalog.presets[0]; // Classic Rock
        final secondPreset =
            AlexandriaLibraryCatalog.presets[2]; // Funk Syncopated Pocket
        final expectedFirst = ScoreNotationSerializer.serializeAlexandriaPreset(
          firstPreset,
        );
        final expectedSecond =
            ScoreNotationSerializer.serializeAlexandriaPreset(secondPreset);
        expect(expectedSecond.notation, isNot(expectedFirst.notation));

        // Tap first song
        await tester.tap(find.text('Plantillas'));
        await tester.pumpAndSettle();
        final firstCard = find.byKey(
          Key('alexandria_song_card_${firstPreset.id}'),
        );
        await tester.ensureVisible(firstCard);
        await tester.pumpAndSettle();
        await tester.tap(firstCard);
        await tester.pumpAndSettle();

        expect(
          tester.widget<TextField>(notationFieldFinder()).controller!.text,
          expectedFirst.notation,
        );
        expect(find.text('4/4 (Común)'), findsOneWidget);

        // Tap second song
        await tester.tap(find.text('Plantillas'));
        await tester.pumpAndSettle();
        final secondCard = find.byKey(
          Key('alexandria_song_card_${secondPreset.id}'),
        );
        await tester.ensureVisible(secondCard);
        await tester.pumpAndSettle();
        await tester.tap(secondCard);
        await tester.pumpAndSettle();

        final textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(textFields[0].controller!.text, secondPreset.title);
        expect(
          textFields[1].controller!.text,
          'Alejandría • ${secondPreset.genre}',
        );
        expect(find.text('${secondPreset.bpm.round()} BPM'), findsOneWidget);
        expect(
          tester.widget<TextField>(notationFieldFinder()).controller!.text,
          expectedSecond.notation,
        );
        expect(
          tester.widget<TextField>(notationFieldFinder()).controller!.text,
          isNot(expectedFirst.notation),
        );
      },
    );
  });
}
