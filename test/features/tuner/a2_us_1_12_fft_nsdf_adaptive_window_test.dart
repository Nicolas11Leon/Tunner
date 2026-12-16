import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/ffi/native_dsp_ffi_bridge.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/instrument_acoustic_filter.dart';
import 'package:tunner/features/tuner/domain/mcleod_pitch_method.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';
import 'package:tunner/features/tuner/domain/tuner_dsp_constants.dart';

import '../../golden_acoustic/acoustic_signal_generator.dart';

String _resolveBuiltNativeLibraryPath() {
  final root = Directory.current.path;
  final sep = Platform.pathSeparator;
  if (Platform.isLinux) {
    return '$root${sep}build${sep}native${sep}libtunner_dsp.so';
  }
  if (Platform.isMacOS) {
    return '$root${sep}build${sep}native${sep}libtunner_dsp.dylib';
  }
  if (Platform.isWindows) {
    final releasePath =
        '$root${sep}build${sep}native${sep}Release${sep}tunner_dsp.dll';
    if (File(releasePath).existsSync()) {
      return releasePath;
    }
    return '$root${sep}build${sep}native${sep}tunner_dsp.dll';
  }
  throw UnsupportedError('Plataforma no soportada para FFI nativo de prueba');
}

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

class _FakeInputEngine implements IStudioAudioInputEngine {
  @override
  final int effectiveSampleRate;
  bool _capturing = false;
  final StreamController<AudioPcmFrame> frames =
      StreamController<AudioPcmFrame>.broadcast();
  final StreamController<double> _rms = StreamController<double>.broadcast();
  final StreamController<double> _peak = StreamController<double>.broadcast();

  _FakeInputEngine({this.effectiveSampleRate = 48000});

  void emitTone({
    required double frequencyHz,
    required int rate,
    int blocks = 12,
    int blockSamples = 512,
    int startSample = 0,
  }) {
    for (int b = 0; b < blocks; b++) {
      frames.add(
        AudioPcmFrame.fromPcm16Bytes(
          bytes: _pcmTone(
            frequencyHz: frequencyHz,
            sampleRate: rate,
            sampleCount: blockSamples,
            startSample: startSample + (b * blockSamples),
          ),
          sampleRate: rate,
        ),
      );
    }
  }

  @override
  AudioDeviceEntity? get currentDevice => AudioDeviceEntity.systemDefault();

  @override
  bool get isCapturing => _capturing;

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

