import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import 'package:tunner/features/guided_lessons/domain/curated_guided_lessons.dart';
import 'package:tunner/features/guided_lessons/presentation/guided_lessons_modal.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _ConfigurablePitchService extends IPitchDetectorService {
  Object? startError;
  int startCount = 0;
  int stopCount = 0;

  @override
  Future<void> startRecording() async {
    startCount++;
    if (startError != null) {
      throw startError!;
    }
  }

  @override
  Future<void> stopRecording() async {
    stopCount++;
  }
}

class _NoopMetronomeService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

class _NoopSynthesizerService implements IAudioSynthesizerService {
  @override
  double get activeDiapasonFrequency => 0.0;

  @override
  bool get isDiapasonPlaying => false;

  @override
  bool get isDroneLoopPlaying => false;

  @override
  Future<void> playMetronomeClick({
    required bool isDownbeat,
    double volume = 1.0,
  }) async {}

  @override
  Future<void> playNoteTone({
    required double frequency,
    required Duration duration,
    double volume = 0.8,
  }) async {}

  @override
  Future<void> playPcmWav(Uint8List wavBytes, {double volume = 0.8}) async {}

  @override
  Future<void> startDiapasonTone(
    double frequency, {
    double volume = 0.8,
  }) async {}

  @override
  Future<void> startDroneLoop(
    Uint8List wavBytes, {
    double volume = 0.7,
  }) async {}

  @override
  Future<void> stopDiapasonTone() async {}

  @override
  Future<void> stopDroneLoop() async {}

  @override
  void dispose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UX-165 GuidedLessonsModal & Practice View Live Reactivity', () {
    late _ConfigurablePitchService pitchService;
    late TunerViewModel viewModel;

    setUp(() {
      pitchService = _ConfigurablePitchService();
      viewModel = TunerViewModel(
        pitchService: pitchService,
        metronomeService: _NoopMetronomeService(),
        audioSynthesizerService: _NoopSynthesizerService(),
      );
    });

    tearDown(() {
      viewModel.dispose();
    });

