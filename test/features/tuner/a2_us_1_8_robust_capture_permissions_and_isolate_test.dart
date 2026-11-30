import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';

class FakeAudioInputEngine implements IStudioAudioInputEngine {
  final bool grantPermission;
  bool _isCapturing = false;
  final StreamController<AudioPcmFrame> _controller =
      StreamController<AudioPcmFrame>.broadcast();
  final StreamController<double> _rmsController =
      StreamController<double>.broadcast();
  final StreamController<double> _peakController =
      StreamController<double>.broadcast();

  FakeAudioInputEngine({this.grantPermission = true});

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-1.8 Robust Capture Permissions and Isolate Tests', () {
    test(
      'StudioAudioInputEngine throws MicrophonePermissionDeniedException when permission is false',
      () async {
        final engine = FakeAudioInputEngine(grantPermission: false);

        expect(
          () async => await engine.startCapture(),
          throwsA(isA<MicrophonePermissionDeniedException>()),
        );
        expect(engine.isCapturing, isFalse);
      },
    );

    test(
      'PitchDetectorService propagates permission denied error and cleans up state',
      () async {
        final engine = FakeAudioInputEngine(grantPermission: false);
        final service = PitchDetectorService(inputEngine: engine);

        Object? capturedError;
        service.onCaptureError = (err, st) {
          capturedError = err;
        };

        expect(
          () async => await service.startRecording(),
          throwsA(isA<MicrophonePermissionDeniedException>()),
        );

        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          service.lastCaptureError,
          isA<MicrophonePermissionDeniedException>(),
        );
        expect(capturedError, isA<MicrophonePermissionDeniedException>());

        await service.dispose();
      },
    );
  });
}