  group('A2-US-1.12: Wiener-Khinchin FFT NSDF (C FFI vs Pure Dart)', () {
    late NativeDspFfiBridge nativeBridge;

    setUpAll(() {
      final path = _resolveBuiltNativeLibraryPath();
      expect(
        File(path).existsSync(),
        isTrue,
        reason: 'Se requiere build/native/libtunner_dsp compilado.',
      );
      nativeBridge = NativeDspFfiBridge(customLibraryPath: path);
    });

    tearDownAll(() {
      nativeBridge.dispose();
    });

    test(
      'Pure Dart FFT NSDF y C FFI FFT NSDF coinciden con O(N*L) directo (< 1e-10)',
      () {
        expect(nativeBridge.isNativeAvailable, isTrue);
        const generator = AcousticSignalGenerator();
        final scratchDirect = McleodScratch();
        final scratchDartFft = McleodScratch();
        final scratchNativeFft = McleodScratch();

        for (final entry in <({int n, int fs, double f0})>[
          (n: 2048, fs: 44100, f0: 82.41),
          (n: 4096, fs: 44100, f0: 27.5),
          (n: 2048, fs: 48000, f0: 440.0),
          (n: 4096, fs: 48000, f0: 2959.96),
          (n: 8192, fs: 96000, f0: 27.5),
        ]) {
          final samples = generator.harmonicSeriesInverseSqrtH(
            frequencyHz: entry.f0,
            sampleRate: entry.fs,
            sampleCount: entry.n,
          );
          final maxLag = math.min((entry.fs / 25.0).ceil(), entry.n - 2);

          final direct = McleodPitchMethod.computeNsdfDirect(
            samples,
            maxLag,
            scratch: scratchDirect,
          );
          final dartFft = McleodPitchMethod.computeNsdf(
            samples,
            maxLag,
            scratch: scratchDartFft,
          );
          final nativeFft = McleodPitchMethod.computeNsdf(
            samples,
            maxLag,
            bridge: nativeBridge,
            scratch: scratchNativeFft,
          );

          expect(dartFft.length, direct.length);
          expect(nativeFft.length, direct.length);
          expect(nativeFft[0], 1.0);
          expect(dartFft[0], 1.0);

          for (int tau = 0; tau <= maxLag; tau++) {
            expect(
              dartFft[tau],
              closeTo(direct[tau], 1e-10),
              reason: 'Dart FFT diverge en tau=$tau (${entry.n}@${entry.fs})',
            );
            expect(
              nativeFft[tau],
              closeTo(dartFft[tau], 1e-10),
              reason: 'C FFI FFT diverge en tau=$tau (${entry.n}@${entry.fs})',
            );
          }
        }
      },
    );

    test(
      'McleodScratch reutiliza buffers FFT sin realocaciones en regimen estacionario',
      () {
        final scratch = McleodScratch()..ensureCapacity(4096);
        final fftReId = scratch.fftRe;
        final fftImId = scratch.fftIm;
        final powerId = scratch.fftPowerHalf;
        final nsdfId = scratch.nsdf;

        final samples = const AcousticSignalGenerator().pureSine(
          frequencyHz: 440.0,
          sampleRate: 48000,
          sampleCount: 4096,
        );
        const mpm = McleodPitchMethod();
        for (int i = 0; i < 25; i++) {
          mpm.estimatePitch(samples, sampleRate: 48000, scratch: scratch);
        }

        expect(identical(scratch.fftRe, fftReId), isTrue);
        expect(identical(scratch.fftIm, fftImId), isTrue);
        expect(identical(scratch.fftPowerHalf, powerId), isTrue);
        expect(identical(scratch.nsdf, nsdfId), isTrue);
      },
    );

    test(
      'PitchDetectorService usa C FFI dentro del Isolate DSP cuando se provee libreria y cae a Dart FFT si falta',
      () async {
        final nativeEngine = _FakeInputEngine(effectiveSampleRate: 48000);
        final nativeService = PitchDetectorService(
          inputEngine: nativeEngine,
          nativeLibraryPath: _resolveBuiltNativeLibraryPath(),
        );
        addTearDown(nativeService.dispose);

        final nativePitches = <double>[];
        nativeService.onPitchDetected = nativePitches.add;
        await nativeService.startRecording(sampleRate: 48000);
        nativeEngine.emitTone(
          frequencyHz: 440.0,
          rate: 48000,
          blocks: 16,
          blockSamples: 512,
        );
        await _waitFor(() => nativePitches.isNotEmpty);
        expect(nativeService.workerUsingNativeDsp, isTrue);
        expect(centsError(nativePitches.last, 440.0).abs(), lessThan(1.0));

        // Sin libreria nativa configurada (CWD ignorado segun A2-US-0.8),
        // el worker cae limpiamente a Pure Dart FFT NSDF.
        final fallbackEngine = _FakeInputEngine(effectiveSampleRate: 48000);
        final fallbackService = PitchDetectorService(
          inputEngine: fallbackEngine,
        );
        addTearDown(fallbackService.dispose);

        final fallbackPitches = <double>[];
        fallbackService.onPitchDetected = fallbackPitches.add;
        await fallbackService.startRecording(sampleRate: 48000);
        fallbackEngine.emitTone(
          frequencyHz: 440.0,
          rate: 48000,
          blocks: 16,
          blockSamples: 512,
        );
        await _waitFor(() => fallbackPitches.isNotEmpty);
        expect(fallbackService.workerUsingNativeDsp, isFalse);
        expect(centsError(fallbackPitches.last, 440.0).abs(), lessThan(1.0));
      },
    );
  });

