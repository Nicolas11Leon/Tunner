import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_input_engine.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/presentation/widgets/essential_tuner_panel.dart';

class _DeniedAudioRecorder extends Fake implements AudioRecorder {
  @override
  Future<bool> hasPermission({bool request = true}) async => false;

  @override
  Future<String?> stop() async => null;

  @override
  Future<void> dispose() async {}
}

class _FakeAudioInputEngine implements IStudioAudioInputEngine {
  final bool grantPermission;
  final Duration startDelay;
  bool _isCapturing = false;
  final StreamController<AudioPcmFrame> _controller =
      StreamController<AudioPcmFrame>.broadcast();
  final StreamController<double> _rmsController =
      StreamController<double>.broadcast();
  final StreamController<double> _peakController =
      StreamController<double>.broadcast();

  _FakeAudioInputEngine({
    this.grantPermission = true,
    this.startDelay = Duration.zero,
  });

  void emitPcmTone({
    double frequencyHz = 440.0,
    int samples = 2048,
    int sampleRate = 44100,
  }) {
    final byteData = ByteData(samples * 2);
    for (var i = 0; i < samples; i++) {
      final sample =
          (0.6 * math.sin(2.0 * math.pi * frequencyHz * i / sampleRate) * 32767)
              .round()
              .clamp(-32768, 32767);
      byteData.setInt16(i * 2, sample, Endian.little);
    }
    final bytes = byteData.buffer.asUint8List();
    _controller.add(
      AudioPcmFrame.fromPcm16Bytes(bytes: bytes, sampleRate: sampleRate),
    );
  }

  @override
  int get effectiveSampleRate => 44100;

  @override
  bool get isCapturing => _isCapturing;

  @override
  AudioDeviceEntity? get currentDevice => AudioDeviceEntity.systemDefault();

  @override
  Stream<AudioPcmFrame> get pcmFrameStream => _controller.stream;

  @override
  Stream<double> get rmsDbStream => _rmsController.stream;

  @override
  Stream<double> get peakDbStream => _peakController.stream;

  @override
  Future<List<AudioDeviceEntity>> listInputDevices() async => [
    AudioDeviceEntity.systemDefault(),
  ];

  @override
  Future<void> setInputDevice(String deviceId) async {}

  @override
  Future<void> startCapture({
    int sampleRate = 44100,
    int bufferSize = 1024,
  }) async {
    if (startDelay > Duration.zero) {
      await Future<void>.delayed(startDelay);
    }
    if (!grantPermission) {
      _isCapturing = false;
      throw const MicrophonePermissionDeniedException();
    }
    _isCapturing = true;
  }

  @override
  Future<void> stopCapture() async {
    _isCapturing = false;
  }

  @override
  void dispose() {
    unawaited(_controller.close());
    unawaited(_rmsController.close());
    unawaited(_peakController.close());
  }
}

class _NoOpMetronomeService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

void _hangingWorkerEntryPoint(SendPort _) {
  // Keep worker isolate alive without sending a handshake SendPort back.
  final keepAlivePort = ReceivePort();
  keepAlivePort.listen((_) {});
}

