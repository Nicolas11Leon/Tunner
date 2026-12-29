import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/instrument/data/instrument_transposition_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/practice_evaluator/data/practice_evaluator_service.dart';
import 'package:tunner/features/practice_recorder/data/practice_recorder_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_practice_recorder_service.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recorder_controller.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recorder_dock.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recorder_error_mapper.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

import '../../helpers/icon_accessibility.dart';
import 'mock_recorder_services.dart';

class _FakeRecordPlugin extends Fake implements AudioRecorder {
  bool grantPermission;
  String? startedPath;
  RecordConfig? startedConfig;
  bool isStarted = false;
  int startCalls = 0;
  int stopCalls = 0;
  double currentDb = -18.0;

  _FakeRecordPlugin({this.grantPermission = true});

  @override
  Future<bool> hasPermission({bool request = true}) async => grantPermission;

  @override
  Future<void> start(RecordConfig config, {required String path}) async {
    startCalls++;
    startedConfig = config;
    startedPath = path;
    isStarted = true;
  }

  @override
  Future<String?> stop() async {
    stopCalls++;
    isStarted = false;
    return startedPath;
  }

  @override
  Future<Amplitude> getAmplitude() async {
    return Amplitude(current: currentDb, max: currentDb);
  }

  @override
  Future<void> dispose() async {}
}

class _FailingRecorderService implements IPracticeRecorderService {
  Object? errorOnStart;
  Object? errorOnStop;
  bool _isRecording = false;
  String? lastDestinationPath;
  int startCalls = 0;

  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();

  _FailingRecorderService({this.errorOnStart});

  @override
  bool get isRecording => _isRecording;

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<void> startRecording({required String destinationPath}) async {
    startCalls++;
    lastDestinationPath = destinationPath;
    if (errorOnStart != null) {
      throw errorOnStart!;
    }
    _isRecording = true;
  }

  @override
  Future<String?> stopRecording() async {
    if (errorOnStop != null) {
      _isRecording = false;
      throw errorOnStop!;
    }
    if (!_isRecording) return null;
    _isRecording = false;
    return lastDestinationPath ?? '/tmp/ux_037_take.wav';
  }

  @override
  Future<void> pauseRecording() async {
    _isRecording = false;
  }

  @override
  Future<void> resumeRecording() async {
    _isRecording = true;
  }

  @override
  void dispose() {
    unawaited(_amplitudeController.close());
  }
}

class _NoOpPitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _NoOpMetronomeService implements IMetronomeService {
  @override
  void Function(int p1)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

Widget _wrapDock(
  TunerViewModel viewModel, {
  StudioDesignTokens tokens = StudioDesignTokens.studioOledMonochrome,
  double width = 800,
}) {
  return StudioThemeScope(
    controller: StudioThemeController(initialTokens: tokens),
    child: ChangeNotifierProvider<TunerViewModel>.value(
      value: viewModel,
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(width: width, child: const PracticeRecorderDock()),
          ),
        ),
      ),
    ),
  );
}