    Widget buildTestHost() {
      return MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: const GuidedLessonsModal(),
          ),
        ),
      );
    }

    testWidgets(
      'toggling mic immediately repaints header button, LED, and practice status',
      (tester) async {
        viewModel.startGuidedLesson(CuratedGuidedLessons.all.first);

        await tester.pumpWidget(buildTestHost());
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.isRecording, isFalse);
        expect(find.text('Micrófono inactivo.'), findsOneWidget);
        expect(find.byKey(const Key('lesson_toggle_mic_btn')), findsOneWidget);

        var headerIconButton = tester.widget<IconButton>(
          find.byKey(const Key('header_toggle_mic_btn')),
        );
        expect(headerIconButton.tooltip, 'Activar Micrófono');
        var headerMicIcon = headerIconButton.icon as StudioIcon;
        expect(headerMicIcon.id, StudioIconId.audioMicOff);

        var headerLed = tester.widget<StudioStatusLed>(
          find.byKey(const Key('guided_lessons_mic_status_led')),
        );
        expect(headerLed.state, StudioLedState.off);

        // Activate mic from inline practice CTA
        await tester.tap(find.byKey(const Key('lesson_toggle_mic_btn')));
        await tester.pump();

        expect(viewModel.isRecording, isTrue);
        expect(find.text('Esperando emisión sonora...'), findsOneWidget);
        expect(find.byKey(const Key('lesson_toggle_mic_btn')), findsNothing);

        headerIconButton = tester.widget<IconButton>(
          find.byKey(const Key('header_toggle_mic_btn')),
        );
        expect(headerIconButton.tooltip, 'Apagar Micrófono');
        headerMicIcon = headerIconButton.icon as StudioIcon;
        expect(headerMicIcon.id, StudioIconId.audioMicOn);

        headerLed = tester.widget<StudioStatusLed>(
          find.byKey(const Key('guided_lessons_mic_status_led')),
        );
        expect(headerLed.state, StudioLedState.success);

        // Deactivate mic from modal header button
        await tester.tap(find.byKey(const Key('header_toggle_mic_btn')));
        await tester.pump();

        expect(viewModel.isRecording, isFalse);
        expect(find.text('Micrófono inactivo.'), findsOneWidget);
        expect(find.byKey(const Key('lesson_toggle_mic_btn')), findsOneWidget);

        headerIconButton = tester.widget<IconButton>(
          find.byKey(const Key('header_toggle_mic_btn')),
        );
        expect(headerIconButton.tooltip, 'Activar Micrófono');
        headerLed = tester.widget<StudioStatusLed>(
          find.byKey(const Key('guided_lessons_mic_status_led')),
        );
        expect(headerLed.state, StudioLedState.off);
      },
    );

    testWidgets(
      'out-of-tune pitch updates immediately repaint feedback and cents gauge before lock',
      (tester) async {
        viewModel.startGuidedLesson(CuratedGuidedLessons.all.first);

        await tester.pumpWidget(buildTestHost());
        await tester.pump(const Duration(milliseconds: 50));

        // Wrong note (Fa4 = 349.2 Hz while target is Sol4 = 392.0 Hz)
        pitchService.onPitchDetected?.call(349.23);
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.activeLessonProgress!.currentStepIndex, 0);
        expect(viewModel.activeLessonProgress!.sustainedSeconds, 0.0);

        final wrongFeedback = tester.widget<Text>(
          find.byKey(const Key('lesson_live_pitch_feedback')),
        );
        expect(wrongFeedback.data, contains('349.2 Hz'));
        expect(
          find.byKey(const Key('lesson_live_cents_gauge')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('lesson_live_direction_label')),
              )
              .data,
          'Nota grave · sube hacia Sol4',
        );

        // Flat Sol4 (385.0 Hz -> ~ -31.2 cents, still outside tolerance)
        pitchService.onPitchDetected?.call(385.0);
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.activeLessonProgress!.currentStepIndex, 0);
        expect(viewModel.activeLessonProgress!.sustainedSeconds, 0.0);

        final flatFeedback = tester.widget<Text>(
          find.byKey(const Key('lesson_live_pitch_feedback')),
        );
        expect(flatFeedback.data, contains('385.0 Hz'));
        expect(flatFeedback.data, contains('-'));
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('lesson_live_direction_label')),
              )
              .data,
          'Bajo · sube afinación',
        );
        final flatAlign = tester.widget<Align>(
          find.byKey(const Key('lesson_live_cents_indicator')),
        );
        expect((flatAlign.alignment as Alignment).x, lessThan(-0.3));

        // Sharp Sol4 (400.0 Hz -> ~ +35.0 cents, still outside tolerance)
        pitchService.onPitchDetected?.call(400.0);
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.activeLessonProgress!.currentStepIndex, 0);
        expect(viewModel.activeLessonProgress!.sustainedSeconds, 0.0);

        final sharpFeedback = tester.widget<Text>(
          find.byKey(const Key('lesson_live_pitch_feedback')),
        );
        expect(sharpFeedback.data, contains('400.0 Hz'));
        expect(sharpFeedback.data, contains('+'));
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('lesson_live_direction_label')),
              )
              .data,
          'Alto · baja afinación',
        );
        final sharpAlign = tester.widget<Align>(
          find.byKey(const Key('lesson_live_cents_indicator')),
        );
        expect((sharpAlign.alignment as Alignment).x, greaterThan(0.3));
      },
    );

    testWidgets(
      'surfaces lastCaptureErrorMessage visibly when capture fails and clears on dismiss',
      (tester) async {
        pitchService.startError = const MicrophonePermissionDeniedException();
        viewModel.startGuidedLesson(CuratedGuidedLessons.all.first);

        await tester.pumpWidget(buildTestHost());
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const Key('guided_lessons_capture_error_banner')),
          findsNothing,
        );

        await tester.tap(find.byKey(const Key('header_toggle_mic_btn')));
        await tester.pump();

        expect(viewModel.isRecording, isFalse);
        expect(viewModel.lastCaptureErrorMessage, isNotNull);
        expect(
          find.byKey(const Key('guided_lessons_capture_error_banner')),
          findsOneWidget,
        );
        expect(find.text(viewModel.lastCaptureErrorMessage!), findsOneWidget);
        expect(find.text('Error de captura de micrófono.'), findsOneWidget);

        final dangerLed = tester.widget<StudioStatusLed>(
          find.byKey(const Key('guided_lessons_mic_status_led')),
        );
        expect(dangerLed.state, StudioLedState.danger);

        // Dismiss banner
        await tester.tap(
          find.byKey(const Key('guided_lessons_capture_error_dismiss_btn')),
        );
        await tester.pump();

        expect(viewModel.lastCaptureErrorMessage, isNull);
        expect(
          find.byKey(const Key('guided_lessons_capture_error_banner')),
          findsNothing,
        );

        // Also reacts to asynchronous onCaptureError from pitch service
        pitchService.startError = null;
        await tester.tap(find.byKey(const Key('header_toggle_mic_btn')));
        await tester.pump();
        expect(viewModel.isRecording, isTrue);

        pitchService.onCaptureError?.call(
          TimeoutException('dsp init timeout'),
          StackTrace.empty,
        );
        await tester.pump();

        expect(viewModel.isRecording, isFalse);
        expect(viewModel.lastCaptureErrorMessage, isNotNull);
        expect(
          find.byKey(const Key('guided_lessons_capture_error_banner')),
          findsOneWidget,
        );
        expect(find.text(viewModel.lastCaptureErrorMessage!), findsOneWidget);
      },
    );
  });
}