void _crashOnTriggerWorkerEntryPoint(SendPort toMainPort) {
  final receivePort = ReceivePort();
  toMainPort.send(receivePort.sendPort);
  receivePort.listen((dynamic message) {
    // Los bloques PCM llegan como TransferableTypedData (US-1.9).
    final Uint8List? bytes = message is TransferableTypedData
        ? message.materialize().asUint8List()
        : (message is Uint8List ? message : null);
    if (bytes == null) return;
    if (bytes.isNotEmpty && bytes[0] == 0xFE) {
      throw StateError('Simulated fatal DSP worker crash');
    }
    if (bytes.length >= 2048) {
      toMainPort.send(440.0);
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-1.8 Robust Capture: Permissions, Isolate Crash & Timeouts', () {
    test(
      'StudioAudioInputEngine rethrows MicrophonePermissionDeniedException when OS denies microphone',
      () async {
        final engine = StudioAudioInputEngine(
          injectedRecorder: _DeniedAudioRecorder(),
        );
        addTearDown(engine.dispose);

        await expectLater(
          engine.startCapture(),
          throwsA(isA<MicrophonePermissionDeniedException>()),
        );
        expect(engine.isCapturing, isFalse);
      },
    );

    test(
      'PitchDetectorService propagates permission denied error and cleans up worker isolate',
      () async {
        final engine = _FakeAudioInputEngine(grantPermission: false);
        final service = PitchDetectorService(inputEngine: engine);
        addTearDown(service.dispose);

        Object? capturedError;
        service.onCaptureError = (err, _) {
          capturedError = err;
        };

        await expectLater(
          service.startRecording(),
          throwsA(isA<MicrophonePermissionDeniedException>()),
        );
        expect(
          service.lastCaptureError,
          isA<MicrophonePermissionDeniedException>(),
        );
        expect(capturedError, isA<MicrophonePermissionDeniedException>());
        expect(engine.isCapturing, isFalse);
      },
    );

    test(
      'Handshake timeout fails fast with TimeoutException instead of hanging startRecording',
      () async {
        final engine = _FakeAudioInputEngine();
        final service = PitchDetectorService(
          inputEngine: engine,
          handshakeTimeout: const Duration(milliseconds: 80),
          workerEntryPointOverride: _hangingWorkerEntryPoint,
        );
        addTearDown(service.dispose);

        await expectLater(
          service.startRecording(),
          throwsA(isA<TimeoutException>()),
        );
        expect(service.lastCaptureError, isA<TimeoutException>());
        expect(engine.isCapturing, isFalse);
      },
    );

    test(
      'Start/stop race condition cancels pending start without hanging or leaving capture active',
      () async {
        final engine = _FakeAudioInputEngine(
          startDelay: const Duration(milliseconds: 120),
        );
        final service = PitchDetectorService(inputEngine: engine);
        addTearDown(service.dispose);

        final startFuture = service.startRecording();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await service.stopRecording();
        await startFuture.timeout(const Duration(seconds: 2));

        expect(engine.isCapturing, isFalse);
      },
    );

    test(
      'DSP Isolate crash triggers onError/onExit listener and automatically restarts worker',
      () async {
        final engine = _FakeAudioInputEngine();
        final service = PitchDetectorService(
          inputEngine: engine,
          workerEntryPointOverride: _crashOnTriggerWorkerEntryPoint,
        );
        addTearDown(service.dispose);

        final errors = <Object>[];
        final detectedPitches = <double>[];
        service.onCaptureError = (err, _) => errors.add(err);
        service.onPitchDetected = detectedPitches.add;

        await service.startRecording();

        // Trigger uncaught exception inside worker isolate.
        engine.pcmFrameStream;
        final crashFrame = AudioPcmFrame.fromPcm16Bytes(
          bytes: Uint8List.fromList([0xFE, 0x00, 0x00, 0x00]),
          sampleRate: 44100,
        );
        // Send crash frame through engine stream:
        final rawEngine = engine;
        rawEngine._controller.add(crashFrame);

        await Future<void>.delayed(const Duration(milliseconds: 180));
        expect(errors, isNotEmpty);

        // Verify restarted worker resumes processing frames.
        rawEngine.emitPcmTone(frequencyHz: 440.0);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(detectedPitches, contains(440.0));
      },
    );

    testWidgets(
      'UI displays visible permission error banner and keeps tuner non-listening when permission is denied',
      (WidgetTester tester) async {
        final engine = _FakeAudioInputEngine(grantPermission: false);
        final service = PitchDetectorService(inputEngine: engine);
        final viewModel = TunerViewModel(
          pitchService: service,
          metronomeService: _NoOpMetronomeService(),
        );
        addTearDown(() async {
          viewModel.dispose();
          await service.dispose();
          engine.dispose();
        });

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: MaterialApp(
              home: Scaffold(
                body: EssentialTunerPanel(
                  viewModel: viewModel,
                  palette: TunnerThemePalette.fromMode(
                    TunnerThemeMode.obsidianStudio,
                  ),
                ),
              ),
            ),
          ),
        );

        // El servicio arranca un Isolate real: sus mensajes no avanzan en el
        // reloj falso de testWidgets, por eso se ejecuta en tiempo real.
        await tester.runAsync(() => viewModel.toggleRecording());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(viewModel.isRecording, isFalse);
        expect(viewModel.lastCaptureErrorMessage, isNotNull);
        expect(
          find.byKey(const Key('essential_tuner_capture_error_banner')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Permiso de microfono denegado'),
          findsWidgets,
        );

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
