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
import 'package:tunner/features/practice_evaluator/domain/practice_report_entity.dart';
import 'package:tunner/features/practice_evaluator/presentation/practice_report_modal.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/vocal_autotune/presentation/vocal_autotune_modal.dart';

/// Genera un buffer WAV 16-bit PCM mono sintetico (A4 = 440 Hz) para pruebas vocales.
Uint8List _buildSyntheticVocalWav({
  double frequencyHz = 440.0,
  int sampleRate = 22050,
  double durationSeconds = 0.5,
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
  byteData.setUint16(20, 1, Endian.little);
  byteData.setUint16(22, 1, Endian.little);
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

PracticeReportEntity _buildInitialReport() {
  return PracticeReportEntity(
    songTitle: 'Sesión Previa',
    instrumentName: 'Voz Soprano',
    timestamp: DateTime(2026, 12, 1),
    totalNotes: 4,
    hitNotes: 3,
    pitchAccuracyPercentage: 75.0,
    averageCentsDeviation: 12.0,
    rhythmAccuracyPercentage: 80.0,
    averageTimingDeltaMs: 15.0,
    rhythmTendency: RhythmTendency.stable,
    rhythmTendencyDescription: 'Pulso estable',
    sustainAccuracyPercentage: 85.0,
    overallScore: 78.5,
    grade: PerformanceGrade.b,
    evaluations: const [],
    noteAccuracyMap: const {},
    criticalNotes: const [],
    masteredNotes: const [],
    trendAnalysisText: 'Progreso constante',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-5.3 Vocal Autotune & Practice Evaluator Drop', () {
    late StudioCompositionRoot root;
    late TunerViewModel viewModel;
    late StudioDragDropRouter router;
    late StudioDragSessionController sessionController;
    late StudioThemeController themeController;
    late Uint8List vocalWavBytes;

    setUp(() async {
      root = StudioCompositionRoot.create(disablePlatformPlugins: true);
      viewModel = root.createTunerViewModel(seedDefaults: false);
      await viewModel.isInitialized;
      router = StudioDragDropRouter();
      sessionController = StudioDragSessionController(router: router);
      themeController = StudioThemeController(
        initialTokens: StudioDesignTokens.studioOledMonochrome,
      );
      vocalWavBytes = _buildSyntheticVocalWav(frequencyHz: 440.0);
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
      'VocalAutoTuneModal accepts audioFile and mediaClip to load and process vocal takes',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          wrapWithStudio(child: const VocalAutoTuneModal()),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const Key('vocal_autotune_drop_zone')),
          findsOneWidget,
        );
        expect(router.hasTarget('vocal_autotune_modal'), isTrue);
        expect(
          router.descriptorFor('vocal_autotune_modal')?.zone,
          StudioDropTargetZone.vocalAutotune,
        );

        final initialTakeCount = viewModel.multiTrackSession.takes.length;

        // 1. Drop audioFile WAV vocal take
        final audioPayload = StudioDragPayload(
          id: 'vocal-wav-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Toma Vocal A4.wav',
          extension: 'wav',
          bytes: vocalWavBytes,
        );
        final audioResult = await tester.runAsync(
          () => router.dispatch(audioPayload, 'vocal_autotune_modal'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(audioResult, isNotNull);
        expect(audioResult!.success, isTrue);
        expect(viewModel.isAutoTuneActive, isTrue);
        expect(
          viewModel.multiTrackSession.takes.length,
          greaterThan(initialTakeCount),
        );

        // 2. Drop mediaClip take
        final countAfterAudio = viewModel.multiTrackSession.takes.length;
        final clipPayload = StudioDragPayload(
          id: 'vocal-clip-2',
          kind: StudioDragPayloadKind.mediaClip,
          title: 'Clip Coro Bridge',
          extension: 'wav',
          bytes: vocalWavBytes,
        );
        final clipResult = await tester.runAsync(
          () => router.dispatch(clipPayload, 'vocal_autotune_modal'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(clipResult, isNotNull);
        expect(clipResult!.success, isTrue);
        expect(
          viewModel.multiTrackSession.takes.length,
          greaterThan(countAfterAudio),
        );
      },
    );

    testWidgets(
      'PracticeReportModal accepts audioFile and mediaClip and evaluates dropped vocal takes',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          wrapWithStudio(
            child: PracticeReportModal(
              report: _buildInitialReport(),
              palette: viewModel.currentPalette,
              onRetry: () {},
              onClose: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const Key('practice_evaluator_drop_zone')),
          findsOneWidget,
        );
        expect(router.hasTarget('practice_evaluator_modal'), isTrue);
        expect(
          router.descriptorFor('practice_evaluator_modal')?.zone,
          StudioDropTargetZone.practiceEvaluator,
        );
        expect(find.text('Sesión Previa'), findsOneWidget);

        // 1. Drop audioFile WAV take for evaluation
        final audioPayload = StudioDragPayload(
          id: 'eval-wav-1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Evaluación Vocal A4',
          extension: 'wav',
          bytes: vocalWavBytes,
        );
        final audioResult = await tester.runAsync(
          () => router.dispatch(audioPayload, 'practice_evaluator_modal'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(audioResult, isNotNull);
        expect(audioResult!.success, isTrue);
        expect(viewModel.lastReport, isNotNull);
        expect(viewModel.lastReport!.songTitle, equals('Evaluación Vocal A4'));
        expect(find.text('Evaluación Vocal A4'), findsOneWidget);

        // 2. Drop mediaClip take for evaluation
        final clipPayload = StudioDragPayload(
          id: 'eval-clip-2',
          kind: StudioDragPayloadKind.mediaClip,
          title: 'Clip Práctica Estribillo',
          extension: 'wav',
          bytes: vocalWavBytes,
        );
        final clipResult = await tester.runAsync(
          () => router.dispatch(clipPayload, 'practice_evaluator_modal'),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(clipResult, isNotNull);
        expect(clipResult!.success, isTrue);
        expect(
          viewModel.lastReport!.songTitle,
          equals('Clip Práctica Estribillo'),
        );
        expect(find.text('Clip Práctica Estribillo'), findsOneWidget);
      },
    );
  });
}