  group('A2-US-1.12: Ventana adaptativa y hop 256-512', () {
    test(
      'Dimensiona 2048 para guitarra/voz (>= 55 Hz) y 4096 bajo 55 Hz (bajo/contrabajo/piano A0)',
      () {
        for (final fs in const <int>[44100, 48000]) {
          expect(
            TunerDspConstants.analysisWindowSamples(fs, minFrequencyHz: 82.41),
            2048,
            reason: 'Guitarra @ $fs Hz',
          );
          expect(
            TunerDspConstants.analysisWindowSamples(fs, minFrequencyHz: 65.0),
            2048,
            reason: 'Voz @ $fs Hz',
          );
          expect(
            TunerDspConstants.analysisWindowSamples(fs, minFrequencyHz: 41.20),
            4096,
            reason: 'Bajo electrico @ $fs Hz',
          );
          expect(
            TunerDspConstants.analysisWindowSamples(fs, minFrequencyHz: 30.87),
            4096,
            reason: 'Contrabajo @ $fs Hz',
          );
          expect(
            TunerDspConstants.analysisWindowSamples(fs, minFrequencyHz: 27.5),
            4096,
            reason: 'Piano A0 @ $fs Hz',
          );
        }

        expect(TunerDspConstants.realtimeHopSamples(1024), 256);
        expect(TunerDspConstants.realtimeHopSamples(2048), 512);
        expect(TunerDspConstants.realtimeHopSamples(4096), 512);
        expect(TunerDspConstants.realtimeHopSamples(8192), 512);
      },
    );

    test(
      'PitchAnalysisPipeline adapta ventana y hop al instrumento sin realocar si el tamano no cambia',
      () {
        final pipeline = PitchAnalysisPipeline(sampleRate: 48000);
        expect(pipeline.windowSize, 4096);
        expect(pipeline.hopSize, 512);

        // Guitarra (82.41 Hz) -> ventana 2048, hop 512.
        pipeline.applyInstrumentFilter(
          InstrumentAcousticFilterConfig.forInstrument(
            minFrequencyHz: 82.41,
            maxFrequencyHz: 1174.66,
          ),
        );
        expect(pipeline.windowSize, 2048);
        expect(pipeline.hopSize, 512);
        final guitarBuffer = pipeline.slidingBufferIdentity;

        // Flauta (261.63 Hz) -> tambien 2048, no debe realocar _sliding.
        pipeline.applyInstrumentFilter(
          InstrumentAcousticFilterConfig.forInstrument(
            minFrequencyHz: 261.63,
            maxFrequencyHz: 2093.0,
          ),
        );
        expect(pipeline.windowSize, 2048);
        expect(identical(pipeline.slidingBufferIdentity, guitarBuffer), isTrue);

        // Voz (65 Hz con modo universal adaptativo) -> ventana 2048.
        pipeline.applyInstrumentFilter(
          InstrumentAcousticFilterConfig.universal(
            enabled: true,
            adaptiveWindowMinFrequencyHz: 65.0,
          ),
        );
        expect(pipeline.windowSize, 2048);
        expect(pipeline.hopSize, 512);

        // Bajo electrico (41.20 Hz < 55 Hz) -> ventana 4096, hop 512.
        pipeline.applyInstrumentFilter(
          InstrumentAcousticFilterConfig.forInstrument(
            minFrequencyHz: 41.20,
            maxFrequencyHz: 392.0,
          ),
        );
        expect(pipeline.windowSize, 4096);
        expect(pipeline.hopSize, 512);

        // Verifica precision en E2 (82.41 Hz) con ventana 2048 y A0 (27.5 Hz) con 4096.
        pipeline.applyInstrumentFilter(
          InstrumentAcousticFilterConfig.forInstrument(
            minFrequencyHz: 82.41,
            maxFrequencyHz: 1174.66,
          ),
        );
        double? guitarPitch;
        for (int b = 0; b < 8; b++) {
          final out = pipeline.processPcm16(
            _pcmTone(
              frequencyHz: 82.41,
              sampleRate: 48000,
              sampleCount: 512,
              startSample: b * 512,
            ),
          );
          if (out?.confirmedPitchHz != null) {
            guitarPitch = out!.confirmedPitchHz;
          }
        }
        expect(guitarPitch, isNotNull);
        expect(centsError(guitarPitch!, 82.41).abs(), lessThan(1.0));
      },
    );
  });

