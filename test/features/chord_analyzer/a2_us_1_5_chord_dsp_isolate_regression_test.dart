import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/domain/radix2_fft_engine.dart';
import 'package:tunner/core/design_system/studio_theme_provider.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/acoustic_lab/domain/harmonic_series_analyzer.dart';
import 'package:tunner/features/acoustic_lab/presentation/harmonic_spectrogram_modal.dart';
import 'package:tunner/features/chord_analyzer/domain/chord_entity.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_multitone_detector.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_pitch_entity.dart';
import 'package:tunner/features/chord_analyzer/presentation/chord_analyzer_modal.dart';
import 'package:tunner/features/chord_analyzer/presentation/polyphonic_live_voicing_widget.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';
import 'package:tunner/features/tuner/domain/tuner_dsp_constants.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _SpyMultiToneDetector extends PolyphonicMultiToneDetector {
  int detectFromSamplesCalls = 0;

  @override
  PolyphonicMultiToneAnalysisResult detectFromSamples({
    required List<double> samples,
    double sampleRate = 44100.0,
    double a4Ref = 440.0,
    Radix2FftEngine? fftEngine,
  }) {
    detectFromSamplesCalls++;
    return super.detectFromSamples(
      samples: samples,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      fftEngine: fftEngine,
    );
  }
}

class _FakeMetronome implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

class _FakeAudioInputEngine implements IStudioAudioInputEngine {
  @override
  final int effectiveSampleRate;
  bool _capturing = false;
  final StreamController<AudioPcmFrame> _frames =
      StreamController<AudioPcmFrame>.broadcast();
  final StreamController<double> _rms = StreamController<double>.broadcast();
  final StreamController<double> _peak = StreamController<double>.broadcast();

  _FakeAudioInputEngine({required this.effectiveSampleRate});

