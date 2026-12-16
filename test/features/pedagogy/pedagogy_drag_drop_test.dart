import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_drop_router.dart';
import 'package:tunner/core/drag_drop/application/studio_drag_session_controller.dart';
import 'package:tunner/core/drag_drop/domain/studio_drag_payload.dart';
import 'package:tunner/core/drag_drop/domain/studio_drop_target_descriptor.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import 'package:tunner/features/ear_training/presentation/blind_ear_trainer_modal.dart';
import 'package:tunner/features/exercise_generator/presentation/exercise_generator_modal.dart';
import 'package:tunner/features/guided_lessons/presentation/guided_lessons_modal.dart';
import 'package:tunner/features/harmonic_tutor/domain/harmonic_role_entity.dart';
import 'package:tunner/features/harmonic_tutor/presentation/harmonic_tutor_modal.dart';
import 'package:tunner/features/harmonic_tutor/presentation/harmonic_tutor_view_model.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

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

class _FakeSynthesizerService implements IAudioSynthesizerService {
  @override
  Future<void> playMetronomeClick({
    required bool isDownbeat,
    double volume = 1.0,
  }) async {}

  @override
  Future<void> startDiapasonTone(
    double frequency, {
    double volume = 0.8,
  }) async {}

  @override
  Future<void> stopDiapasonTone() async {}

  @override
  bool get isDiapasonPlaying => false;

  @override
  double get activeDiapasonFrequency => 0.0;

  @override
  Future<void> playNoteTone({
    required double frequency,
    required Duration duration,
    double volume = 0.8,
  }) async {}

  @override
  Future<void> playPcmWav(Uint8List wavBytes, {double volume = 0.8}) async {}

  @override
  Future<void> startDroneLoop(
    Uint8List wavBytes, {
    double volume = 0.7,
  }) async {}

  @override
  Future<void> stopDroneLoop() async {}

  @override
  bool get isDroneLoopPlaying => false;

  @override
  void dispose() {}
}

TunerViewModel _createViewModel() {
  return TunerViewModel(
    pitchService: _FakePitchService(),
    metronomeService: _FakeMetroService(),
    audioSynthesizerService: _FakeSynthesizerService(),
  );
}

