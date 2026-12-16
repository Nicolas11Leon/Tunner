import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_track_loader_controller.dart';
import 'package:tunner/features/dj_console/presentation/widgets/dj_deck_payload_loader.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_undo_stack.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_studio_workstation_view.dart';
import 'package:tunner/features/instrument/domain/procedural_instrument_synthesizer.dart';

Uint8List _buildTestWavBytes({int sampleCount = 2048}) {
  final samples = Float32List(sampleCount);
  for (var i = 0; i < sampleCount; i++) {
    samples[i] = (i % 64 < 32) ? 0.25 : -0.25;
  }
  return ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
    samples,
    sampleRate: 44100,
  );
}

class _PathBytesGateway
    implements IPlatformFileGateway, IStudioFileBytesReader {
  _PathBytesGateway(this.bytes);

  final Uint8List? bytes;
  final List<String> requestedPaths = [];

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async => null;

  @override
  Future<String> getDocumentsDirectoryPath() async => '';

  @override
  Future<String> getTemporaryDirectoryPath() async => '';

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '';

  @override
  Future<Uint8List?> readFileBytes(String filePath) async {
    requestedPaths.add(filePath);
    return bytes;
  }
}

Future<void> _pumpWorkstation(
  WidgetTester tester, {
  required DjConsoleViewModel viewModel,
  required StudioDragDropRouter router,
  required StudioDragSessionController sessionController,
  required StudioDropUndoStack undoStack,
  String initialViewMode = 'modular',
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final themeController = StudioThemeController(
    initialTokens: StudioDesignTokens.studioOledMonochrome,
  );
  addTearDown(themeController.dispose);

  final patchbay = StudioPatchbayRoutingService();

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<StudioDragDropRouter>.value(value: router),
        Provider<StudioDragSessionController>.value(value: sessionController),
        Provider<StudioDropUndoStack>.value(value: undoStack),
      ],
      child: MaterialApp(
        home: StudioThemeScope(
          controller: themeController,
          child: DjStudioWorkstationView(
            viewModel: viewModel,
            patchbayService: patchbay,
            initialViewMode: initialViewMode,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('DND-US-4.1 (#514) DJ Deck A & Deck B Drop Zones across all 4 modes', () {
    late DjConsoleViewModel viewModel;
    late StudioDragDropRouter router;
    late StudioDragSessionController sessionController;
    late StudioDropUndoStack undoStack;

    setUp(() {
      DjVmTrackLoaderController.runAnalysisInIsolate = false;
      viewModel = DjConsoleViewModel();
      router = StudioDragDropRouter();
      sessionController = StudioDragSessionController(router: router);
      undoStack = StudioDropUndoStack();
    });

    tearDown(() {
      sessionController.dispose();
      undoStack.dispose();
      viewModel.dispose();
    });

    test(
      'drop de ruta externa lee por gateway y falla cerrado si no hay bytes',
      () async {
        final path = '/outside/audio/drop.wav';
        final gateway = _PathBytesGateway(_buildTestWavBytes());
        final vm = DjConsoleViewModel(fileGateway: gateway);
        addTearDown(vm.dispose);

        await loadPayloadIntoDjDeck(
          vm,
          'A',
          StudioDragPayload(
            id: 'path-only-audio',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Drop.wav',
            filePath: path,
            extension: 'wav',
          ),
        );

        expect(gateway.requestedPaths, [path]);
        expect(vm.deckSamplesA, isNotEmpty);

        final missingGateway = _PathBytesGateway(null);
        final missingVm = DjConsoleViewModel(fileGateway: missingGateway);
        addTearDown(missingVm.dispose);
        await loadPayloadIntoDjDeck(
          missingVm,
          'A',
          StudioDragPayload(
            id: 'missing-path-audio',
            kind: StudioDragPayloadKind.audioFile,
            title: 'Missing.wav',
            filePath: path,
            extension: 'wav',
          ),
        );

        expect(missingGateway.requestedPaths, [path]);
        expect(missingVm.deckSamplesA, isNull);
      },
    );

    testWidgets(
      'Modular DAW mode: drops audioFile on Deck A and alexandriaSong on Deck B',
      (tester) async {
        await _pumpWorkstation(
          tester,
          viewModel: viewModel,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
          initialViewMode: 'modular',
        );

        expect(find.byKey(const Key('dj_deck_a_drop_zone')), findsOneWidget);
        expect(find.byKey(const Key('dj_deck_b_drop_zone')), findsOneWidget);

        final wavPayload = StudioDragPayload(
          id: 'wav-deck-a',
          kind: StudioDragPayloadKind.audioFile,
          title: 'ClubBassline.wav',
          subtitle: 'DJ Tester',
          extension: 'wav',
          bytes: _buildTestWavBytes(),
        );

        final resA = await router.dispatch(wavPayload, 'dj_deck_a');
        await tester.pumpAndSettle();
        expect(resA.success, isTrue);
        expect(viewModel.deckA.trackTitle, 'ClubBassline.wav');
        expect(viewModel.deckA.isPlaying, isFalse);

        final songPayload = StudioDragPayload(
          id: 'alex-deck-b',
          kind: StudioDragPayloadKind.alexandriaSong,
          title: 'Para Elisa',
          metadata: const <String, Object?>{'songQuery': 'elisa'},
        );

        final resB = await router.dispatch(songPayload, 'dj_deck_b');
        await tester.pumpAndSettle();
        expect(resB.success, isTrue);
        expect(viewModel.deckB.trackTitle.toLowerCase(), contains('elisa'));
      },
    );

    testWidgets(
      'Split Hibrido mode: exposes Deck A & Deck B drop zones and synthesizes scoreFile',
      (tester) async {
        await _pumpWorkstation(
          tester,
          viewModel: viewModel,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
          initialViewMode: 'split',
        );

        expect(find.byKey(const Key('dj_deck_a_drop_zone')), findsOneWidget);
        expect(find.byKey(const Key('dj_deck_b_drop_zone')), findsOneWidget);

        final scorePayload = StudioDragPayload(
          id: 'score-1',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Etude Groove.musicxml',
          extension: 'musicxml',
          bpm: 126.0,
        );

        final res = await router.dispatch(scorePayload, 'dj_deck_a');
        await tester.pumpAndSettle();
        expect(res.success, isTrue);
        expect(viewModel.deckA.trackTitle, 'Etude Groove.musicxml');
      },
    );

    testWidgets(
      'Consola Hardware mode: exposes Deck A & Deck B drop zones and loads mediaClip',
      (tester) async {
        await _pumpWorkstation(
          tester,
          viewModel: viewModel,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
          initialViewMode: 'hardware',
        );

        expect(find.byKey(const Key('dj_deck_a_drop_zone')), findsOneWidget);
        expect(find.byKey(const Key('dj_deck_b_drop_zone')), findsOneWidget);

        final clipPayload = StudioDragPayload(
          id: 'clip-hw-b',
          kind: StudioDragPayloadKind.mediaClip,
          title: 'SynthLeadClip.wav',
          extension: 'wav',
          bpm: 130.0,
        );

        final res = await router.dispatch(clipPayload, 'dj_deck_b');
        await tester.pumpAndSettle();
        expect(res.success, isTrue);
        expect(viewModel.deckB.trackTitle, 'SynthLeadClip.wav');
        expect(viewModel.deckB.bpm, closeTo(130.0, 0.01));
      },
    );

    testWidgets(
      'Docking DAW mode: exposes Deck A & Deck B drop zones and loads audioFile',
      (tester) async {
        await _pumpWorkstation(
          tester,
          viewModel: viewModel,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
          initialViewMode: 'docking',
        );

        expect(find.byKey(const Key('dj_deck_a_drop_zone')), findsOneWidget);
        expect(find.byKey(const Key('dj_deck_b_drop_zone')), findsOneWidget);

        final audioPayload = StudioDragPayload(
          id: 'dock-audio-a',
          kind: StudioDragPayloadKind.audioFile,
          title: 'DockTrack.wav',
          extension: 'wav',
          bpm: 122.0,
        );

        final res = await router.dispatch(audioPayload, 'dj_deck_a');
        await tester.pumpAndSettle();
        expect(res.success, isTrue);
        expect(viewModel.deckA.trackTitle, 'DockTrack.wav');
      },
    );

    testWidgets(
      'Alt modifier starts playback immediately and StudioDropUndoStack restores previous deck state',
      (tester) async {
        viewModel.loadTrackSimple(
          'A',
          title: 'Original Track',
          bpm: 118.0,
          camelotKey: '5A',
        );

        await _pumpWorkstation(
          tester,
          viewModel: viewModel,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
          initialViewMode: 'modular',
        );

        final newTrack = StudioDragPayload(
          id: 'alt-play-track',
          kind: StudioDragPayloadKind.audioFile,
          title: 'InstantDrop.wav',
          extension: 'wav',
          bpm: 128.0,
        );

        final res = await router.dispatch(
          newTrack,
          'dj_deck_a',
          modifier: StudioDropModifier.altSecondary,
        );
        await tester.pump();

        expect(res.success, isTrue);
        expect(viewModel.deckA.trackTitle, 'InstantDrop.wav');
        expect(viewModel.deckA.isPlaying, isTrue);
        expect(undoStack.canUndo, isTrue);

        await undoStack.undo();
        await tester.pump();

        expect(viewModel.deckA.trackTitle, 'Original Track');
        expect(viewModel.deckA.bpm, closeTo(118.0, 0.01));
        expect(viewModel.deckA.isPlaying, isFalse);

        viewModel.stopAll();
        await tester.pump();
      },
    );

    testWidgets(
      'Dropping a new song onto a playing deck replaces audio samples and resumes playback',
      (tester) async {
        await _pumpWorkstation(
          tester,
          viewModel: viewModel,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
          initialViewMode: 'modular',
        );

        final firstPayload = StudioDragPayload(
          id: 'playing-first',
          kind: StudioDragPayloadKind.audioFile,
          title: 'FirstSong.wav',
          extension: 'wav',
          bpm: 120.0,
          bytes: _buildTestWavBytes(),
        );
        final res1 = await router.dispatch(
          firstPayload,
          'dj_deck_a',
          modifier: StudioDropModifier.altSecondary,
        );
        await tester.pump();
        expect(res1.success, isTrue);
        expect(viewModel.deckA.isPlaying, isTrue);
        final firstWaveformRef = viewModel.waveformA;

        final secondPayload = StudioDragPayload(
          id: 'playing-second',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'SecondSong.musicxml',
          extension: 'musicxml',
          bpm: 134.0,
        );
        final res2 = await router.dispatch(secondPayload, 'dj_deck_a');
        await tester.pump();
        expect(res2.success, isTrue);
        expect(viewModel.deckA.trackTitle, 'SecondSong.musicxml');
        expect(viewModel.deckA.bpm, closeTo(134.0, 0.01));
        expect(viewModel.deckA.isPlaying, isTrue);
        expect(identical(viewModel.waveformA, firstWaveformRef), isFalse);
        expect(viewModel.waveformA.isNotEmpty, isTrue);

        viewModel.stopAll();
        await tester.pump();
      },
    );

    testWidgets(
      'Dropping alexandriaSong with presetId loads matching preset instead of curated.first',
      (tester) async {
        await _pumpWorkstation(
          tester,
          viewModel: viewModel,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
          initialViewMode: 'modular',
        );

        final presetPayload = StudioDragPayload(
          id: 'alex-preset-drop',
          kind: StudioDragPayloadKind.alexandriaSong,
          title: 'Midnight Jazz Fusion',
          metadata: const <String, Object?>{'presetId': 'jazz_fusion'},
          bpm: 112.0,
        );

        final res = await router.dispatch(presetPayload, 'dj_deck_b');
        await tester.pump();

        expect(res.success, isTrue);
        expect(viewModel.deckB.trackTitle, 'Midnight Jazz Fusion');
        expect(viewModel.deckB.bpm, closeTo(112.0, 0.01));
        expect(viewModel.waveformB.isNotEmpty, isTrue);
      },
    );
  });
}
