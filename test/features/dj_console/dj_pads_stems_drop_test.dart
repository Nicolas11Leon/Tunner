import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/presentation/controllers/dj_vm_track_loader_controller.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/application/studio_drop_undo_stack.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_action.dart';
import 'package:tunner/features/dj_console/domain/dj_sampler_bank_entity.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_studio_workstation_view.dart';
import 'package:tunner/features/instrument/domain/procedural_instrument_synthesizer.dart';

Uint8List _buildOneShotWav({int sampleCount = 1024}) {
  final samples = Float32List(sampleCount);
  for (var i = 0; i < sampleCount; i++) {
    samples[i] = (i % 32 < 16) ? 0.35 : -0.35;
  }
  return ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
    samples,
    sampleRate: 44100,
  );
}

Future<void> _pumpModularWorkstation(
  WidgetTester tester, {
  required DjConsoleViewModel viewModel,
  required StudioPatchbayRoutingService patchbay,
  required StudioDragDropRouter router,
  required StudioDragSessionController sessionController,
  required StudioDropUndoStack undoStack,
}) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final themeController = StudioThemeController(
    initialTokens: StudioDesignTokens.studioOledMonochrome,
  );
  addTearDown(themeController.dispose);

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
            initialViewMode: 'modular',
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('DND-US-4.2 (#515) Hot Cue Pads, Sampler, Patchbay & Stems Drops', () {
    late DjConsoleViewModel viewModel;
    late StudioPatchbayRoutingService patchbay;
    late StudioDragDropRouter router;
    late StudioDragSessionController sessionController;
    late StudioDropUndoStack undoStack;

    setUp(() {
      DjVmTrackLoaderController.runAnalysisInIsolate = false;
      viewModel = DjConsoleViewModel();
      patchbay = StudioPatchbayRoutingService();
      router = StudioDragDropRouter();
      sessionController = StudioDragSessionController(router: router);
      undoStack = StudioDropUndoStack();
    });

    tearDown(() {
      sessionController.dispose();
      undoStack.dispose();
      viewModel.dispose();
    });

    testWidgets(
      'Hot Cue pad drop assigns sample buffer, sets hot cue, and supports Alt loop + Undo',
      (tester) async {
        await _pumpModularWorkstation(
          tester,
          viewModel: viewModel,
          patchbay: patchbay,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
        );

        expect(find.byKey(const Key('dj_hot_cue_drop_a_0')), findsOneWidget);

        final samplePayload = StudioDragPayload(
          id: 'sample-cue-1',
          kind: StudioDragPayloadKind.mediaClip,
          title: 'KickDrop.wav',
          extension: 'wav',
          bytes: _buildOneShotWav(),
        );

        final res = await router.dispatch(
          samplePayload,
          'dj_hot_cue_a_0',
          modifier: StudioDropModifier.altSecondary,
        );
        await tester.pump();

        expect(res.success, isTrue);
        expect(viewModel.lastSamplerBuffer, isNotNull);
        expect(viewModel.deckA.hotCues.isNotEmpty, isTrue);
        expect(viewModel.deckA.isLoopActive, isTrue);

        await undoStack.undo();
        await tester.pump(const Duration(milliseconds: 200));
        expect(viewModel.deckA.isLoopActive, isFalse);
      },
    );

    testWidgets('Sampler pad drop loads PCM sample buffer and triggers pad', (
      tester,
    ) async {
      await _pumpModularWorkstation(
        tester,
        viewModel: viewModel,
        patchbay: patchbay,
        router: router,
        sessionController: sessionController,
        undoStack: undoStack,
      );

      final targetPad = DjSamplerPadType.stadiumImpact;
      expect(
        find.byKey(Key('dj_sampler_pad_drop_${targetPad.name}')),
        findsOneWidget,
      );

      final wavPayload = StudioDragPayload(
        id: 'sampler-drop-1',
        kind: StudioDragPayloadKind.audioFile,
        title: 'AirHornCustom.wav',
        extension: 'wav',
        bytes: _buildOneShotWav(sampleCount: 512),
      );

      final res = await router.dispatch(
        wavPayload,
        'dj_sampler_pad_${targetPad.name}',
      );
      await tester.pump();

      expect(res.success, isTrue);
      expect(viewModel.lastSamplerBuffer, isNotNull);
      expect(viewModel.lastSamplerBuffer!.length, 512);
    });

    testWidgets(
      'Patchbay channel drop routes audio to CH A and inserts rackTool FX into CH B',
      (tester) async {
        await _pumpModularWorkstation(
          tester,
          viewModel: viewModel,
          patchbay: patchbay,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
        );

        expect(
          find.byKey(const Key('dj_patchbay_drop_canal_a')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('dj_patchbay_drop_canal_b')),
          findsOneWidget,
        );

        final audioPayload = StudioDragPayload(
          id: 'patchbay-audio-a',
          kind: StudioDragPayloadKind.audioFile,
          title: 'GrooveChannelA.wav',
          extension: 'wav',
          bpm: 125.0,
        );

        final resAudio = await router.dispatch(
          audioPayload,
          'dj_patchbay_canal_a',
        );
        await tester.pump();
        expect(resAudio.success, isTrue);
        expect(viewModel.deckA.trackTitle, 'GrooveChannelA.wav');

        final fxPayload = StudioDragPayload(
          id: 'rack-reverb-b',
          kind: StudioDragPayloadKind.rackTool,
          title: 'Schroeder Reverb',
          toolId: 'reverb_schroeder',
        );

        final resFx = await router.dispatch(fxPayload, 'dj_patchbay_canal_b');
        await tester.pump();
        expect(resFx.success, isTrue);
        expect(viewModel.fxB.reverbSend, closeTo(0.45, 0.01));

        await undoStack.undo();
        await tester.pump(const Duration(milliseconds: 200));
        expect(viewModel.fxB.reverbSend, closeTo(0.0, 0.01));
      },
    );

    testWidgets(
      'Stems Splitter drop loads track and separates stems (full & instrumental with Alt)',
      (tester) async {
        await _pumpModularWorkstation(
          tester,
          viewModel: viewModel,
          patchbay: patchbay,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
        );

        expect(
          find.byKey(const Key('dj_stems_splitter_drop_a')),
          findsOneWidget,
        );

        final stemsPayload = StudioDragPayload(
          id: 'stems-track-a',
          kind: StudioDragPayloadKind.audioFile,
          title: 'VocalHouse.wav',
          extension: 'wav',
          bpm: 124.0,
        );

        final resInstrumental = await router.dispatch(
          stemsPayload,
          'dj_stems_splitter_a',
          modifier: StudioDropModifier.altSecondary,
        );
        await tester.pump();

        expect(resInstrumental.success, isTrue);
        expect(viewModel.deckA.trackTitle, 'VocalHouse.wav');
        expect(viewModel.deckA.stems.isVocalMuted, isTrue);
        expect(viewModel.deckA.stems.isDrumsMuted, isFalse);
        expect(viewModel.deckA.stems.isBassMuted, isFalse);
      },
    );

    testWidgets(
      'Sampler pad drop rejects unreadable WAV and preserves existing pad sample (TF-DJ07)',
      (tester) async {
        await _pumpModularWorkstation(
          tester,
          viewModel: viewModel,
          patchbay: patchbay,
          router: router,
          sessionController: sessionController,
          undoStack: undoStack,
        );

        final targetPad = DjSamplerPadType.values.first;
        final originalSample = Float32List.fromList([0.25, -0.25, 0.5, -0.5]);
        viewModel.triggerSamplerBuffer(originalSample, pad: targetPad);

        final corruptPayload = StudioDragPayload(
          id: 'corrupt-wav',
          kind: StudioDragPayloadKind.audioFile,
          title: 'corrupt.wav',
          extension: 'wav',
          bytes: Uint8List.fromList([0, 1, 2, 3, 4]),
        );

        final corruptResult = await router.dispatch(
          corruptPayload,
          'dj_sampler_pad_${targetPad.name}',
        );
        await tester.pump();

        expect(corruptResult.success, isFalse);
        expect(viewModel.lastSamplerBuffer, orderedEquals(originalSample));

        final effectPayload = StudioDragPayload(
          id: 'pad-fx-riser',
          kind: StudioDragPayloadKind.mediaClip,
          title: 'Transition SFX',
        );
        final fxResult = await router.dispatch(
          effectPayload,
          'dj_sampler_pad_${targetPad.name}',
        );
        await tester.pump();
        expect(fxResult.success, isTrue);
      },
    );
  });
}