Widget _wrapWithStudioProviders({
  required Widget child,
  required StudioDragDropRouter router,
  required StudioDragSessionController sessionController,
  TunerViewModel? viewModel,
}) {
  final themeController = StudioThemeController(
    initialTokens: StudioDesignTokens.studioOledMonochrome,
  );
  return MultiProvider(
    providers: [
      Provider<StudioDragDropRouter>.value(value: router),
      Provider<StudioDragSessionController>.value(value: sessionController),
      if (viewModel != null)
        ChangeNotifierProvider<TunerViewModel>.value(value: viewModel),
    ],
    child: MaterialApp(
      home: StudioThemeScope(
        controller: themeController,
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DND-US-7.1 Pedagogy Suite Drag & Drop Tests', () {
    testWidgets(
      'GuidedLessonsModal accepts scoreFile and alexandriaSong to start step-by-step lesson',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        final vm = _createViewModel();
        addTearDown(() {
          sessionController.dispose();
          vm.dispose();
        });

        await tester.pumpWidget(
          _wrapWithStudioProviders(
            router: router,
            sessionController: sessionController,
            viewModel: vm,
            child: const GuidedLessonsModal(),
          ),
        );
        await tester.pump();

        expect(router.hasTarget(GuidedLessonsModal.dropTargetId), isTrue);
        expect(
          router.descriptorFor(GuidedLessonsModal.dropTargetId)?.zone,
          StudioDropTargetZone.guidedLessons,
        );

        final scorePayload = StudioDragPayload(
          id: 'score_sonata_g',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Sonata en Sol Mayor',
          filePath: '/scores/sonata_g.musicxml',
          musicalKey: 'G',
          bpm: 92,
          metadata: const <String, Object?>{
            'notes': <String>['G3', 'B3', 'D4', 'G4'],
          },
        );

        final result = await router.dispatch(
          scorePayload,
          GuidedLessonsModal.dropTargetId,
        );
        await tester.pump();

        expect(result.success, isTrue);
        expect(vm.hasActiveGuidedLesson, isTrue);
        expect(vm.activeLessonProgress?.lesson.title, 'Sonata en Sol Mayor');
        expect(vm.activeLessonProgress?.lesson.totalSteps, 4);
        expect(find.text('Sonata en Sol Mayor'), findsOneWidget);

        final longScore = StudioDragPayload(
          id: 'long_score',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Secuencia completa',
          metadata: const <String, Object?>{
            'notes': <String>[
              'C4',
              'D4',
              'E4',
              'F4',
              'G4',
              'A4',
              'B4',
              'C5',
              'D5',
              'E5',
            ],
          },
        );
        final longResult = await router.dispatch(
          longScore,
          GuidedLessonsModal.dropTargetId,
        );
        expect(longResult.success, isTrue);
        expect(
          vm.activeLessonProgress!.lesson.steps.map(
            (step) => step.targetNoteName,
          ),
          orderedEquals([
            'C4',
            'D4',
            'E4',
            'F4',
            'G4',
            'A4',
            'B4',
            'C5',
            'D5',
            'E5',
          ]),
        );
        for (final notes in [
          null,
          <String>[],
          <String>['C4', 'invalid'],
        ]) {
          final badScore = StudioDragPayload(
            id: 'invalid_score',
            kind: StudioDragPayloadKind.scoreFile,
            title: 'Partitura no disponible',
            filePath: '/score.musicxml',
            metadata: <String, Object?>{'notes': notes},
          );
          final rejected = await router.dispatch(
            badScore,
            GuidedLessonsModal.dropTargetId,
          );
          expect(rejected.success, isFalse);
          expect(vm.activeLessonProgress!.lesson.title, 'Secuencia completa');
        }

        // Incompatible payload (DJ blueprint) is rejected
        final incompatible = StudioDragPayload(
          id: 'bp_1',
          kind: StudioDragPayloadKind.djBlueprint,
          title: 'Club 4-Deck Blueprint',
        );
        final rejected = await router.dispatch(
          incompatible,
          GuidedLessonsModal.dropTargetId,
        );
        expect(rejected.success, isFalse);
      },
    );

    testWidgets(
      'HarmonicTutorModal accepts scoreFile and configures root, chord quality, and reference banner',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        final tutorVm = HarmonicTutorViewModel();
        addTearDown(() {
          sessionController.dispose();
          tutorVm.dispose();
        });

        await tester.pumpWidget(
          _wrapWithStudioProviders(
            router: router,
            sessionController: sessionController,
            child: HarmonicTutorModal(viewModel: tutorVm),
          ),
        );
        await tester.pump();

        expect(router.hasTarget(HarmonicTutorModal.dropTargetId), isTrue);
        expect(
          router.descriptorFor(HarmonicTutorModal.dropTargetId)?.zone,
          StudioDropTargetZone.harmonicTutor,
        );

        final songPayload = StudioDragPayload(
          id: 'alex_nocturne_am',
          kind: StudioDragPayloadKind.alexandriaSong,
          title: 'Nocturno en La Menor',
          musicalKey: 'Am',
          metadata: const <String, Object?>{
            'progression': <String>['Am', 'Dm', 'E7', 'Am'],
          },
        );

        final result = await router.dispatch(
          songPayload,
          HarmonicTutorModal.dropTargetId,
        );
        await tester.pump();

        expect(result.success, isTrue);
        expect(tutorVm.session.rootNoteName, 'La (A3)');
        expect(tutorVm.session.rootFrequency, closeTo(220.0, 0.5));
        expect(tutorVm.session.chordType, HarmonicChordType.minorTriad);
        expect(
          find.byKey(const Key('harmonic_tutor_dropped_work_banner')),
          findsOneWidget,
        );
        expect(find.textContaining('Nocturno en La Menor'), findsOneWidget);
      },
    );

    testWidgets(
      'BlindEarTrainerModal accepts scoreFile and audioFile to schedule Ebbinghaus intervals',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        final vm = _createViewModel();
        addTearDown(() {
          sessionController.dispose();
          vm.dispose();
        });

        await tester.pumpWidget(
          _wrapWithStudioProviders(
            router: router,
            sessionController: sessionController,
            viewModel: vm,
            child: BlindEarTrainerModal(viewModel: vm),
          ),
        );
        await tester.pump();

        expect(router.hasTarget(BlindEarTrainerModal.dropTargetId), isTrue);
        expect(
          router.descriptorFor(BlindEarTrainerModal.dropTargetId)?.zone,
          StudioDropTargetZone.earTraining,
        );

        final scorePayload = StudioDragPayload(
          id: 'score_intervals_1',
          kind: StudioDragPayloadKind.scoreFile,
          title: 'Estudio de Cuartas y Quintas',
          musicalKey: 'Dm',
          metadata: const <String, Object?>{
            'intervals': <int>[3, 5, 7],
          },
        );

        final result = await router.dispatch(
          scorePayload,
          BlindEarTrainerModal.dropTargetId,
        );
        await tester.pump();

        expect(result.success, isTrue);
        expect(
          find.byKey(const Key('ear_training_dropped_work_banner')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Estudio de Cuartas y Quintas'),
          findsOneWidget,
        );
        expect(vm.ebbinghausEngine.getDueItems(), isNotEmpty);

        // Also supports audioFile drop
        final audioPayload = StudioDragPayload(
          id: 'audio_ref_1',
          kind: StudioDragPayloadKind.audioFile,
          title: 'Dictado Melodico.wav',
          filePath: '/audio/dictado.wav',
          musicalKey: 'G',
        );
        final audioResult = await router.dispatch(
          audioPayload,
          BlindEarTrainerModal.dropTargetId,
        );
        await tester.pump(const Duration(milliseconds: 1500));

        expect(audioResult.success, isTrue);
        expect(find.textContaining('Dictado Melodico.wav'), findsOneWidget);
      },
    );

    testWidgets(
      'ExerciseGeneratorModal accepts alexandriaSong to configure key, BPM, and load generated study',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final router = StudioDragDropRouter();
        final sessionController = StudioDragSessionController(router: router);
        final vm = _createViewModel();
        addTearDown(() {
          sessionController.dispose();
          vm.dispose();
        });

        await tester.pumpWidget(
          _wrapWithStudioProviders(
            router: router,
            sessionController: sessionController,
            viewModel: vm,
            child: const ExerciseGeneratorModal(),
          ),
        );
        await tester.pump();

        expect(router.hasTarget(ExerciseGeneratorModal.dropTargetId), isTrue);
        expect(
          router.descriptorFor(ExerciseGeneratorModal.dropTargetId)?.zone,
          StudioDropTargetZone.exerciseGenerator,
        );

        final songPayload = StudioDragPayload(
          id: 'alex_estudio_am',
          kind: StudioDragPayloadKind.alexandriaSong,
          title: 'Estudio Tecnico en La Menor',
          musicalKey: 'Am',
          bpm: 112,
        );

        final result = await router.dispatch(
          songPayload,
          ExerciseGeneratorModal.dropTargetId,
        );
        await tester.pump();

        expect(result.success, isTrue);
        expect(
          find.byKey(const Key('exercise_generator_dropped_work_banner')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Estudio Tecnico en La Menor'),
          findsOneWidget,
        );
        expect(find.textContaining('112 BPM'), findsWidgets);
        expect(find.textContaining('La4'), findsWidgets);
      },
    );
  });
}
