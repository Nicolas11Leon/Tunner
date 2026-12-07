import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/score_editor/presentation/score_editor_modal.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/workspaces/presentation/composition_notation_workspace_view.dart';

const String _sampleMusicXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Estudio Drop MusicXML</work-title></work>
  <identification><creator type="composer">Tunner Test</creator></identification>
  <part-list>
    <score-part id="P1"><part-name>Voz</part-name></score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <time><beats>4</beats><beat-type>4</beat-type></time>
      </attributes>
      <sound tempo="120"/>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration></note>
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration></note>
      <note><pitch><step>G</step><octave>4</octave></pitch><duration>4</duration></note>
      <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration></note>
    </measure>
    <measure number="2">
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>8</duration></note>
      <note><pitch><step>G</step><octave>4</octave></pitch><duration>8</duration></note>
    </measure>
  </part>
</score-partwise>''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-5.1 SheetMusic & ScoreEditor Drag & Drop', () {
    late StudioCompositionRoot root;
    late TunerViewModel viewModel;
    late StudioDragDropRouter router;
    late StudioDragSessionController sessionController;
    late StudioThemeController themeController;

    setUp(() async {
      final tempDir = Directory.systemTemp.createTempSync('sheet_dnd_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => tempDir.path);
      addTearDown(() { if (tempDir.existsSync()) tempDir.deleteSync(recursive: true); });
      root = StudioCompositionRoot.create(
        disablePlatformPlugins: true,
        workspaceRootOverride: tempDir,
      );
      viewModel = root.createTunerViewModel(seedDefaults: false);
      viewModel.onScoreSessionUpdated = null;
      await viewModel.isInitialized;
      router = StudioDragDropRouter();
      sessionController = StudioDragSessionController(router: router);
      themeController = StudioThemeController(
        initialTokens: StudioDesignTokens.studioOledMonochrome,
      );
    });

    tearDown(() {
      sessionController.dispose();
      viewModel.dispose();
      root.dispose();
    });

    Widget wrapWithStudio({required Widget child}) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<TunerViewModel>.value(value: viewModel),
          Provider<StudioDragDropRouter>.value(value: router),
          Provider<StudioDragSessionController>.value(
            value: sessionController,
          ),
        ],
        child: MaterialApp(
          home: StudioThemeScope(
            controller: themeController,
            child: Scaffold(body: child),
          ),
        ),
      );
    }

    testWidgets(
      'opens dropped MusicXML scoreFile in SheetMusic viewer and syncs ScoreSession',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          wrapWithStudio(
            child: CompositionNotationWorkspaceView(
              viewModel: viewModel,
              palette: viewModel.currentPalette,
              onOpenLibraryModal: () {},
              onOpenMixerModal: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const Key('sheet_music_viewer_drop_zone')),
          findsOneWidget,
        );
        expect(router.hasTarget('sheet_music_viewer'), isTrue);
        expect(
          router.descriptorFor('sheet_music_viewer')?.zone,
          StudioDropTargetZone.sheetMusicViewer,
        );

        final scorePayload = StudioDragPayload(
          id: 'xml-score-1',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Estudio Drop MusicXML',
          extension: 'musicxml',
          bytes: Uint8List.fromList(utf8.encode(_sampleMusicXml)),
        );

        final result = await tester.runAsync(
          () => router.dispatch(scorePayload, 'sheet_music_viewer'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(result!.success, isTrue);
        expect(
          viewModel.activePackage.title,
          contains('Estudio Drop MusicXML'),
        );
        expect(viewModel.activePackage.totalMeasures, equals(2));
        expect(
          root.scoreSession.activeScore?.title,
          contains('Estudio Drop MusicXML'),
        );
      },
    );

    testWidgets(
      'opens dropped alexandriaSong into SheetMusic viewer and ScoreSession',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final alexSong = SongPackage(
          id: 'alex_nocturne_9_2',
          title: 'Nocturno Op. 9 No. 2',
          composer: 'Frédéric Chopin',
          genre: MusicGenre.classical,
          difficulty: SongDifficulty.intermediate,
          defaultBpm: 92,
          score: HierarchicalScore(
            title: 'Nocturno Op. 9 No. 2',
            baseBpm: 92,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: TimeSignature.commonTime44,
                notes: [
                  const HierarchicalNote(
                    startTick: 0,
                    durationTicks: 8,
                    noteName: 'Sol4',
                  ),
                  const HierarchicalNote(
                    startTick: 8,
                    durationTicks: 8,
                    noteName: 'Fa4',
                  ),
                ],
              ),
            ],
          ),
          tracks: const [],
        );
        viewModel.addSongPackage(alexSong);
        // Switch back to a different workspace score first
        viewModel.createWorkspaceScore(
          title: 'Borrador Inicial',
          bpm: 100,
          timeSignature: TimeSignature.commonTime44,
          initialMeasures: 1,
        );
        expect(viewModel.activePackage.title, equals('Borrador Inicial'));

        await tester.pumpWidget(
          wrapWithStudio(
            child: CompositionNotationWorkspaceView(
              viewModel: viewModel,
              palette: viewModel.currentPalette,
              onOpenLibraryModal: () {},
              onOpenMixerModal: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        final alexPayload = StudioDragPayload(
          id: 'alex_nocturne_9_2',
          kind: StudioDragPayloadKind.alexandriaSong,
          title: 'Nocturno Op. 9 No. 2',
        );

        final result = await router.dispatch(alexPayload, 'sheet_music_viewer');
        await tester.pump(const Duration(milliseconds: 50));

        expect(result.success, isTrue);
        expect(viewModel.activePackage.id, equals('alex_nocturne_9_2'));
        expect(
          root.scoreSession.activeScore?.title,
          equals('Nocturno Op. 9 No. 2'),
        );
      },
    );

    testWidgets(
      'ScoreEditor supports opening scoreFile, shiftAppend modifier, and dedicated scoreEditorAppend zone',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.runAsync(() async {
          viewModel.createWorkspaceScore(
            title: 'Obra Base',
            bpm: 110,
            timeSignature: TimeSignature.commonTime44,
            initialMeasures: 2,
          );
          await Future<void>.delayed(const Duration(milliseconds: 30));
        });
        expect(viewModel.activePackage.totalMeasures, equals(2));

        await tester.pumpWidget(
          wrapWithStudio(child: const ScoreEditorModal()),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byKey(const Key('score_editor_drop_zone')), findsOneWidget);
        expect(
          find.byKey(const Key('score_editor_append_drop_zone')),
          findsOneWidget,
        );
        expect(router.hasTarget('score_editor_canvas'), isTrue);
        expect(router.hasTarget('score_editor_append'), isTrue);

        final scorePayload = StudioDragPayload(
          id: 'xml-append-1',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Estudio Drop MusicXML',
          extension: 'musicxml',
          bytes: Uint8List.fromList(utf8.encode(_sampleMusicXml)),
        );

        // 1. Shift+Drop on main ScoreEditor canvas appends measures instead of replacing
        final shiftResult = await tester.runAsync(
          () async {
            final r = await router.dispatch(
              scorePayload,
              'score_editor_canvas',
              modifier: StudioDropModifier.shiftAppend,
            );
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return r;
          },
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(shiftResult!.success, isTrue);
        expect(viewModel.activePackage.title, equals('Obra Base'));
        expect(viewModel.activePackage.totalMeasures, equals(4));

        // 2. Drop on dedicated scoreEditorAppend zone also appends measures
        final appendZoneResult = await tester.runAsync(
          () async {
            final r = await router.dispatch(scorePayload, 'score_editor_append');
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return r;
          },
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(appendZoneResult!.success, isTrue);
        expect(viewModel.activePackage.totalMeasures, equals(6));
      },
    );

    testWidgets(
      'ScoreEditor normal drop on canvas replaces active score',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.runAsync(() async {
          viewModel.createWorkspaceScore(
            title: 'Obra Base',
            bpm: 110,
            timeSignature: TimeSignature.commonTime44,
            initialMeasures: 2,
          );
          await Future<void>.delayed(const Duration(milliseconds: 30));
        });

        await tester.pumpWidget(
          wrapWithStudio(child: const ScoreEditorModal()),
        );
        await tester.pump(const Duration(milliseconds: 50));

        final scorePayload = StudioDragPayload(
          id: 'xml-replace-1',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Estudio Drop MusicXML',
          extension: 'musicxml',
          bytes: Uint8List.fromList(utf8.encode(_sampleMusicXml)),
        );

        final replaceResult = await tester.runAsync(
          () => router.dispatch(scorePayload, 'score_editor_canvas'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(replaceResult!.success, isTrue);
        expect(
          viewModel.activePackage.title,
          contains('Estudio Drop MusicXML'),
        );
        expect(viewModel.activePackage.totalMeasures, equals(2));
      },
    );
  });
}