  group('A2-US-1.12: Politica de descarte de backlog', () {
    test(
      'Descarta frames viejos en cola cuando el worker va atrasado y conserva latencia real',
      () async {
        final engine = _FakeInputEngine(effectiveSampleRate: 48000);
        // Un microsegundo deja que el primer frame ocupe el worker y hace que
        // los siguientes de la ráfaga excedan el presupuesto de antigüedad,
        // incluso en runners rápidos. La política se verifica en el productor.
        final service = PitchDetectorService(
          inputEngine: engine,
          maxBacklogFrameAge: const Duration(microseconds: 1),
          maxInFlightBacklogFrames: 1,
        );
        addTearDown(service.dispose);

        await service.startRecording(sampleRate: 48000);

        // Emitir la ráfaga en un mismo turno mantiene el primer frame en vuelo
        // mientras el productor comprueba la edad de los frames posteriores.
        engine.emitTone(
          frequencyHz: 440.0,
          rate: 48000,
          blocks: 24,
          blockSamples: 512,
          startSample: 0,
        );

        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(service.droppedBacklogFrames, greaterThan(0));

        // Tras vaciarse la rafaga, cuadros frescos a ritmo normal siguen detectandose.
        final freshEngine = _FakeInputEngine(effectiveSampleRate: 48000);
        final serviceFresh = PitchDetectorService(inputEngine: freshEngine);
        addTearDown(serviceFresh.dispose);
        final pitches = <double>[];
        serviceFresh.onPitchDetected = pitches.add;
        await serviceFresh.startRecording(sampleRate: 48000);
        for (int b = 0; b < 12; b++) {
          freshEngine.emitTone(
            frequencyHz: 440.0,
            rate: 48000,
            blocks: 1,
            blockSamples: 512,
            startSample: b * 512,
          );
          await Future<void>.delayed(const Duration(milliseconds: 12));
        }
        await _waitFor(() => pitches.isNotEmpty);
        expect(serviceFresh.droppedBacklogFrames, 0);
      },
    );

    test(
      'Worker descarta directamente mensajes con marca temporal vencida',
      () async {
        final engine = _FakeInputEngine(effectiveSampleRate: 48000);
        final service = PitchDetectorService(
          inputEngine: engine,
          maxBacklogFrameAge: const Duration(microseconds: 1),
          maxInFlightBacklogFrames: 1,
        );
        addTearDown(service.dispose);
        await service.startRecording(sampleRate: 48000);

        engine.emitTone(frequencyHz: 440.0, rate: 48000, blocks: 8);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(service.droppedBacklogFrames, greaterThan(0));
      },
    );
  });

  group('A2-US-1.12: Refinamiento espectral > 2 kHz (DSP-02)', () {
    test(
      'Corrige sesgo DSP-02 en F#7 y B7 @ 48 kHz (harmonicInverseSqrtH) y C8 @ 44.1/48 kHz',
      () {
        const generator = AcousticSignalGenerator();
        final path = _resolveBuiltNativeLibraryPath();
        final nativeBridge = NativeDspFfiBridge(customLibraryPath: path);
        addTearDown(nativeBridge.dispose);

        for (final mpm in <McleodPitchMethod>[
          const McleodPitchMethod(),
          McleodPitchMethod(bridge: nativeBridge),
        ]) {
          for (final sampleRate in const <int>[44100, 48000]) {
            for (final midi in const <int>[102, 107, 108]) {
              // 102=F#7 (2959.96 Hz), 107=B7 (3951.07 Hz), 108=C8 (4186.01 Hz)
              final f0 = AcousticSignalGenerator.midiToFrequencyHz(midi);
              final signal = generator.harmonicSeriesInverseSqrtH(
                frequencyHz: f0,
                sampleRate: sampleRate,
                sampleCount: 4096,
              );
              final res = mpm.estimatePitch(signal, sampleRate: sampleRate);
              expect(res.pitched, isTrue);
              expect(
                centsError(res.pitchHz, f0).abs(),
                lessThan(3.0),
                reason:
                    'sr=$sampleRate midi=$midi native=${mpm.bridge != null} got=${res.pitchHz} expected=$f0',
              );
            }
          }
        }
      },
    );
  });
}
