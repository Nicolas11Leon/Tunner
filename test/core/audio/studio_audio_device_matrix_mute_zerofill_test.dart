import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/i_studio_master_capture_service.dart';
import 'package:tunner/core/audio/domain/studio_master_audio_mixer.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';

class _RecordingCaptureService implements IStudioMasterCaptureService {
  bool _capturing = false;
  final List<List<double>> capturedLeftBlocks = [];
  final List<List<double>> capturedRightBlocks = [];
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();

  @override
  bool get isCapturing => _capturing;

  @override
  Duration get elapsedDuration => Duration.zero;

  @override
  Stream<Duration> get durationStream => _durationController.stream;

  @override
  Future<void> startCapture({
    required String destinationPath,
    int sampleRate = 44100,
    int channels = 2,
  }) async {
    _capturing = true;
  }

  @override
  Future<String?> stopCapture() async {
    _capturing = false;
    return '/tmp/mock.wav';
  }

  @override
  void appendStereoSamples(List<double> left, List<double> right) {
    capturedLeftBlocks.add(List<double>.from(left));
    capturedRightBlocks.add(List<double>.from(right));
  }

  @override
  void dispose() {
    unawaited(_durationController.close());
  }
}

void main() {
  group('AUD-004 StudioAudioDeviceMatrixService mute/silent scratch zero-fill', () {
    late MemoryStudioAudioEngine outputEngine;
    late MemoryStudioAudioInputEngine inputEngine;
    late _RecordingCaptureService captureService;
    late StudioAudioDeviceMatrixService matrixService;

    setUp(() async {
      outputEngine = MemoryStudioAudioEngine();
      inputEngine = MemoryStudioAudioInputEngine();
      captureService = _RecordingCaptureService();
      matrixService = StudioAudioDeviceMatrixService(
        outputEngine: outputEngine,
        inputEngine: inputEngine,
        captureService: captureService,
        headless: true,
      );
      await matrixService.startMasterRecording('/tmp/aud_004_test.wav');
    });

    tearDown(() {
      matrixService.dispose();
      unawaited(outputEngine.dispose());
      inputEngine.dispose();
    });

    test(
      'zero-fills scratch buffers and resets meter telemetry when muted after non-zero audio',
      () {
        final loudLeft = List<double>.filled(64, 0.8);
        final loudRight = List<double>.filled(64, -0.75);

        matrixService.processMasterStereoSamples(loudLeft, loudRight);

        expect(captureService.capturedLeftBlocks, hasLength(1));
        expect(
          captureService.capturedLeftBlocks.last.any((s) => s != 0.0),
          isTrue,
        );
        expect(
          captureService.capturedRightBlocks.last.any((s) => s != 0.0),
          isTrue,
        );
        expect(matrixService.masterMeterData.leftRms, greaterThan(0.0));
        expect(matrixService.masterMeterData.rightRms, greaterThan(0.0));

        matrixService.toggleMute();
        expect(matrixService.matrix.isMuted, isTrue);

        matrixService.processMasterStereoSamples(loudLeft, loudRight);

        expect(captureService.capturedLeftBlocks, hasLength(2));
        expect(captureService.capturedLeftBlocks.last, hasLength(64));
        expect(captureService.capturedRightBlocks.last, hasLength(64));
        expect(
          captureService.capturedLeftBlocks.last,
          everyElement(equals(0.0)),
        );
        expect(
          captureService.capturedRightBlocks.last,
          everyElement(equals(0.0)),
        );
        expect(
          matrixService.masterMeterData,
          equals(StudioStereoLevelMeterData.zero),
        );
      },
    );

    test(
      'zero-fills scratch buffers and resets meter telemetry when effectiveGain <= 0.0001',
      () {
        final loudLeft = List<double>.filled(64, 0.9);
        final loudRight = List<double>.filled(64, 0.6);

        matrixService.processMasterStereoSamples(loudLeft, loudRight);
        expect(matrixService.masterMeterData.leftRms, greaterThan(0.0));

        matrixService.setMasterGain(0.0001);
        expect(
          matrixService.matrix.effectiveMasterGain,
          lessThanOrEqualTo(0.0001),
        );

        final shorterLeft = List<double>.filled(32, 0.9);
        final shorterRight = List<double>.filled(48, 0.6);
        matrixService.processMasterStereoSamples(shorterLeft, shorterRight);

        expect(captureService.capturedLeftBlocks, hasLength(2));
        expect(captureService.capturedLeftBlocks.last, hasLength(48));
        expect(captureService.capturedRightBlocks.last, hasLength(48));
        expect(
          captureService.capturedLeftBlocks.last,
          everyElement(equals(0.0)),
        );
        expect(
          captureService.capturedRightBlocks.last,
          everyElement(equals(0.0)),
        );
        expect(
          matrixService.masterMeterData,
          equals(StudioStereoLevelMeterData.zero),
        );
      },
    );

    test(
      'zero-fills scratch buffers when masterGain is 0.0 after loud buffer',
      () {
        final loudLeft = List<double>.filled(16, 0.95);
        final loudRight = List<double>.filled(16, -0.95);

        matrixService.processMasterStereoSamples(loudLeft, loudRight);
        expect(matrixService.masterMeterData.leftPeakDb, greaterThan(-96.0));

        matrixService.setMasterGain(0.0);
        matrixService.processMasterStereoSamples(loudLeft, loudRight);

        expect(
          captureService.capturedLeftBlocks.last,
          everyElement(equals(0.0)),
        );
        expect(
          captureService.capturedRightBlocks.last,
          everyElement(equals(0.0)),
        );
        expect(
          matrixService.masterMeterData,
          equals(StudioStereoLevelMeterData.zero),
        );
      },
    );
  });
}
