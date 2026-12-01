import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/sample_rate_estimator.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_input_engine.dart';

/// Grabador falso: expone el `RecordConfig` recibido y un flujo PCM manual.
class _StreamRecorder extends Fake implements AudioRecorder {
  final StreamController<Uint8List> controller =
      StreamController<Uint8List>.broadcast();
  RecordConfig? lastConfig;

  @override
  Future<bool> hasPermission({bool request = true}) async => true;

  @override
  Future<List<InputDevice>> listInputDevices() async => const <InputDevice>[];

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    lastConfig = config;
    return controller.stream;
  }

  @override
  Future<String?> stop() async => null;

  @override
  Future<void> dispose() async {
    await controller.close();
  }
}

Uint8List _silentBlock(int samples) => Uint8List(samples * 2);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SampleRateEstimator (A2-US-1.9)', () {
    test('snapToStandardRate ajusta dentro de 4 % y rechaza fuera', () {
      expect(SampleRateEstimator.snapToStandardRate(47500.0), 48000);
      expect(SampleRateEstimator.snapToStandardRate(44100.0 * 1.02), 44100);
      expect(SampleRateEstimator.snapToStandardRate(15900.0), 16000);
      // 46000 Hz esta a +4.3 % de 44100 y a -4.2 % de 48000: ninguno cumple.
      expect(SampleRateEstimator.snapToStandardRate(46000.0), isNull);
      expect(SampleRateEstimator.snapToStandardRate(70000.0), isNull);
    });

    test('la tolerancia es menor que la semidistancia entre 44100 y 48000', () {
      final halfGap = math.sqrt(48000 / 44100) - 1.0;
      expect(SampleRateEstimator.snapTolerance, lessThan(halfGap));
    });

    test('conserva la nominal cuando el caudal coincide con ella', () {
      final estimator = SampleRateEstimator(nominalRate: 44100);
      var changed = false;
      for (int i = 0; i <= 400; i++) {
        // Bloques de 1024 muestras a 44100 Hz exactos.
        changed |= estimator.addSamples(
          sampleCount: 1024,
          nowMicros: (i * 1024 * 1000000 / 44100).round(),
        );
      }
      expect(changed, isFalse);
      expect(estimator.effectiveRate, 44100);
      expect(estimator.isSettled, isTrue);
    });

    test(
      'corrige 44100 solicitado -> 48000 entregado tras dos confirmaciones',
      () {
        final estimator = SampleRateEstimator(nominalRate: 44100);
        final changes = <int>[];
        for (int i = 0; i <= 400; i++) {
          final t = (i * 1024 * 1000000 / 48000).round();
          if (estimator.addSamples(sampleCount: 1024, nowMicros: t)) {
            changes.add(t);
          }
        }
        expect(estimator.effectiveRate, 48000);
        expect(changes, hasLength(1));
        // Dos puntos de control de 2 s: la correccion llega a los ~4 s.
        expect(changes.single, greaterThanOrEqualTo(4000000));
        expect(changes.single, lessThan(4200000));
      },
    );

    test('un estancamiento transitorio no provoca una correccion erronea', () {
      final estimator = SampleRateEstimator(nominalRate: 44100);
      // 2 s a 44100 Hz con un estancamiento de 120 ms (sesga -5.7 %): la medida
      // queda fuera de toda tolerancia y no se corrige.
      int t = 0;
      for (int i = 0; i <= 90; i++) {
        t = (i * 1024 * 1000000 / 44100).round();
        if (i == 40) t += 120000;
        estimator.addSamples(sampleCount: 1024, nowMicros: t);
      }
      expect(estimator.effectiveRate, 44100);
    });
  });

  group('StudioAudioInputEngine frecuencia efectiva (A2-US-1.9)', () {
    test(
      'los cuadros llevan la frecuencia efectiva medida, no la solicitada',
      () async {
        int nowMicros = 0;
        final recorder = _StreamRecorder();
        final engine = StudioAudioInputEngine(
          injectedRecorder: recorder,
          monotonicMicros: () => nowMicros,
        );
        addTearDown(engine.dispose);

        final rates = <int>[];
        engine.pcmFrameStream.listen((f) => rates.add(f.sampleRate));

        await engine.startCapture(sampleRate: 44100, bufferSize: 1024);
        expect(recorder.lastConfig!.sampleRate, 44100);
        expect(engine.effectiveSampleRate, 44100);

        // La plataforma entrega en realidad 48000 Hz.
        for (int i = 0; i <= 400; i++) {
          nowMicros = (i * 1024 * 1000000 / 48000).round();
          recorder.controller.add(_silentBlock(1024));
          await Future<void>.delayed(Duration.zero);
        }

        expect(engine.effectiveSampleRate, 48000);
        expect(rates.first, 44100);
        expect(rates.last, 48000);
        // Cada cambio es monotono: 44100 ... 44100, 48000 ... 48000.
        final firstChange = rates.indexOf(48000);
        expect(rates.sublist(0, firstChange).toSet(), {44100});
        expect(rates.sublist(firstChange).toSet(), {48000});
      },
    );

    test(
      'iOS/macOS recortan a 48000: la solicitud se negocia a 48000',
      () async {
        final recorder = _StreamRecorder();
        final engine = StudioAudioInputEngine(
          injectedRecorder: recorder,
          platformMaxSampleRate: 48000,
        );
        addTearDown(engine.dispose);

        expect(engine.negotiateSampleRate(96000), 48000);
        expect(engine.negotiateSampleRate(16000), 16000);

        await engine.startCapture(sampleRate: 96000, bufferSize: 1024);
        expect(recorder.lastConfig!.sampleRate, 48000);
        expect(engine.effectiveSampleRate, 48000);
      },
    );

    test(
      'MemoryStudioAudioInputEngine expone la frecuencia solicitada',
      () async {
        final engine = MemoryStudioAudioInputEngine();
        addTearDown(engine.dispose);
        expect(engine.effectiveSampleRate, 44100);
        await engine.startCapture(sampleRate: 16000, bufferSize: 256);
        expect(engine.effectiveSampleRate, 16000);
        await engine.stopCapture();
      },
    );
  });

  group('AudioPcmFrame sin copias innecesarias (A2-US-1.9)', () {
    test('fromPcm16Bytes no materializa Float32List hasta leer samples', () {
      final bytes = Uint8List(2048);
      ByteData.sublistView(bytes).setInt16(0, 16384, Endian.little);
      final frame = AudioPcmFrame.fromPcm16Bytes(bytes: bytes);

      expect(frame.samplesMaterialized, isFalse);
      expect(identical(frame.rawBytes, bytes), isTrue);
      expect(frame.peakDb, greaterThan(-7.0));

      final first = frame.samples;
      expect(frame.samplesMaterialized, isTrue);
      expect(first[0], closeTo(0.5, 1e-6));
      expect(identical(frame.samples, first), isTrue);
    });

    test('las metricas calculadas desde bytes coinciden con la formula', () {
      const sampleCount = 1024;
      final bytes = Uint8List(sampleCount * 2);
      final bd = ByteData.sublistView(bytes);
      for (int i = 0; i < sampleCount; i++) {
        bd.setInt16(
          i * 2,
          (0.5 * 32767 * math.sin(2 * math.pi * i / 64)).round(),
          Endian.little,
        );
      }
      final frame = AudioPcmFrame.fromPcm16Bytes(bytes: bytes);
      // RMS de una senoide de amplitud 0.5 = 0.5 / sqrt(2) -> -9.03 dBFS.
      expect(frame.rmsDb, closeTo(-9.03, 0.05));
      expect(frame.peakDb, closeTo(-6.02, 0.05));
    });
  });
}
