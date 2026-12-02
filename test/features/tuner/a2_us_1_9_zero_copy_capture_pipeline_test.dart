import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';
import 'package:tunner/features/tuner/domain/pcm16_chunk_decoder.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';
import 'package:tunner/features/tuner/domain/tuner_dsp_constants.dart';

import '../../golden_acoustic/acoustic_signal_generator.dart';

/// Genera [sampleCount] muestras PCM16 little-endian de una senoide pura.
Uint8List _pcmTone({
  required double frequencyHz,
  required int sampleRate,
  required int sampleCount,
  int startSample = 0,
  double amplitude = 0.6,
}) {
  final bytes = Uint8List(sampleCount * 2);
  final bd = ByteData.sublistView(bytes);
  for (int i = 0; i < sampleCount; i++) {
    final v =
        (amplitude *
                math.sin(
                  2.0 * math.pi * frequencyHz * (startSample + i) / sampleRate,
                ) *
                32767.0)
            .round();
    bd.setInt16(i * 2, v, Endian.little);
  }
  return bytes;
}

/// Motor falso con frecuencia efectiva configurable y emision manual.
class _RateEngine implements IStudioAudioInputEngine {
  int effective;
  int requestedRate = 0;
  bool _capturing = false;
  final StreamController<AudioPcmFrame> frames =
      StreamController<AudioPcmFrame>.broadcast();
  final StreamController<double> _rms = StreamController<double>.broadcast();
  final StreamController<double> _peak = StreamController<double>.broadcast();

  _RateEngine({required this.effective});

  /// Emite [blocks] bloques de 1024 muestras de un tono, con la frecuencia de
  /// muestreo [rate] declarada en cada cuadro.
  void emitTone({
    required double frequencyHz,
    required int rate,
    int blocks = 12,
    int blockSamples = 1024,
    int startBlock = 0,
  }) {
    for (int b = 0; b < blocks; b++) {
      frames.add(
        AudioPcmFrame.fromPcm16Bytes(
          bytes: _pcmTone(
            frequencyHz: frequencyHz,
            sampleRate: rate,
            sampleCount: blockSamples,
            startSample: (startBlock + b) * blockSamples,
          ),
          sampleRate: rate,
        ),
      );
    }
  }

  @override
  int get effectiveSampleRate => effective;

  @override
  bool get isCapturing => _capturing;

  @override
  AudioDeviceEntity? get currentDevice => AudioDeviceEntity.systemDefault();

  @override
  Stream<AudioPcmFrame> get pcmFrameStream => frames.stream;

  @override
  Stream<double> get rmsDbStream => _rms.stream;

  @override
  Stream<double> get peakDbStream => _peak.stream;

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
    requestedRate = sampleRate;
    _capturing = true;
  }

  @override
  Future<void> stopCapture() async {
    _capturing = false;
  }

  @override
  void dispose() {
    unawaited(frames.close());
    unawaited(_rms.close());
    unawaited(_peak.close());
  }
}

