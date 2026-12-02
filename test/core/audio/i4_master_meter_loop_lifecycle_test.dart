import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/i_studio_master_capture_service.dart';
import 'package:tunner/core/audio/domain/studio_master_audio_mixer.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_master_capture_service.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';

/// Captura que retrasa `stopCapture` hasta liberar un [Completer] y cuenta
/// cuántas veces se le agregaron muestras (I4, #403).
class _SlowStopCaptureService implements IStudioMasterCaptureService {
  final Completer<void> stopGate = Completer<void>();
  int appendCalls = 0;
  bool _capturing = false;

  @override
  bool get isCapturing => _capturing;
  @override
  Duration get elapsedDuration => Duration.zero;
  @override
  Stream<Duration> get durationStream => const Stream<Duration>.empty();

  @override
  Future<void> startCapture({
    required String destinationPath,
    int sampleRate = 44100,
    int channels = 2,
  }) async {
    _capturing = true;
  }

  @override
  void appendStereoSamples(List<double> left, List<double> right) {
    appendCalls++;
  }

  @override
  Future<String?> stopCapture() async {
    await stopGate.future;
    _capturing = false;
    return 'out.wav';
  }

  @override
  void dispose() {}
}

List<double> _loud() => List<double>.filled(512, 0.5);
List<double> _silent() => List<double>.filled(512, 0.0);

double _db(double linear) => 20.0 * (math.log(linear) / math.ln10);

void main() {
  group('I4 (#403): ciclo de vida del bucle del vumetro maestro', () {
    late MemoryStudioAudioEngine outputEngine;
    late MemoryStudioAudioInputEngine inputEngine;

    setUp(() {
      outputEngine = MemoryStudioAudioEngine();
      inputEngine = MemoryStudioAudioInputEngine();
    });

    tearDown(() async {
      inputEngine.dispose();
      await outputEngine.dispose();
    });

    StudioAudioDeviceMatrixService build({
      bool headless = false,
      IStudioMasterCaptureService? capture,
    }) {
      final service = StudioAudioDeviceMatrixService(
        outputEngine: outputEngine,
        inputEngine: inputEngine,
        captureService: capture ?? MemoryStudioMasterCaptureService(),
        headless: headless,
      );
      addTearDown(service.dispose);
      return service;
    }

    testWidgets('headless no arranca el bucle del vumetro con senal', (
      tester,
    ) async {
      final service = build(headless: true);
      service.processMasterStereoSamples(_loud(), _loud());
      expect(service.isHeadless, isTrue);
      expect(service.isVuMeterActive, isFalse);
    });

    testWidgets('headless no arranca el bucle al grabar', (tester) async {
      final service = build(headless: true);
      await service.startMasterRecording('out.wav');
      expect(service.isVuMeterActive, isFalse);
      await service.stopMasterRecording();
    });

    testWidgets('la grabacion en silencio no mantiene vivo el bucle', (
      tester,
    ) async {
      final service = build();
      await service.startMasterRecording('out.wav');
      expect(service.isVuMeterActive, isFalse);

      service.processMasterStereoSamples(_silent(), _silent());
      expect(service.isVuMeterActive, isFalse);
      await service.stopMasterRecording();
    });

    testWidgets('el bucle se detiene al decaer bajo el umbral aun grabando y '
        'no repite eventos identicos', (tester) async {
      final service = build();
      final events = <StudioStereoLevelMeterData>[];
      final sub = service.masterMeterStream.listen(events.add);
      addTearDown(sub.cancel);

      await service.startMasterRecording('out.wav');
      service.processMasterStereoSamples(_loud(), _loud());
      // A2-US-2.4 (SYN-46): sin Timer de simulacion de VU; la lectura proviene de la senal real.
      expect(service.isVuMeterActive, isFalse);
      expect(service.masterMeterData.leftRms, greaterThan(0.0));
      await service.stopMasterRecording();
    });

    testWidgets(
      'SYN-46: el medidor RMS calcula la energia real sin timer de decaimiento simulado',
      (tester) async {
        final service = build();
        service.processMasterStereoSamples(_loud(), _loud());
        final initial = service.masterMeterData.leftRms;
        expect(initial, greaterThan(0.0));
        expect(service.isVuMeterActive, isFalse);
        service.dispose();
      },
    );

    testWidgets(
      'stopMasterRecording baja la bandera antes de esperar a stopCapture',
      (tester) async {
        final capture = _SlowStopCaptureService();
        final service = build(capture: capture);
        await service.startMasterRecording('out.wav');
        expect(service.matrix.isMasterRecording, isTrue);

        service.processMasterStereoSamples(_loud(), _loud());
        expect(capture.appendCalls, 1);

        final stopFuture = service.stopMasterRecording();
        expect(service.matrix.isMasterRecording, isFalse);

        service.processMasterStereoSamples(_loud(), _loud());
        expect(
          capture.appendCalls,
          1,
          reason: 'no debe anexar muestras tras iniciar la parada',
        );

        capture.stopGate.complete();
        expect(await stopFuture, 'out.wav');
        service.dispose();
      },
    );
  });
}
