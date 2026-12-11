import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import 'package:tunner/features/guided_lessons/presentation/guided_lessons_modal.dart';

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
  double? lastPlayedToneFrequency;
  int playToneCount = 0;

  @override
  Future<void> playMetronomeClick({
    required bool isDownbeat,
    double volume = 1.0,
  }) async {}

  @override
  Future<void> startDiapasonTone(
    double frequency, {
    double volume = 0.8,
  }) async {
    lastPlayedToneFrequency = frequency;
    playToneCount++;
  }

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
  }) async {
    lastPlayedToneFrequency = frequency;
    playToneCount++;
  }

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

void main() {
  testWidgets('sesión guiada: catálogo, tono, evaluación y resultado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final pitch = _FakePitchService();
    final synth = _FakeSynthesizerService();
    final viewModel = TunerViewModel(
      pitchService: pitch,
      metronomeService: _FakeMetroService(),
      audioSynthesizerService: synth,
    );
    addTearDown(viewModel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: const GuidedLessonsModal(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Iniciación: Las Tres Notas Maestras'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('start_lesson_lesson_01_master_notes')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final lesson = viewModel.activeLessonProgress!.lesson;
    final first = lesson.steps.first;
    await tester.ensureVisible(
      find.byKey(const Key('lesson_reference_tone_btn')),
    );
    await tester.tap(find.byKey(const Key('lesson_reference_tone_btn')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(synth.playToneCount, 1);
    expect(
      synth.lastPlayedToneFrequency,
      closeTo(first.targetFrequencyHz, 0.1),
    );

    pitch.onPitchDetected?.call(first.targetFrequencyHz * 1.2);
    await tester.pump(const Duration(milliseconds: 60));
    expect(viewModel.activeLessonProgress!.currentStepIndex, 0);
    expect(viewModel.activeLessonProgress!.sustainedSeconds, 0);

    for (var index = 0; index < lesson.steps.length; index++) {
      final target = lesson.steps[index].targetFrequencyHz;
      for (
        var frame = 0;
        frame < 320 &&
            !viewModel.activeLessonProgress!.isLessonComplete &&
            viewModel.activeLessonProgress!.currentStepIndex == index;
        frame++
      ) {
        pitch.onPitchDetected?.call(target);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(viewModel.activeLessonProgress!.successfulNotesCount, index + 1);
    }
    final report = viewModel.activeLessonProgress!;
    expect(report.isLessonComplete, isTrue);
    expect(report.totalAccumulatedAccuracy, greaterThan(0));
    expect(report.totalAccumulatedAccuracy, lessThan(1));
    await tester.ensureVisible(find.text('Lección Completada con Éxito'));
    expect(find.text('Lección Completada con Éxito'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
  });
}
