import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/features/chord_analyzer/domain/chord_entity.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_chord_recognizer.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

import 'acoustic_signal_generator.dart';

Uint8List _floatsToPcm16(Float64List samples) {
  final bytes = Uint8List(samples.length * 2);
  final bd = ByteData.sublistView(bytes);
  for (int i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767.0).round();
    bd.setInt16(i * 2, v, Endian.little);
  }
  return bytes;
}

class _DeterministicAudioEngine implements IStudioAudioInputEngine {
  @override
  final int effectiveSampleRate;
  bool _capturing = false;
  final StreamController<AudioPcmFrame> _frames =
      StreamController<AudioPcmFrame>.broadcast();
  final StreamController<double> _rms = StreamController<double>.broadcast();
  final StreamController<double> _peak = StreamController<double>.broadcast();

  _DeterministicAudioEngine({required this.effectiveSampleRate});

  void emitSamples(Float64List samples, {int chunkSamples = 1024}) {
    final pcm = _floatsToPcm16(samples);
    for (int offset = 0; offset < pcm.length; offset += chunkSamples * 2) {
      final end = math.min(offset + chunkSamples * 2, pcm.length);
      _frames.add(
        AudioPcmFrame.fromPcm16Bytes(
          bytes: Uint8List.sublistView(pcm, offset, end),
          sampleRate: effectiveSampleRate,
        ),
      );
    }
  }

  @override
  bool get isCapturing => _capturing;

  @override
  AudioDeviceEntity? get currentDevice => AudioDeviceEntity.systemDefault();

  @override
  Stream<AudioPcmFrame> get pcmFrameStream => _frames.stream;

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
    unawaited(_frames.close());
    unawaited(_rms.close());
    unawaited(_peak.close());
  }
}

