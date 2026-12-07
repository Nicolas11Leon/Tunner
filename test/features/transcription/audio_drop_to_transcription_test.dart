import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/features/song_library/presentation/song_decomposer_modal.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/universal_importer/presentation/score_import_tab_view.dart';
import 'package:tunner/features/workspaces/presentation/composition_notation_workspace_view.dart';

/// Genera un buffer WAV 16-bit PCM mono sintetico con una onda senoidal estable (A4 = 440 Hz).
Uint8List _buildSyntheticSineWav({
  double frequencyHz = 440.0,
  int sampleRate = 22050,
  double durationSeconds = 0.6,
}) {
  final numSamples = (sampleRate * durationSeconds).round();
  final dataSize = numSamples * 2;
  final byteData = ByteData(44 + dataSize);

  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      byteData.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  byteData.setUint32(4, 36 + dataSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  byteData.setUint32(16, 16, Endian.little);
  byteData.setUint16(20, 1, Endian.little); // PCM
  byteData.setUint16(22, 1, Endian.little); // mono
  byteData.setUint32(24, sampleRate, Endian.little);
  byteData.setUint32(28, sampleRate * 2, Endian.little);
  byteData.setUint16(32, 2, Endian.little);
  byteData.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  byteData.setUint32(40, dataSize, Endian.little);

  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    final sample = (math.sin(2.0 * math.pi * frequencyHz * t) * 20000.0)
        .round()
        .clamp(-32768, 32767);
    byteData.setInt16(44 + i * 2, sample, Endian.little);
  }
  return byteData.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-5.2 Audio Drop to Transcription / FFT Grand Staff', () {
    late StudioCompositionRoot root;
    late TunerViewModel viewModel;
    late StudioDragDropRouter router;
    late StudioDragSessionController sessionController;
    late StudioThemeController themeController;
    late Uint8List a4WavBytes;

    setUp(() async {
      root = StudioCompositionRoot.create(disablePlatformPlugins: true);
      viewModel = root.createTunerViewModel(seedDefaults: false);
      await viewModel.isInitialized;
      router = StudioDragDropRouter();
      sessionController = StudioDragSessionController(router: router);
      themeController = StudioThemeController(
        initialTokens: StudioDesignTokens.studioOledMonochrome,
      );
      a4WavBytes = _buildSyntheticSineWav(frequencyHz: 440.0);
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
      'accepts audioFile on SheetMusic tab transcription FFT zone and transcribes asynchronously',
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
          find.byKey(const Key('sheet_music_transcription_fft_drop_zone')),
          findsOneWidget,
        );
        expect(router.hasTarget('sheet_music_transcription_fft'), isTrue);
        expect(
          router.descriptorFor('sheet_music_transcription_fft')?.zone,
          StudioDropTargetZone.transcriptionFft,
        );

        final audioPayload = StudioDragPayload(
          id: 'wav-a4-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'melodia_a4.wav',
          extension: 'wav',
          bytes: a4WavBytes,
        );

        final result = await tester.runAsync(
          () => router.dispatch(audioPayload, 'sheet_music_transcription_fft'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(result, isNotNull);
        expect(result!.success, isTrue);
        expect(viewModel.activePackage.title, contains('melodia_a4'));
        expect(viewModel.activePackage.totalMeasures, greaterThanOrEqualTo(1));
      },
    );

    testWidgets(
      'accepts audioFile on SongDecomposerModal (transcriptionFft) and loads transcribed score',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          wrapWithStudio(child: SongDecomposerModal(viewModel: viewModel)),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const Key('song_decomposer_transcription_drop_zone')),
          findsOneWidget,
        );
        expect(router.hasTarget('song_decomposer_transcription_fft'), isTrue);

        final audioPayload = StudioDragPayload(
          id: 'wav-decomposer-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'solo_vocal_a4.wav',
          extension: 'wav',
          bytes: a4WavBytes,
        );

        final result = await tester.runAsync(
          () => router.dispatch(
            audioPayload,
            'song_decomposer_transcription_fft',
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(result, isNotNull);
        expect(result!.success, isTrue);
        expect(viewModel.activePackage.title, contains('solo_vocal_a4'));
      },
    );

    testWidgets(
      'accepts audioFile on standalone ScoreImportTabView (transcriptionFft)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          wrapWithStudio(child: ScoreImportTabView(viewModel: viewModel)),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const Key('score_import_transcription_drop_zone')),
          findsOneWidget,
        );
        expect(router.hasTarget('score_import_transcription_fft'), isTrue);

        final audioPayload = StudioDragPayload(
          id: 'wav-importer-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'estudio_fft.wav',
          extension: 'wav',
          bytes: a4WavBytes,
        );

        final result = await tester.runAsync(
          () => router.dispatch(audioPayload, 'score_import_transcription_fft'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(result, isNotNull);
        expect(result!.success, isTrue);
        expect(viewModel.activePackage.title, contains('estudio_fft'));
      },
    );
  });
}