Finder _iconIn(Finder parent, StudioIconId id) => find.descendant(
  of: parent,
  matching: find.byWidgetPredicate(
    (widget) => widget is StudioIcon && widget.id == id,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UX-037 (#1314): Native engine recording coexistence & UI errors', () {
    test(
      'PracticeRecorderService records WAV via AudioRecorder when isUsingNativeEngine is true',
      () async {
        final fakePlugin = _FakeRecordPlugin(grantPermission: true);
        final service = PracticeRecorderService(
          recorderFactory: () => fakePlugin,
          disablePlatformPlugin: false,
          isUsingNativeEngine: true,
        );
        addTearDown(service.dispose);

        expect(service.isUsingNativeEngine, isTrue);

        final peaks = <double>[];
        final sub = service.amplitudeStream.listen(peaks.add);
        addTearDown(sub.cancel);

        await service.startRecording(destinationPath: '/tmp/ux037_native.wav');
        expect(service.isRecording, isTrue);
        expect(fakePlugin.startCalls, equals(1));
        expect(fakePlugin.startedConfig?.encoder, equals(AudioEncoder.wav));
        expect(fakePlugin.startedPath, equals('/tmp/ux037_native.wav'));

        await Future<void>.delayed(const Duration(milliseconds: 140));
        expect(peaks, isNotEmpty);

        final stoppedPath = await service.stopRecording();
        expect(stoppedPath, equals('/tmp/ux037_native.wav'));
        expect(service.isRecording, isFalse);
        expect(fakePlugin.stopCalls, equals(1));
      },
    );

    test(
      'PracticeRecorderService throws MicrophonePermissionDeniedException when permission denied under native engine',
      () async {
        final fakePlugin = _FakeRecordPlugin(grantPermission: false);
        final service = PracticeRecorderService(
          recorder: fakePlugin,
          isUsingNativeEngine: true,
        );
        addTearDown(service.dispose);

        await expectLater(
          service.startRecording(destinationPath: '/tmp/ux037_denied.wav'),
          throwsA(isA<MicrophonePermissionDeniedException>()),
        );
        expect(service.isRecording, isFalse);
      },
    );

    test(
      'PracticeRecorderService still guards against platform binding when disablePlatformPlugin is true',
      () async {
        final service = PracticeRecorderService(
          disablePlatformPlugin: true,
          isUsingNativeEngine: true,
        );
        addTearDown(service.dispose);

        await expectLater(
          service.startRecording(destinationPath: '/tmp/ux037_disabled.wav'),
          throwsA(isA<StateError>()),
        );
      },
    );

    test(
      'StudioCompositionRoot wires PracticeRecorderService with native engine enabled without blocking',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('tunner_ux037_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final root = StudioCompositionRoot.create(
          rootDirectoryProvider: () async => tempDir,
          disablePlatformPlugins: false,
          useNativeAudioEngine: true,
          autoStartNativeDuplex: false,
        );
        addTearDown(root.dispose);

        expect(root.audioSynthesizerService.isUsingNativeEngine, isTrue);

        final vm = root.createTunerViewModel(seedDefaults: false);
        addTearDown(vm.dispose);
        await vm.isInitialized;

        // No ServicesBinding plugin is attached in VM unit tests, so starting
        // must fail cleanly with a user-facing error instead of a native-engine block.
        expect(vm.lastRecordingError, isNull);
      },
    );

    test(
      'PracticeRecorderController surfaces plain-Spanish errors on start/stop failure and clears on retry or dismiss',
      () async {
        final failingRecorder = _FailingRecorderService(
          errorOnStart: const MicrophonePermissionDeniedException(),
        );
        int notifications = 0;
        final controller = PracticeRecorderController(
          recorderService: failingRecorder,
          playbackService: MockAudioPlaybackService(),
          persistenceService: MemoryPersistenceService(),
          platformFileGateway: const NoOpPlatformFileGateway(),
          initialTitle: 'Ensayo UX-037',
          initialBpm: 120,
          recordingPathProvider: () async => '/tmp/ux037_ctrl.wav',
          onNotify: () => notifications++,
          onAutoSave: () {},
        );
        addTearDown(() {
          controller.dispose();
          failingRecorder.dispose();
        });

        await controller.startPracticeRecording();
        expect(controller.isAudioRecording, isFalse);
        expect(
          controller.lastRecordingError,
          equals(PracticeRecorderErrorMapper.permissionDeniedMessage),
        );
        expect(notifications, greaterThan(0));

        controller.clearRecordingError();
        expect(controller.lastRecordingError, isNull);

        // Generic platform / state failure on start
        failingRecorder.errorOnStart = PlatformException(
          code: 'AUDIO_BUSY',
          message: 'Device is busy',
        );
        await controller.startPracticeRecording();
        expect(controller.isAudioRecording, isFalse);
        expect(controller.lastRecordingError, isNotNull);
        expect(controller.lastRecordingError, contains('micrófono'));

        // Next successful start clears previous error automatically
        failingRecorder.errorOnStart = null;
        await controller.startPracticeRecording();
        expect(controller.isAudioRecording, isTrue);
        expect(controller.lastRecordingError, isNull);

        // Stop failure via togglePracticeRecording surfaces error without leaking unhandled exception
        failingRecorder.errorOnStop = StateError('Disk write error');
        await controller.togglePracticeRecording(
          songTitle: 'Ensayo UX-037',
          bpm: 120,
        );
        expect(controller.isAudioRecording, isFalse);
        expect(controller.isStoppingRecording, isFalse);
        expect(
          controller.lastRecordingError,
          equals(PracticeRecorderErrorMapper.genericStopFailureMessage),
        );
      },
    );

    testWidgets(
      'PracticeRecorderDock renders dismissible error banner with retry button on permission denial and recovers on retry',
      (tester) async {
        final recorder = _FailingRecorderService(
          errorOnStart: const MicrophonePermissionDeniedException(),
        );
        final vm = TunerViewModel(
          pitchService: _NoOpPitchService(),
          metronomeService: _NoOpMetronomeService(),
          evaluatorService: const PracticeEvaluatorService(),
          transpositionService: const InstrumentTranspositionService(),
          recorderService: recorder,
          playbackService: MockAudioPlaybackService(),
          persistenceService: MemoryPersistenceService(),
          recordingPathProvider: () async => '/tmp/ux037_widget.wav',
          seedDefaults: false,
        );
        addTearDown(() {
          vm.dispose();
          recorder.dispose();
        });

        await tester.pumpWidget(_wrapDock(vm));
        await tester.pump();

        expect(
          find.byKey(const Key('practice_recorder_error_banner')),
          findsNothing,
        );

        // Tapping record with denied mic permission surfaces the banner
        await tester.tap(find.byKey(const Key('practice_record_button')));
        await tester.pumpAndSettle();

        expect(vm.isAudioRecording, isFalse);
        expect(
          find.byKey(const Key('practice_recorder_error_banner')),
          findsOneWidget,
        );
        expect(
          find.text(PracticeRecorderErrorMapper.permissionDeniedMessage),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('practice_recorder_error_retry_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('practice_recorder_error_dismiss_btn')),
          findsOneWidget,
        );

        // Dismiss closes the banner cleanly
        await tester.tap(
          find.byKey(const Key('practice_recorder_error_dismiss_btn')),
        );
        await tester.pumpAndSettle();

        expect(vm.lastRecordingError, isNull);
        expect(
          find.byKey(const Key('practice_recorder_error_banner')),
          findsNothing,
        );

        // Trigger error again, then grant permission and tap Reintentar
        await tester.tap(find.byKey(const Key('practice_record_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('practice_recorder_error_banner')),
          findsOneWidget,
        );

        recorder.errorOnStart = null;
        await tester.tap(
          find.byKey(const Key('practice_recorder_error_retry_btn')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(vm.isAudioRecording, isTrue);
        expect(vm.lastRecordingError, isNull);
        expect(
          find.byKey(const Key('practice_recorder_error_banner')),
          findsNothing,
        );
        expect(find.text('GRABANDO TOMA'), findsOneWidget);

        await vm.stopPracticeRecording();
        await tester.pump();
      },
    );

    for (final tokens in const [
      StudioDesignTokens.studioOledMonochrome,
      StudioDesignTokens.studioLight,
    ]) {
      testWidgets(
        'error banner icons are readable and the retry button works by keyboard in ${tokens.id} (#1530)',
        (tester) async {
          final semantics = tester.ensureSemantics();
          final recorder = _FailingRecorderService(
            errorOnStart: const MicrophonePermissionDeniedException(),
          );
          final vm = TunerViewModel(
            pitchService: _NoOpPitchService(),
            metronomeService: _NoOpMetronomeService(),
            evaluatorService: const PracticeEvaluatorService(),
            transpositionService: const InstrumentTranspositionService(),
            recorderService: recorder,
            playbackService: MockAudioPlaybackService(),
            persistenceService: MemoryPersistenceService(),
            recordingPathProvider: () async => '/tmp/ux037_icons.wav',
            seedDefaults: false,
          );
          addTearDown(() {
            vm.dispose();
            recorder.dispose();
          });
          await tester.pumpWidget(_wrapDock(vm, tokens: tokens));
          await tester.pump();
          await tester.tap(find.byKey(const Key('practice_record_button')));
          await tester.pumpAndSettle();
          await loadRealIcons(tester);

          final banner = find.byKey(
            const Key('practice_recorder_error_banner'),
          );
          for (final id in [StudioIconId.uiError, StudioIconId.uiRefresh]) {
            expect(
              await paintedIconContrast(tester, _iconIn(banner, id)),
              greaterThanOrEqualTo(minimumIconContrast),
              reason: id.assetKey,
            );
          }
          final retry = find.byKey(
            const Key('practice_recorder_error_retry_btn'),
          );
          expect(
            tester.getSemantics(retry),
            isSemantics(
              label: 'Reintentar',
              isButton: true,
              isEnabled: true,
              isFocusable: true,
              hasTapAction: true,
            ),
          );
          expect(unnamedImages(tester), isEmpty);

          final attempts = recorder.startCalls;
          Focus.of(
            tester.element(
              find.descendant(of: retry, matching: find.byType(Text)),
            ),
          ).requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(recorder.startCalls, attempts + 1);
          semantics.dispose();
        },
      );
    }

    testWidgets(
      'PracticeRecorderDock error banner renders without overflow at 320px width in Light Mode',
      (tester) async {
        final recorder = _FailingRecorderService(
          errorOnStart: StateError('Simulated mic error'),
        );
        final vm = TunerViewModel(
          pitchService: _NoOpPitchService(),
          metronomeService: _NoOpMetronomeService(),
          evaluatorService: const PracticeEvaluatorService(),
          transpositionService: const InstrumentTranspositionService(),
          recorderService: recorder,
          playbackService: MockAudioPlaybackService(),
          persistenceService: MemoryPersistenceService(),
          recordingPathProvider: () async => '/tmp/ux037_light.wav',
          seedDefaults: false,
        );
        addTearDown(() {
          vm.dispose();
          recorder.dispose();
        });

        await tester.pumpWidget(
          _wrapDock(vm, tokens: StudioDesignTokens.studioLight, width: 320),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('practice_record_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('practice_recorder_error_banner')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