  Future<void> emitPcmToneOrChord({
    required List<double> frequencies,
    required int sampleCount,
    int chunkSamples = 1024,
    double amplitude = 0.6,
  }) async {
    final bytes = Uint8List(sampleCount * 2);
    final bd = ByteData.sublistView(bytes);
    for (int i = 0; i < sampleCount; i++) {
      double s = 0.0;
      for (final f in frequencies) {
        s += math.sin(2.0 * math.pi * f * i / effectiveSampleRate);
      }
      final v = ((s / frequencies.length) * amplitude * 32767.0).round().clamp(
        -32768,
        32767,
      );
      bd.setInt16(i * 2, v, Endian.little);
    }
    for (int off = 0; off < bytes.length; off += chunkSamples * 2) {
      final end = math.min(off + chunkSamples * 2, bytes.length);
      _frames.add(
        AudioPcmFrame.fromPcm16Bytes(
          bytes: Uint8List.sublistView(bytes, off, end),
          sampleRate: effectiveSampleRate,
        ),
      );
      // Pace fake capture like a device producer: frame duration is samples/fs.
      await Future<void>.delayed(
        Duration(
          microseconds: (chunkSamples * 1000000 / effectiveSampleRate).round(),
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

class _ManualPitchService extends IPitchDetectorService {
  @override
  int get effectiveSampleRate => 48000;

  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
  required String description,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('$description was not reached within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-1.5 FFT Engine, DSP Isolate Offload & UI Telemetry Consumption', () {
    test(
      'Radix2FftEngine precomputes Hann window and trig tables and reuses buffers without reallocations',
      () {
        final engine = Radix2FftEngine(4096);
        final realId = engine.realBufferIdentity;
        final magsId = engine.magnitudesBufferIdentity;
        final cosId = engine.cosTableIdentity;
        final hann1 = engine.getHannWindow(4096);

        const sampleRate = 48000.0;
        const targetHz = 440.0;
        final signal = Float64List.fromList(
          List<double>.generate(
            4096,
            (i) => 0.75 * math.sin(2.0 * math.pi * targetHz * i / sampleRate),
          ),
        );

        late Float64List spectrum;
        for (int hop = 0; hop < 50; hop++) {
          spectrum = engine.computeMagnitudeSpectrum(signal);
        }

        expect(identical(engine.realBufferIdentity, realId), isTrue);
        expect(identical(engine.magnitudesBufferIdentity, magsId), isTrue);
        expect(identical(engine.cosTableIdentity, cosId), isTrue);
        expect(identical(engine.getHannWindow(4096), hann1), isTrue);

        // Peak bin near 440 * 4096 / 48000 = 37.547 -> bin 37 or 38
        int peakBin = 1;
        for (int k = 2; k < spectrum.length; k++) {
          if (spectrum[k] > spectrum[peakBin]) peakBin = k;
        }
        expect(peakBin, anyOf(37, 38));
        expect(spectrum[peakBin], greaterThan(0.55));
      },
    );

    test(
      'PitchAnalysisPipeline reuses single FFT >= 4096 and trig tables across hops at 48 kHz and 96 kHz',
      () {
        expect(TunerDspConstants.spectralWindowSamples(16000), equals(4096));
        expect(TunerDspConstants.spectralWindowSamples(44100), equals(4096));
        expect(TunerDspConstants.spectralWindowSamples(48000), equals(4096));
        expect(TunerDspConstants.spectralWindowSamples(96000), equals(8192));

        final pipeline = PitchAnalysisPipeline()
          ..setSampleRate(48000)
          ..setChordRecognitionEnabled(true);
        expect(pipeline.spectralWindowSize, equals(4096));

        final fftBufId = pipeline.fftBufferIdentity;
        final fftCosId = pipeline.fftCosTableIdentity;

        final block = Uint8List(1024 * 2);
        final bd = ByteData.sublistView(block);
        for (int i = 0; i < 1024; i++) {
          final s =
              (0.5 * math.sin(2.0 * math.pi * 261.63 * i / 48000.0) * 32767.0)
                  .round();
          bd.setInt16(i * 2, s, Endian.little);
        }

        for (int hop = 0; hop < 30; hop++) {
          pipeline.processPcm16(block);
        }

        expect(identical(pipeline.fftBufferIdentity, fftBufId), isTrue);
        expect(identical(pipeline.fftCosTableIdentity, fftCosId), isTrue);
      },
    );

    test(
      'Zero heavy chord/chroma recomputation on UI isolate during live PitchDetectorService capture',
      () async {
        final audioEngine = _FakeAudioInputEngine(effectiveSampleRate: 48000);
        final pitchService = PitchDetectorService(inputEngine: audioEngine);
        final spyDetector = _SpyMultiToneDetector();
        final vm = TunerViewModel(
          pitchService: pitchService,
          metronomeService: _FakeMetronome(),
          multiToneDetector: spyDetector,
        );
        addTearDown(() async {
          vm.dispose();
          await pitchService.dispose();
          audioEngine.dispose();
        });

        int vmNotifyCount = 0;
        vm.addListener(() {
          vmNotifyCount++;
        });

        vm.setChordRecognitionActive(true);
        await vm.toggleRecording();
        final baselineNotifies = vmNotifyCount;

        // Emit monophonic A4 first (triggers onAudioWindowCaptured + onPitchDetected + onSpectralAnalysis)
        await audioEngine.emitPcmToneOrChord(
          frequencies: const [440.0],
          sampleCount: 6144,
        );
        await _waitFor(
          () => vm.activeTimbreAnalysis.harmonics.isNotEmpty,
          timeout: const Duration(seconds: 15),
          description: 'timbre harmonics for the A4 input',
        );
        expect(vm.activeTimbreAnalysis.fundamentalHz, closeTo(440.0, 2.0));

        // Emit C major chord at 48 kHz (handled completely in DSP isolate)
        await audioEngine.emitPcmToneOrChord(
          frequencies: const [261.63, 329.63, 392.00],
          sampleCount: 6144,
        );
        await _waitFor(
          () =>
              vm.recognizedChord.isRecognized &&
              vm.recognizedChord.symbol == 'C',
          timeout: const Duration(seconds: 15),
          description: 'C major chord recognition',
        );

        // UI isolate did ZERO calls to PolyphonicMultiToneDetector.detectFromSamples
        // and ZERO ChangeNotifier notifications during audio streaming.
        expect(spyDetector.detectFromSamplesCalls, equals(0));
        expect(vmNotifyCount, equals(baselineNotifies));
        expect(vm.effectiveSampleRateHz, equals(48000.0));
        expect(vm.telemetryBus.spectrum.value.sampleRateHz, equals(48000.0));
        expect(vm.telemetryBus.chord.value.chord.symbol, equals('C'));
      },
    );

    testWidgets(
      'HarmonicSpectrogramModal and PolyphonicLiveVoicingWidget consume precalculated telemetryBus results without DFT in build()',
      (tester) async {
        final pitchService = _ManualPitchService();
        final vm = TunerViewModel(
          pitchService: pitchService,
          metronomeService: _FakeMetronome(),
        );
        addTearDown(vm.dispose);

        await vm.toggleRecording();
        vm.setChordRecognitionActive(true);

        const precomputedTimbre = TimbreAnalysisResult(
          fundamentalHz: 440.0,
          harmonics: [
            HarmonicBarEntity(
              harmonicNumber: 1,
              frequencyHz: 440.0,
              relativeAmplitude: 1.0,
              dbLevel: 0.0,
              intervalLabel: '1 (Fundamental)',
            ),
            HarmonicBarEntity(
              harmonicNumber: 2,
              frequencyHz: 880.0,
              relativeAmplitude: 0.72,
              dbLevel: -2.85,
              intervalLabel: '2 (Octava)',
            ),
            HarmonicBarEntity(
              harmonicNumber: 3,
              frequencyHz: 1320.0,
              relativeAmplitude: 0.45,
              dbLevel: -6.9,
              intervalLabel: '3 (Quinta Justa)',
            ),
            HarmonicBarEntity(
              harmonicNumber: 4,
              frequencyHz: 1760.0,
              relativeAmplitude: 0.1,
              dbLevel: -20.0,
              intervalLabel: '4 (2da Octava)',
            ),
            HarmonicBarEntity(
              harmonicNumber: 5,
              frequencyHz: 2200.0,
              relativeAmplitude: 0.05,
              dbLevel: -26.0,
              intervalLabel: '5 (Tercera Mayor)',
            ),
            HarmonicBarEntity(
              harmonicNumber: 6,
              frequencyHz: 2640.0,
              relativeAmplitude: 0.02,
              dbLevel: -34.0,
              intervalLabel: '6 (3ra Quinta)',
            ),
            HarmonicBarEntity(
              harmonicNumber: 7,
              frequencyHz: 3080.0,
              relativeAmplitude: 0.01,
              dbLevel: -40.0,
              intervalLabel: '7 (Séptima Menor)',
            ),
            HarmonicBarEntity(
              harmonicNumber: 8,
              frequencyHz: 3520.0,
              relativeAmplitude: 0.01,
              dbLevel: -40.0,
              intervalLabel: '8 (3ra Octava)',
            ),
          ],
          spectralCentroidHz: 777.0,
          totalHarmonicDistortionPercent: 85.4,
          timbreClassification:
              'Brillante y Resonante (Violín / Vientos Madera)',
        );

        const cMajor = ChordEntity(
          rootNoteIndex: 0,
          quality: ChordQuality.major,
          confidence: 0.96,
          chromaVector: [1, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0],
          notes: ['Do', 'Mi', 'Sol'],
        );

        // Deliver precalculated worker frame WITHOUT any raw samples in latestAudioSamples.
        pitchService.onPitchDetected?.call(440.0);
        pitchService.onSpectralAnalysis?.call(
          DspSpectralAnalysisFrame(
            sampleRate: 48000,
            rms: 0.3,
            chromaVector: cMajor.chromaVector,
            recognizedChord: cMajor,
            polyphonicAnalysis: PolyphonicMultiToneAnalysisResult(
              voices: const [
                DetectedPolyphonicVoice(
                  noteName: 'Do',
                  noteNameInternational: 'C',
                  octave: 4,
                  pitchClassIndex: 0,
                  frequencyHz: 261.63,
                  midiNumber: 60,
                  centsDeviation: 0.0,
                  salience: 1.0,
                  harmonicRole: 'Fundamental (Raíz)',
                ),
              ],
              chord: cMajor,
              voicingName: 'Tríada Polifónica',
            ),
            timbreAnalysis: precomputedTimbre,
          ),
        );

        expect(vm.latestAudioSamples, isNull);
        expect(vm.effectiveSampleRateHz, equals(48000.0));

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: vm,
            child: StudioThemeScope(
              controller: StudioThemeController(),
              child: MaterialApp(
                home: Scaffold(
                  body: Column(
                    children: [
                      const Expanded(child: HarmonicSpectrogramModal()),
                      PolyphonicLiveVoicingWidget(
                        recognizedChord: vm.recognizedChord,
                        analysisResult: vm.polyphonicAnalysisResult,
                        palette: TunnerThemePalette.obsidianStudio,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Spectrogram renders the exact worker-computed centroid and THD without raw samples!
        expect(find.text('777 Hz'), findsOneWidget);
        expect(find.text('85.4%'), findsOneWidget);
        expect(find.text('C'), findsOneWidget);
        expect(find.text('H1'), findsWidgets);
        expect(find.text('H8'), findsWidgets);

        // Drain the 350ms silence timer started by onPitchDetected before test teardown.
        await tester.pump(const Duration(milliseconds: 400));
      },
    );

    testWidgets(
      'ChordAnalyzerModal updates live from AcousticTelemetryBus without ChangeNotifier rebuilds',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final pitchService = _ManualPitchService();
        final vm = TunerViewModel(
          pitchService: pitchService,
          metronomeService: _FakeMetronome(),
        );
        addTearDown(vm.dispose);

        vm.setChordRecognitionActive(true);

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: vm,
            child: StudioThemeScope(
              controller: StudioThemeController(),
              child: MaterialApp(
                home: Scaffold(body: ChordAnalyzerModal(viewModel: vm)),
              ),
            ),
          ),
        );
        await tester.pump();
        // Advance fake async past the 350ms note-stability timer spawned by onPitchDetected.
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.byKey(const Key('active_chord_symbol_placeholder')),
          findsOneWidget,
        );

        const g7 = ChordEntity(
          rootNoteIndex: 7,
          quality: ChordQuality.dominant7,
          confidence: 0.93,
          chromaVector: [0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 0, 1],
          notes: ['Sol', 'Si', 'Re', 'Fa'],
        );

        pitchService.onSpectralAnalysis?.call(
          DspSpectralAnalysisFrame(
            sampleRate: 48000,
            rms: 0.35,
            chromaVector: g7.chromaVector,
            recognizedChord: g7,
            polyphonicAnalysis: PolyphonicMultiToneAnalysisResult(
              voices: const [],
              chord: g7,
              voicingName: 'Tétrada / Acorde de 4 Notas',
            ),
          ),
        );
        await tester.pump();
        // Advance fake async past the 350ms note-stability timer spawned by onPitchDetected.
        await tester.pump(const Duration(milliseconds: 400));

        final symbolFinder = find.byKey(const Key('active_chord_symbol_text'));
        expect(symbolFinder, findsOneWidget);
        expect(tester.widget<Text>(symbolFinder).data, equals('G7'));
        expect(find.text('G7'), findsWidgets);
      },
    );
  });
}
