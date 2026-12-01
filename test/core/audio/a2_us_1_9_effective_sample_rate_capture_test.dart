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
        // Calentamiento de 0.5 s y dos ventanas disjuntas de 2 s: ~4.5 s.
        expect(changes.single, greaterThanOrEqualTo(4500000));
        expect(changes.single, lessThan(4700000));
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

  group('SampleRateEstimator ventanas disjuntas (B-1)', () {
    int tAt(int block, int rate, [int size = 1024]) =>
        (block * size * 1000000 / rate).round();

    test('B: pre-buffer de 250 ms en la 2a llegada a 44100 no corrige', () {
      final e = SampleRateEstimator(nominalRate: 44100);
      e.addSamples(sampleCount: 1024, nowMicros: 0);
      e.addSamples(sampleCount: (0.25 * 44100).round(), nowMicros: 23000);
      for (int i = 1; i < 600; i++) {
        e.addSamples(sampleCount: 1024, nowMicros: 23220 + tAt(i, 44100));
      }
      expect(e.effectiveRate, 44100);
      expect(e.isSettled, isTrue);
    });

    // Atasco unico de [stallMicros] con 8 % de muestras perdidas en una
    // captura legitima a 48000 Hz; devuelve el estimador tras 12 s.
    SampleRateEstimator stallScenario(
      int stallMicros, {
      int requiredAgreementsProbe = 0,
    }) {
      final e = SampleRateEstimator(nominalRate: 48000);
      int t = 0;
      for (int i = 0; i < 47; i++) {
        t = tAt(i, 48000);
        e.addSamples(sampleCount: 1024, nowMicros: t);
      }
      t += stallMicros;
      e.addSamples(
        sampleCount: (stallMicros * 48000 / 1e6 * 0.92).round(),
        nowMicros: t,
      );
      for (int i = 0; i < 600; i++) {
        t += tAt(1, 48000);
        e.addSamples(sampleCount: 1024, nowMicros: t);
      }
      return e;
    }

    test('A/G: un unico atasco de 4.3 s y 5 s con perdida no fija 44100', () {
      for (final stall in <int>[4300000, 5000000, 2500000]) {
        final e = stallScenario(stall);
        expect(e.effectiveRate, 48000, reason: 'atasco $stall us');
      }
    });

    test('un bloque con elapsed >= 2 puntos de control evalua uno solo', () {
      final e = SampleRateEstimator(nominalRate: 48000);
      e.addSamples(sampleCount: 1024, nowMicros: 0);
      e.addSamples(sampleCount: 1024, nowMicros: 600000); // fija t_a
      // Llega tras 5 s con la tasa exacta de 44100: un solo punto de control.
      e.addSamples(sampleCount: 5 * 44100, nowMicros: 5600000);
      expect(e.effectiveRate, 48000);
      expect(e.isSettled, isFalse);
      // Segunda ventana disjunta con 44100: recien aqui se confirma.
      var changed = false;
      for (int i = 1; i <= 100; i++) {
        changed |= e.addSamples(
          sampleCount: 1024,
          nowMicros: 5600000 + tAt(i, 44100),
        );
      }
      expect(changed, isTrue);
      expect(e.effectiveRate, 44100);
    });

    test('rafagas de 8 bloques a 16000 y nominal 24000 no se corrigen', () {
      var e = SampleRateEstimator(nominalRate: 16000);
      for (int k = 0; k < 60; k++) {
        e.addSamples(sampleCount: 8192, nowMicros: tAt(k, 16000, 8192));
      }
      expect(e.effectiveRate, 16000);

      e = SampleRateEstimator(nominalRate: 24000);
      for (int i = 0; i < 400; i++) {
        e.addSamples(sampleCount: 1024, nowMicros: tAt(i, 24000));
      }
      expect(e.effectiveRate, 24000);
    });

    test('44100 con jitter normal de entrega (+-1 bloque) no se corrige', () {
      final e = SampleRateEstimator(nominalRate: 44100);
      final rng = math.Random(7);
      for (int i = 0; i < 800; i++) {
        final jitter = ((rng.nextDouble() - 0.5) * 2 * 23220).round();
        e.addSamples(sampleCount: 1024, nowMicros: tAt(i, 44100) + jitter);
      }
      expect(e.effectiveRate, 44100);
    });

    test('estancamiento que cruza el segundo punto de control no corrige', () {
      // 4 s de captura a 44100 con un estancamiento de 120 ms por segundo
      // dentro de cada ventana de 2 s no puede producir dos ventanas iguales.
      final e = SampleRateEstimator(nominalRate: 44100);
      int t = 0;
      for (int i = 0; i <= 350; i++) {
        t = tAt(i, 44100);
        if (i >= 100) t += 120000;
        e.addSamples(sampleCount: 1024, nowMicros: t);
      }
      expect(e.effectiveRate, 44100);
    });

    test(
      'la ventana con atasco ajusta a otro candidato: solo la 2a confirmacion lo evita',
      () {
        // Con 2 confirmaciones el atasco no corrige (arriba). Con 1, la medida
        // aislada del atasco (44160 Hz -> 44100) bastaria para corregir mal.
        expect(SampleRateEstimator.requiredConsecutiveAgreements, 2);
        final e = stallScenario(4300000);
        expect(e.effectiveRate, 48000);
        // La ventana con el atasco SI ajusta a un candidato distinto: la unica
        // defensa es la segunda confirmacion.
        final measured = (4.3 * 48000 * 0.92 + 24000) / 4.8 * 1.0;
        expect(SampleRateEstimator.snapToStandardRate(measured), 44100);
      },
    );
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