/// Worker de observacion: informa por el canal RMS de la ruta del servicio.
/// - `int` (frecuencia efectiva) -> `{'rms': rate}`
/// - bloque como TransferableTypedData -> `{'clarity': 1.0}`
/// - bloque como Uint8List/List crudo (copia estructurada) -> `{'clarity': -1.0}`
/// - primer byte 0xFE -> excepcion fatal para forzar el reinicio.
void _observerWorker(SendPort toMain) {
  final port = ReceivePort();
  toMain.send(port.sendPort);
  port.listen((dynamic message) {
    if (message is int) {
      toMain.send(<String, dynamic>{'rms': message.toDouble()});
    } else if (message is TransferableTypedData) {
      final bytes = message.materialize().asUint8List();
      if (bytes.isNotEmpty && bytes[0] == 0xFE) {
        throw StateError('Caida simulada del worker DSP');
      }
      toMain.send(<String, dynamic>{'clarity': 1.0});
    } else if (message is Uint8List) {
      toMain.send(<String, dynamic>{'clarity': -1.0});
    }
  });
}

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Condicion no alcanzada en $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Constantes DSP derivadas (A2-US-1.9)', () {
    test('la ventana N coincide con la derivacion 2.25 periodos de A0', () {
      expect(TunerDspConstants.analysisWindowSamples(16000), 2048);
      expect(TunerDspConstants.analysisWindowSamples(44100), 4096);
      expect(TunerDspConstants.analysisWindowSamples(48000), 4096);
      expect(TunerDspConstants.analysisWindowSamples(96000), 8192);
      for (final fs in AcousticSignalGenerator.standardSampleRates) {
        expect(
          TunerDspConstants.analysisWindowSamples(fs),
          AcousticSignalGenerator.windowSizeForSampleRate(fs),
        );
      }
    });

    test('toda ventana contiene al menos 2.25 periodos de A0', () {
      for (final fs in <int>[8000, 16000, 22050, 44100, 48000, 96000]) {
        final n = TunerDspConstants.analysisWindowSamples(fs);
        final periods = n * TunerDspConstants.lowestFundamentalHz / fs;
        expect(periods, greaterThanOrEqualTo(2.25), reason: 'fs=$fs');
      }
    });

    test('hop = N/4 y primera estimacion = N/2 reproducen 1024 y 2048', () {
      expect(TunerDspConstants.hopSamples(4096), 1024);
      expect(TunerDspConstants.firstEstimateSamples(4096), 2048);
      expect(TunerDspConstants.samplesToMs(2048, 44100), closeTo(46.4, 0.05));
      expect(TunerDspConstants.samplesToMs(4096, 44100), closeTo(92.9, 0.05));
      expect(TunerDspConstants.samplesToMs(4096, 48000), closeTo(85.3, 0.05));
    });

    test('minClarity 0.65 equivale a SNR +2.69 dB (NSDF = 1/(1+Np/S))', () {
      expect(TunerDspConstants.workerMinClarity, 0.65);
      expect(
        TunerDspConstants.clarityToSnrDb(TunerDspConstants.workerMinClarity),
        closeTo(2.69, 0.01),
      );
    });

    test('asumir 44100 sobre una captura real de 48000 desplaza 146 cents', () {
      expect(
        TunerDspConstants.sampleRateMismatchCents(
          assumedRate: 44100,
          actualRate: 48000,
        ),
        closeTo(-146.0, 1.0),
      );
    });
  });

  group('Pcm16ChunkDecoder (scratch preasignado y byte pendiente)', () {
    test('divisiones impares equivalen a decodificar el flujo completo', () {
      final full = _pcmTone(
        frequencyHz: 330.0,
        sampleRate: 44100,
        sampleCount: 2000,
      );
      final expected = McleodPitchMethod.convertPcm16BytesToFloats(full);

      final decoder = Pcm16ChunkDecoder();
      final out = <double>[];
      // Cortes en posiciones 3, 1004, 1005, 2999 y el resto.
      final cuts = <int>[0, 3, 1004, 1005, 2999, full.length];
      for (int i = 0; i + 1 < cuts.length; i++) {
        out.addAll(
          decoder.decode(Uint8List.sublistView(full, cuts[i], cuts[i + 1])),
        );
      }
      expect(out, hasLength(expected.length));
      for (int i = 0; i < expected.length; i++) {
        expect(out[i], expected[i], reason: 'muestra $i');
      }
      expect(decoder.hasLeftoverByte, isFalse);
    });

    test('el buffer de trabajo se reutiliza entre bloques (sin reservas)', () {
      final decoder = Pcm16ChunkDecoder(initialCapacitySamples: 4096);
      final identity = decoder.scratchIdentity;
      final block = _pcmTone(
        frequencyHz: 440.0,
        sampleRate: 48000,
        sampleCount: 1024,
      );
      for (int i = 0; i < 100; i++) {
        decoder.decode(block);
      }
      expect(identical(decoder.scratchIdentity, identity), isTrue);
      expect(decoder.capacity, 4096);
    });

    test('bytes con signo se decodifican como int16 little-endian', () {
      final decoder = Pcm16ChunkDecoder();
      // 0x8000 = -32768 -> -1.0 ; 0x7FFF = 32767 ; byte pendiente cruza bloque.
      final first = decoder.decode(Uint8List.fromList([0x00, 0x80, 0xFF]));
      expect(first.toList(), [-1.0]);
      final second = decoder.decode(Uint8List.fromList([0x7F]));
      expect(second.toList(), [32767 / 32768.0]);
    });
  });

  group('McleodPitchMethod con scratch', () {
    test('produce resultados identicos con y sin scratch', () {
      const mpm = McleodPitchMethod(minClarity: 0.65);
      final scratch = McleodScratch();
      for (final fs in <int>[16000, 44100, 48000]) {
        final n = TunerDspConstants.analysisWindowSamples(fs);
        for (final f0 in <double>[82.41, 440.0, 1318.51]) {
          final samples = McleodPitchMethod.convertPcm16BytesToFloats(
            _pcmTone(frequencyHz: f0, sampleRate: fs, sampleCount: n),
          );
          final a = mpm.estimatePitch(samples, sampleRate: fs);
          final b = mpm.estimatePitch(
            samples,
            sampleRate: fs,
            scratch: scratch,
          );
          expect(b.pitchHz, a.pitchHz, reason: 'fs=$fs f0=$f0');
          expect(b.clarity, a.clarity);
          expect(b.rms, a.rms);
        }
      }
    });

    test('el scratch no se reasigna en regimen estacionario', () {
      const mpm = McleodPitchMethod(minClarity: 0.65);
      final scratch = McleodScratch()..ensureCapacity(4096);
      final nsdfBuffer = scratch.nsdf;
      final peaks = scratch.peakLags;
      final samples = McleodPitchMethod.convertPcm16BytesToFloats(
        _pcmTone(frequencyHz: 220.0, sampleRate: 44100, sampleCount: 4096),
      );
      for (int i = 0; i < 20; i++) {
        mpm.estimatePitch(samples, sampleRate: 44100, scratch: scratch);
      }
      expect(identical(scratch.nsdf, nsdfBuffer), isTrue);
      expect(identical(scratch.peakLags, peaks), isTrue);
      expect(scratch.capacity, 4096);
    });
  });

  group('PitchAnalysisPipeline: exactitud en cents por frecuencia efectiva', () {
    double centsOf(double measured, double expected) =>
        1200.0 * math.log(measured / expected) / math.ln2;

    for (final fs in <int>[16000, 44100, 48000]) {
      for (final f0 in <double>[82.41, 261.63, 440.0, 1046.5]) {
        test('tono ${f0}Hz a ${fs}Hz con error < 1 cent', () {
          final pipeline = PitchAnalysisPipeline();
          pipeline.setSampleRate(fs);
          double? last;
          for (int b = 0; b < 16; b++) {
            final out = pipeline.processPcm16(
              _pcmTone(
                frequencyHz: f0,
                sampleRate: fs,
                sampleCount: 1024,
                startSample: b * 1024,
              ),
            );
            if (out?.confirmedPitchHz != null) last = out!.confirmedPitchHz;
          }
          expect(last, isNotNull);
          expect(centsOf(last!, f0).abs(), lessThan(1.0));
        });
      }
    }

    test('A0 (27.5 Hz) se resuelve a 44100 y 48000 Hz con error < 1 cent', () {
      for (final fs in <int>[44100, 48000]) {
        final pipeline = PitchAnalysisPipeline()..setSampleRate(fs);
        double? last;
        for (int b = 0; b < 24; b++) {
          final out = pipeline.processPcm16(
            _pcmTone(
              frequencyHz: 27.5,
              sampleRate: fs,
              sampleCount: 1024,
              startSample: b * 1024,
            ),
          );
          if (out?.confirmedPitchHz != null) last = out!.confirmedPitchHz;
        }
        expect(last, isNotNull, reason: 'fs=$fs');
        expect(centsOf(last!, 27.5).abs(), lessThan(1.0), reason: 'fs=$fs');
      }
    });

    test('A0 a 96 kHz exige ventana 8192 (derivada de fs) y es exacto', () {
      final pipeline = PitchAnalysisPipeline()..setSampleRate(96000);
      expect(pipeline.windowSize, 8192);
      double? last;
      for (int b = 0; b < 40; b++) {
        final out = pipeline.processPcm16(
          _pcmTone(
            frequencyHz: 27.5,
            sampleRate: 96000,
            sampleCount: 2048,
            startSample: b * 2048,
          ),
        );
        if (out?.confirmedPitchHz != null) last = out!.confirmedPitchHz;
      }
      expect(last, isNotNull);
      expect(centsOf(last!, 27.5).abs(), lessThan(1.0));
    });

    test(
      'ignorar la frecuencia efectiva desplaza el tono 146 cents (sin el arreglo)',
      () {
        // Captura real a 48000 Hz analizada asumiendo 44100 Hz (comportamiento previo).
        final assumed = PitchAnalysisPipeline();
        final effective = PitchAnalysisPipeline()..setSampleRate(48000);
        double? wrong;
        double? right;
        for (int b = 0; b < 16; b++) {
          final block = _pcmTone(
            frequencyHz: 440.0,
            sampleRate: 48000,
            sampleCount: 1024,
            startSample: b * 1024,
          );
          wrong = assumed.processPcm16(block)?.confirmedPitchHz ?? wrong;
          right = effective.processPcm16(block)?.confirmedPitchHz ?? right;
        }
        expect(centsOf(wrong!, 440.0), closeTo(-146.0, 3.0));
        expect(centsOf(right!, 440.0).abs(), lessThan(1.0));
      },
    );

    test('los buffers del pipeline se reutilizan en regimen estacionario', () {
      final pipeline = PitchAnalysisPipeline()..setSampleRate(48000);
      final sliding = pipeline.slidingBufferIdentity;
      final decoder = pipeline.decoderScratchIdentity;
      final mpm = pipeline.mpmScratchIdentity;
      for (int b = 0; b < 60; b++) {
        pipeline.processPcm16(
          _pcmTone(
            frequencyHz: 440.0,
            sampleRate: 48000,
            sampleCount: 1024,
            startSample: b * 1024,
          ),
        );
      }
      expect(identical(pipeline.slidingBufferIdentity, sliding), isTrue);
      expect(identical(pipeline.decoderScratchIdentity, decoder), isTrue);
      expect(identical(pipeline.mpmScratchIdentity, mpm), isTrue);
    });

    test('un bloque impar de bytes no pierde alineacion ni tono', () {
      final pipeline = PitchAnalysisPipeline();
      final full = _pcmTone(
        frequencyHz: 440.0,
        sampleRate: 44100,
        sampleCount: 16 * 1024,
      );
      double? last;
      int pos = 0;
      while (pos < full.length) {
        final end = math.min(pos + 1501, full.length); // bloques impares
        final out = pipeline.processPcm16(
          Uint8List.sublistView(full, pos, end),
        );
        if (out?.confirmedPitchHz != null) last = out!.confirmedPitchHz;
        pos = end;
      }
      expect(last, isNotNull);
      expect(centsOf(last!, 440.0).abs(), lessThan(1.0));
    });
  });

  group('PitchDetectorService: frecuencia efectiva y ruta sin copias', () {
    test(
      'el worker real mide el tono con la frecuencia efectiva (48000), no la solicitada (44100)',
      () async {
        final engine = _RateEngine(effective: 48000);
        final service = PitchDetectorService(inputEngine: engine);
        addTearDown(service.dispose);

        final pitches = <double>[];
        final windows = <List<double>>[];
        service.onPitchDetected = pitches.add;
        service.onAudioWindowCaptured = windows.add;

        await service.startRecording(sampleRate: 44100);
        expect(engine.requestedRate, 44100);
        expect(service.effectiveSampleRate, 48000);

        engine.emitTone(frequencyHz: 440.0, rate: 48000, blocks: 16);
        await _waitFor(() => pitches.length >= 3);

        final cents = 1200.0 * math.log(pitches.last / 440.0) / math.ln2;
        expect(cents.abs(), lessThan(1.0));
        expect(windows, isNotEmpty);
        expect(windows.last.length, TunerDspConstants.telemetryWindowSamples);
        expect(windows.last, isA<Float64List>());
      },
    );

    test(
      '16000 Hz efectivos: el worker ajusta ventana y reporta exactitud',
      () async {
        final engine = _RateEngine(effective: 16000);
        final service = PitchDetectorService(inputEngine: engine);
        addTearDown(service.dispose);

        final pitches = <double>[];
        service.onPitchDetected = pitches.add;
        await service.startRecording(sampleRate: 16000);
        engine.emitTone(frequencyHz: 220.0, rate: 16000, blocks: 16);
        await _waitFor(() => pitches.length >= 3);
        final cents = 1200.0 * math.log(pitches.last / 220.0) / math.ln2;
        expect(cents.abs(), lessThan(1.0));
      },
    );

    test(
      'un cambio de frecuencia en los cuadros llega al worker antes del bloque siguiente',
      () async {
        final engine = _RateEngine(effective: 44100);
        final service = PitchDetectorService(
          inputEngine: engine,
          workerEntryPointOverride: _observerWorker,
        );
        addTearDown(service.dispose);

        final rates = <double>[];
        service.onRmsLevelChanged = rates.add;
        await service.startRecording(sampleRate: 44100);
        // Handshake: la frecuencia inicial es la solicitada/efectiva.
        await _waitFor(() => rates.isNotEmpty);
        expect(rates.first, 44100.0);

        engine.emitTone(frequencyHz: 440.0, rate: 48000, blocks: 2);
        await _waitFor(() => rates.contains(48000.0));
        expect(service.effectiveSampleRate, 48000);
        // Se envia una sola vez por cambio, no por cuadro.
        expect(rates.where((r) => r == 48000.0), hasLength(1));
      },
    );

    test(
      'la entrada al worker usa TransferableTypedData: una copia, ninguna copia estructurada',
      () async {
        final engine = _RateEngine(effective: 44100);
        final service = PitchDetectorService(
          inputEngine: engine,
          workerEntryPointOverride: _observerWorker,
        );
        addTearDown(service.dispose);

        final markers = <double>[];
        service.onClarityDetected = markers.add;
        await service.startRecording();

        const blocks = 10;
        engine.emitTone(frequencyHz: 440.0, rate: 44100, blocks: blocks);
        await _waitFor(() => markers.length >= blocks);

        // Todos los bloques viajaron como TransferableTypedData (+1.0); ninguno
        // como Uint8List copiado por el puerto (-1.0).
        expect(markers.where((m) => m == 1.0), hasLength(blocks));
        expect(markers.where((m) => m == -1.0), isEmpty);
      },
    );

    test(
      'la ruta del afinador no materializa Float32List por cuadro',
      () async {
        final engine = _RateEngine(effective: 44100);
        final service = PitchDetectorService(inputEngine: engine);
        addTearDown(service.dispose);

        final captured = <AudioPcmFrame>[];
        engine.pcmFrameStream.listen(captured.add);
        await service.startRecording();
        engine.emitTone(frequencyHz: 440.0, rate: 44100, blocks: 6);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(captured, hasLength(6));
        expect(captured.where((f) => f.samplesMaterialized), isEmpty);
      },
    );

    test(
      'tras una caida el worker reiniciado recibe la frecuencia efectiva vigente',
      () async {
        final engine = _RateEngine(effective: 48000);
        final service = PitchDetectorService(
          inputEngine: engine,
          workerEntryPointOverride: _observerWorker,
        );
        addTearDown(service.dispose);

        final rates = <double>[];
        final errors = <Object>[];
        service.onRmsLevelChanged = rates.add;
        service.onCaptureError = (e, _) => errors.add(e);

        // Solicitada 44100, efectiva 48000: el handshake debe enviar 48000.
        await service.startRecording(sampleRate: 44100);
        // Handshake: primero la solicitada; tras `startCapture` el servicio
        // reenvia la efectiva (48000) antes del primer bloque.
        await _waitFor(() => rates.length >= 2);
        expect(rates, [44100.0, 48000.0]);

        // Cambio de frecuencia en vuelo a 16000 y luego caida del worker.
        engine.emitTone(frequencyHz: 220.0, rate: 16000, blocks: 1);
        await _waitFor(() => rates.contains(16000.0));
        rates.clear();

        engine.frames.add(
          AudioPcmFrame.fromPcm16Bytes(
            bytes: Uint8List.fromList(<int>[0xFE, 0x00, 0x00, 0x00]),
            sampleRate: 16000,
          ),
        );
        await _waitFor(() => errors.isNotEmpty);

        // El worker reiniciado recibe 16000 (la efectiva vigente), no 44100.
        await _waitFor(() => rates.isNotEmpty);
        expect(rates.first, 16000.0);
        expect(rates, isNot(contains(44100.0)));
      },
    );
  });
}