Future<void> _waitFor(
  bool Function() condition, {
  // El isolate comparte CPU con otros tests y puede tardar al arrancar en CI.
  Duration timeout = const Duration(seconds: 15),
  Duration interval = const Duration(milliseconds: 10),
  void Function()? whileWaiting,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Condition not met within $timeout');
    }
    whileWaiting?.call();
    await Future<void>.delayed(interval);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const generator = AcousticSignalGenerator();

  group(
    'A2-US-1.5 Defect Reproduction & Chord Truth Corpus (DSP-07, UI-03, DSP-22)',
    () {
      test(
        'Defect reproduction: C major with >= 4096 samples yields C major (not C#dim) and works at 48 kHz in DSP Isolate',
        () async {
          final engine = _DeterministicAudioEngine(effectiveSampleRate: 48000);
          final pitchService = PitchDetectorService(inputEngine: engine);
          final vm = TunerViewModel(pitchService: pitchService);
          addTearDown(() async {
            vm.dispose();
            await pitchService.dispose();
            engine.dispose();
          });

          vm.setChordRecognitionActive(true);
          await vm.toggleRecording();

          // Una sola señal de 15 s, lo que dura el plazo de _waitFor: sin
          // trozos repetidos que metan cortes de fase.
          final cMajor48k = generator.generatePolyphonicChord(
            midiNotes: const [60, 64, 67],
            sampleRate: 48000,
            sampleCount: 15 * 48000,
            harmonicWeights: const [1.0, 0.35, 0.15],
          );

          // El acorde suena hasta que se reconoce, como ante un micrófono: el
          // detector descarta a propósito los bloques atrasados. El primer
          // análisis puede dar una triada provisional, así que se espera el
          // resultado esperado.
          var sent = 0;
          await _waitFor(
            () =>
                vm.recognizedChord.symbol == 'C' &&
                vm.recognizedChord.quality == ChordQuality.major,
            // Un bloque de 1024 muestras dura 21,33 ms a 48 kHz. Timer solo
            // cuenta milisegundos enteros: 22 nunca va más rápido que el sonido.
            interval: const Duration(milliseconds: 22),
            whileWaiting: () {
              // Con otro intervalo o plazo la señal podría acabarse antes: se
              // deja de enviar y la espera falla con su propio mensaje.
              if (sent + 1024 > cMajor48k.length) return;
              engine.emitSamples(
                Float64List.sublistView(cMajor48k, sent, sent + 1024),
              );
              sent += 1024;
            },
          );

          expect(vm.recognizedChord.symbol, equals('C'));
          expect(vm.recognizedChord.quality, equals(ChordQuality.major));
          expect(vm.recognizedChord.rootNoteIndex, equals(0));
          expect(vm.effectiveSampleRateHz, equals(48000.0));
          expect(
            vm.polyphonicAnalysisResult.voices.length,
            greaterThanOrEqualTo(3),
          );
        },
      );

      test(
        'PitchAnalysisPipeline classifies C major accurately at 44.1, 48, and 96 kHz with window >= 4096',
        () {
          for (final sr in AcousticSignalGenerator.standardSampleRates) {
            final pipeline = PitchAnalysisPipeline()
              ..setSampleRate(sr)
              ..setChordRecognitionEnabled(true);
            expect(pipeline.spectralWindowSize, greaterThanOrEqualTo(4096));

            final totalSamples =
                pipeline.spectralWindowSize + pipeline.hopSize * 2;
            final chordSamples = generator.generatePolyphonicChord(
              midiNotes: const [60, 64, 67],
              sampleRate: sr,
              sampleCount: totalSamples,
              harmonicWeights: const [1.0, 0.35, 0.15],
            );
            final pcm = _floatsToPcm16(chordSamples);

            ChordEntity? lastChord;
            final chunkBytes = pipeline.hopSize * 2;
            for (int off = 0; off < pcm.length; off += chunkBytes) {
              final end = math.min(off + chunkBytes, pcm.length);
              final out = pipeline.processPcm16(
                Uint8List.sublistView(pcm, off, end),
              );
              if (out?.recognizedChord != null) {
                lastChord = out!.recognizedChord;
              }
            }

            expect(lastChord, isNotNull, reason: 'sampleRate=$sr');
            expect(lastChord!.isRecognized, isTrue, reason: 'sampleRate=$sr');
            expect(lastChord.symbol, equals('C'), reason: 'sampleRate=$sr');
            expect(
              lastChord.quality,
              equals(ChordQuality.major),
              reason: 'sampleRate=$sr',
            );
          }
        },
      );

      test(
        'Root-position triads and 7th chords achieve >= 95% accuracy across 44.1/48/96 kHz without skips',
        () {
          final cases =
              <
                ({
                  String symbol,
                  List<int> midi,
                  int root,
                  ChordQuality quality,
                })
              >[
                (
                  symbol: 'C',
                  midi: [60, 64, 67],
                  root: 0,
                  quality: ChordQuality.major,
                ),
                (
                  symbol: 'G',
                  midi: [55, 59, 62],
                  root: 7,
                  quality: ChordQuality.major,
                ),
                (
                  symbol: 'Am',
                  midi: [57, 60, 64],
                  root: 9,
                  quality: ChordQuality.minor,
                ),
                (
                  symbol: 'Dm',
                  midi: [62, 65, 69],
                  root: 2,
                  quality: ChordQuality.minor,
                ),
                (
                  symbol: 'Bdim',
                  midi: [59, 62, 65],
                  root: 11,
                  quality: ChordQuality.diminished,
                ),
                (
                  symbol: 'F#dim',
                  midi: [54, 57, 60],
                  root: 6,
                  quality: ChordQuality.diminished,
                ),
                (
                  symbol: 'Caug',
                  midi: [60, 64, 68],
                  root: 0,
                  quality: ChordQuality.augmented,
                ),
                (
                  symbol: 'Faug',
                  midi: [53, 57, 61],
                  root: 5,
                  quality: ChordQuality.augmented,
                ),
                (
                  symbol: 'Csus2',
                  midi: [60, 62, 67],
                  root: 0,
                  quality: ChordQuality.sus2,
                ),
                (
                  symbol: 'Dsus2',
                  midi: [62, 64, 69],
                  root: 2,
                  quality: ChordQuality.sus2,
                ),
                (
                  symbol: 'Csus4',
                  midi: [60, 65, 67],
                  root: 0,
                  quality: ChordQuality.sus4,
                ),
                (
                  symbol: 'Gsus4',
                  midi: [55, 60, 62],
                  root: 7,
                  quality: ChordQuality.sus4,
                ),
                (
                  symbol: 'G7',
                  midi: [55, 59, 62, 65],
                  root: 7,
                  quality: ChordQuality.dominant7,
                ),
                (
                  symbol: 'C7',
                  midi: [60, 64, 67, 70],
                  root: 0,
                  quality: ChordQuality.dominant7,
                ),
                (
                  symbol: 'Cmaj7',
                  midi: [60, 64, 67, 71],
                  root: 0,
                  quality: ChordQuality.major7,
                ),
                (
                  symbol: 'Fmaj7',
                  midi: [53, 57, 60, 64],
                  root: 5,
                  quality: ChordQuality.major7,
                ),
                (
                  symbol: 'Am7',
                  midi: [57, 60, 64, 67],
                  root: 9,
                  quality: ChordQuality.minor7,
                ),
                (
                  symbol: 'Dm7',
                  midi: [62, 65, 69, 72],
                  root: 2,
                  quality: ChordQuality.minor7,
                ),
                (
                  symbol: 'Bdim7',
                  midi: [59, 62, 65, 68],
                  root: 11,
                  quality: ChordQuality.diminished7,
                ),
                (
                  symbol: 'Cdim7',
                  midi: [60, 63, 66, 69],
                  root: 0,
                  quality: ChordQuality.diminished7,
                ),
                (
                  symbol: 'Bm7b5',
                  midi: [59, 62, 65, 69],
                  root: 11,
                  quality: ChordQuality.halfDiminished7,
                ),
                (
                  symbol: 'F#m7b5',
                  midi: [54, 57, 60, 64],
                  root: 6,
                  quality: ChordQuality.halfDiminished7,
                ),
              ];

          int passed = 0;
          int total = 0;
          final failures = <String>[];

          for (final sr in AcousticSignalGenerator.standardSampleRates) {
            final sampleCount = sr >= 96000 ? 8192 : 4096;
            final recognizer = PolyphonicChordRecognizer(stateless: true);
            for (final c in cases) {
              total++;
              final samples = generator.generatePolyphonicChord(
                midiNotes: c.midi,
                sampleRate: sr,
                sampleCount: sampleCount,
                harmonicWeights: const [1.0, 0.35, 0.15],
              );
              final result = recognizer.identifyFromSamples(
                samples: samples,
                sampleRate: sr.toDouble(),
              );
              if (result.isRecognized &&
                  result.rootNoteIndex == c.root &&
                  result.quality == c.quality &&
                  result.symbol == c.symbol) {
                passed++;
              } else {
                failures.add(
                  '$sr Hz ${c.symbol} -> got ${result.symbol} (${result.quality})',
                );
              }
            }
          }

          final accuracy = passed / total;
          expect(
            accuracy,
            greaterThanOrEqualTo(0.95),
            reason:
                'Passed $passed / $total (${(accuracy * 100).toStringAsFixed(1)}%). Failures: $failures',
          );
        },
      );
    },
  );
}
