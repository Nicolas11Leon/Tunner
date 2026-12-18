import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/ffi/i_native_dsp_bridge.dart';
import '../../../core/audio/domain/radix2_fft_engine.dart';
import 'i_native_spectrum_worker.dart';
import '../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../chord_analyzer/domain/chord_entity.dart';
import '../../chord_analyzer/domain/chroma_vector_calculator.dart';
import '../../chord_analyzer/domain/polyphonic_chord_recognizer.dart';
import '../../chord_analyzer/domain/polyphonic_multitone_detector.dart';
import '../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import 'adaptive_noise_gate.dart';
import 'instrument_acoustic_filter.dart';
import 'instrument_bandpass_filter.dart';
import 'pitch_stability_filter.dart';
import 'package:tunner/core/music_domain/mcleod_pitch_method.dart';
import 'microphone_calibration_models.dart';
import 'nlms_adaptive_echo_canceller.dart';
import 'pcm16_chunk_decoder.dart';
import 'signal_conditioning_filter.dart';
import 'tuner_dsp_constants.dart';

/// Resultado de procesar un bloque PCM en [PitchAnalysisPipeline].
class PitchPipelineOutput {
  /// Tono confirmado por el `ToneLockTracker` en Hz, o `null` si solo hay RMS/espectro.
  final double? confirmedPitchHz;
  final double clarity;
  final double rms;

  /// Ultimas muestras analizadas cuando [confirmedPitchHz] no es `null`.
  /// Es una vista del scratch del pipeline, valida hasta la siguiente llamada
  /// a [PitchAnalysisPipeline.processPcm16]; para enviarla a otro Isolate debe
  /// copiarse (`TransferableTypedData.fromList`).
  final Float64List? window;

  /// Frecuencia de muestreo efectiva vigente (Hz) con la que se calculo este frame.
  final int sampleRate;

  /// Vector croma normalizado de 12 clases calculado por la FFT unica del worker.
  final List<double>? chromaVector;

  /// Acorde polifonico reconocido en el worker DSP.
  final ChordEntity? recognizedChord;

  /// Desglose multitonal polifonico calculado en el worker DSP.
  final PolyphonicMultiToneAnalysisResult? polyphonicAnalysis;

  /// Analisis de serie armonica H1-H8 calculado desde la misma FFT unica del worker.
  final TimbreAnalysisResult? timbreAnalysis;

  const PitchPipelineOutput({
    required this.confirmedPitchHz,
    required this.clarity,
    required this.rms,
    required this.window,
    this.sampleRate = 44100,
    this.chromaVector,
    this.recognizedChord,
    this.polyphonicAnalysis,
    this.timbreAnalysis,
  });
}

/// Pipeline DSP puro del worker del afinador: decodificacion PCM16,
/// acondicionamiento (DC-blocker + ganancia), ventana deslizante, McLeod Pitch
/// Method, confirmacion tonal y analisis espectral por FFT unica (>= 4096)
/// para croma, acordes polifonicos y armonicos H1-H8.
///
/// No depende de `dart:isolate`: el worker es una carcasa fina que traduce
/// mensajes a llamadas de este pipeline, lo que permite probarlo de forma
/// sincrona. Todos los buffers se preasignan al fijar la frecuencia de
/// muestreo efectiva ([setSampleRate]) y se reutilizan; en regimen estacionario
/// [processPcm16] no reserva arreglos de tamano $O(N)$.
class PitchAnalysisPipeline {
  final SignalConditioningFilter _filter = SignalConditioningFilter();
  final AdaptiveNoiseGate _noiseGate = AdaptiveNoiseGate();
  final InstrumentBandpassFilter _bandpass = InstrumentBandpassFilter();
  final ToneLockTracker _toneLock = ToneLockTracker();
  final PitchStabilityFilter _pitchStability = PitchStabilityFilter();
  final Pcm16ChunkDecoder _decoder = Pcm16ChunkDecoder();
  final McleodScratch _mpmScratch = McleodScratch();
  final Float64List _telemetryWindow = Float64List(
    TunerDspConstants.telemetryWindowSamples,
  );
  final ChromaVectorCalculator _chromaCalculator =
      const ChromaVectorCalculator();
  final PolyphonicChordRecognizer _chordRecognizer =
      PolyphonicChordRecognizer();
  late final PolyphonicMultiToneDetector _multiToneDetector;
  final HarmonicSeriesAnalyzer _harmonicAnalyzer = const HarmonicSeriesAnalyzer(
    maxHarmonics: 8,
  );
  final Float64List _chromaMidiScratch = Float64List(128);

  final INativeDspBridge? _bridge;
  final INativeSpectrumWorker? _spectrumWorker;
  late final NlmsAdaptiveEchoCanceller _aec;

  InstrumentAcousticFilterConfig _filterConfig =
      InstrumentAcousticFilterConfig.universal();
  late McleodPitchMethod _mpm;
  double _gain = 1.0;
  bool _enableDcBlocker = true;
  double _a4Ref = 440.0;
  bool _chordRecognitionEnabled = false;

  int _sampleRate;
  int _windowSize = 0;
  int _spectralWindowSize = 0;
  int _bufferCapacity = 0;
  int _hopSize = 0;
  int _firstEstimateSamples = 0;
  Float64List _sliding = Float64List(0);
  late Radix2FftEngine _fftEngine;
  int _filled = 0;
  int _rmsThrottleCounter = 0;
  int _nativeSpectrumFramesObserved = 0;

  PitchAnalysisPipeline({
    int sampleRate = 44100,
    INativeDspBridge? bridge,
    INativeSpectrumWorker? spectrumWorker,
  }) : _bridge = bridge,
       _spectrumWorker = spectrumWorker,
       _sampleRate = sampleRate {
    _mpm = McleodPitchMethod(
      minClarity: TunerDspConstants.workerMinClarity,
      bridge: _bridge,
    );
    _aec = NlmsAdaptiveEchoCanceller(bridge: _bridge);
    _multiToneDetector = PolyphonicMultiToneDetector(
      chordRecognizer: _chordRecognizer,
      chromaCalculator: _chromaCalculator,
    );
    _fftEngine = Radix2FftEngine(
      TunerDspConstants.spectralWindowSamples(_sampleRate),
    );
    _applyGeometry(resetSliding: true);
    _bandpass.configure(_filterConfig, _sampleRate);
  }

  /// Indica si el pipeline delega la NSDF por FFT al puente nativo C FFI.
  bool get isUsingNativeDsp => _bridge?.isNativeAvailable ?? false;

  /// Frecuencia de muestreo efectiva vigente, en Hz.
  int get sampleRate => _sampleRate;

  /// Ventana de analisis MPM $N$ vigente, en muestras.
  int get windowSize => _windowSize;

  /// Ventana de analisis espectral FFT $N_{\text{FFT}} \ge 4096$ vigente, en muestras.
  int get spectralWindowSize => _spectralWindowSize;

  /// Salto entre estimaciones vigente, en muestras.
  int get hopSize => _hopSize;

  /// Frecuencia de referencia A4 vigente (Hz).
  double get referencePitch => _a4Ref;

  /// Indica si el analisis polifonico de acordes esta activo en el pipeline.
  bool get chordRecognitionEnabled => _chordRecognitionEnabled;

  /// Indica si la cancelacion adaptativa de eco (AEC NLMS) esta activa.
  bool get aecEnabled => _aec.isEnabled;

  /// Ultima estimacion de Echo Return Loss Enhancement (ERLE) en dB.
  double get aecErleDb => _aec.erleDb;

  /// Identidad del buffer deslizante (cambia solo al cambiar capacidad).
  Object get slidingBufferIdentity => _sliding;

  /// Identidad del buffer de trabajo del decodificador PCM.
  Object get decoderScratchIdentity => _decoder.scratchIdentity;

  /// Identidad de los buffers NSDF del MPM.
  Object get mpmScratchIdentity => _mpmScratch.nsdf;

  /// Identidad de los buffers scratch del motor FFT unico.
  Object get fftBufferIdentity => _fftEngine.realBufferIdentity;

  /// Identidad de las tablas de coseno precalculadas de la FFT.
  Object get fftCosTableIdentity => _fftEngine.cosTableIdentity;

  /// Count of fresh native snapshots consumed by this pipeline instance.
  int get nativeSpectrumFramesObserved => _nativeSpectrumFramesObserved;

  void _applyGeometry({required bool resetSliding}) {
    final newWindowSize = TunerDspConstants.analysisWindowSamples(
      _sampleRate,
      minFrequencyHz: _filterConfig.effectiveWindowMinFrequencyHz,
    );
    _spectralWindowSize = TunerDspConstants.spectralWindowSamples(_sampleRate);
    final newBufferCapacity = math.max(newWindowSize, _spectralWindowSize);
    final newHopSize = TunerDspConstants.realtimeHopSamples(newWindowSize);
    _firstEstimateSamples = TunerDspConstants.firstEstimateSamples(
      newWindowSize,
    );

    if (newBufferCapacity != _bufferCapacity || newWindowSize != _windowSize) {
      final previous = _sliding;
      final prevFilled = _filled;
      final nextSliding = Float64List(newBufferCapacity);
      int nextFilled = 0;
      if (!resetSliding && prevFilled > 0 && previous.isNotEmpty) {
        final copyCount = math.min(prevFilled, newBufferCapacity);
        nextSliding.setRange(0, copyCount, previous, prevFilled - copyCount);
        nextFilled = copyCount;
      }
      _windowSize = newWindowSize;
      _bufferCapacity = newBufferCapacity;
      _sliding = nextSliding;
      _filled = nextFilled;
      _mpmScratch.ensureCapacity(_windowSize);
    } else if (resetSliding) {
      _filled = 0;
    }
    if (_fftEngine.fftSize != _spectralWindowSize) {
      _fftEngine = Radix2FftEngine(_spectralWindowSize);
    }
    _spectrumWorker?.configure(
      fftSize: _spectralWindowSize,
      sampleRate: _sampleRate,
    );
    _hopSize = newHopSize;
  }

  /// Sends a copy to the optional worker for measurement, but always computes
  /// the current frame with Dart. The worker has no source-frame correlation
  /// contract yet, so consuming its latest snapshot could use stale audio.
  Float64List _computeMagnitudeSpectrum(int length) {
    final start = _filled - length;
    final worker = _spectrumWorker;
    if (worker != null &&
        worker.isAvailable &&
        worker.fftSize == _fftEngine.fftSize &&
        worker.sampleRate == _sampleRate) {
      worker.submit(_sliding, start: start, length: length);
      if (worker.readLatest() == _fftEngine.magnitudes.length) {
        _nativeSpectrumFramesObserved++;
      }
    }
    return _fftEngine.computeMagnitudeSpectrum(
      _sliding,
      start: start,
      length: length,
    );
  }

  /// Releases an optional native worker. Call after stopping input delivery.
  void dispose() {
    _spectrumWorker?.dispose();
  }

  /// Descarta historia acústica al entrar en reposo; conserva buffers y coeficientes.
  void resetForSilence() {
    _filled = 0;
    _rmsThrottleCounter = 0;
    _decoder.reset();
    _filter.reset();
    _bandpass.reset();
    _toneLock.reset();
    _pitchStability.reset();
    _chordRecognizer.reset();
    _aec.clearReferenceBuffer();
  }

  /// Fija la frecuencia de muestreo efectiva. Si cambia, recalcula la ventana
  /// ($N$, $N_{\text{FFT}} \ge 4096$, hop, umbral) y descarta el estado deslizante.
  void setSampleRate(int sampleRate) {
    if (sampleRate <= 0 || sampleRate == _sampleRate) return;
    _sampleRate = sampleRate;
    _bandpass.configure(_filterConfig, _sampleRate);
    _applyGeometry(resetSliding: true);
    _filter.reset();
    _noiseGate.reset();
    _toneLock.reset();
    _pitchStability.reset();
    _chordRecognizer.reset();
    _decoder.reset();
    _aec.reset();
  }

  /// Configura la frecuencia de referencia A4 (Hz) para croma, acordes y voces.
  void setReferencePitch(double a4Ref) {
    if (!a4Ref.isFinite || a4Ref <= 20.0) return;
    _a4Ref = a4Ref.clamp(415.0, 466.0);
  }

  /// Habilita o deshabilita el analisis polifonico de acordes dentro del worker DSP.
  void setChordRecognitionEnabled(bool enabled) {
    if (_chordRecognitionEnabled == enabled) return;
    _chordRecognitionEnabled = enabled;
    if (!enabled) {
      _chordRecognizer.reset();
    }
  }

  /// Habilita o deshabilita la cancelacion adaptativa de eco acustico (AEC NLMS).
  void setAecEnabled(bool enabled) {
    _aec.setEnabled(enabled);
  }

  /// Configura parametros de convergencia y DTD del cancelador adaptativo AEC.
  void configureAec({double? stepSize, double? dtdThreshold, double? leakage}) {
    _aec.configure(
      stepSize: stepSize,
      dtdThreshold: dtdThreshold,
      leakage: leakage,
    );
  }

  /// Encola muestras de referencia del metronomo o backing track para AEC.
  void pushAecReferenceSamples(List<double> samples) {
    _aec.pushReferenceSamples(samples);
  }

  /// Reinicia los pesos adaptativos y el historial de referencia del AEC.
  void resetAec() {
    _aec.reset();
  }

  void applyCalibrationProfile(MicrophoneCalibrationProfile profile) {
    _gain = profile.digitalGain;
    _enableDcBlocker = profile.enableDcBlocker;
    _filter.calibratedDcOffset = profile.calibratedDcOffset;
    _noiseGate.reset(minimum: profile.noiseGateThreshold);
    _mpm = McleodPitchMethod(
      silenceThreshold: profile.noiseGateThreshold,
      minClarity: _effectiveMinClarity,
      bridge: _bridge,
    );
    _filter.reset();
    _toneLock.reset();
    _pitchStability.reset();
  }

  void applyInstrumentFilter(InstrumentAcousticFilterConfig config) {
    _filterConfig = config;
    _bandpass.configure(config, _sampleRate);
    _mpm = McleodPitchMethod(
      silenceThreshold: _mpm.silenceThreshold,
      minClarity: _effectiveMinClarity,
      bridge: _bridge,
    );
    _applyGeometry(resetSliding: false);
    _toneLock.reset();
    _pitchStability.reset();
  }

  double get _effectiveMinClarity => _filterConfig.enabled
      ? _filterConfig.minClarity
      : TunerDspConstants.workerMinClarity;

  /// Procesa un bloque PCM16 little-endian. Devuelve `null` si no hay nada que
  /// reportar (bloque vacio o aun sin muestras suficientes).
  PitchPipelineOutput? processPcm16(
    Uint8List bytes, {
    Float32List? aecReference,
  }) {
    if (bytes.isEmpty) return null;

    // Decodificacion en scratch y acondicionamiento in situ: sin copias.
    final samples = _decoder.decode(bytes);
    if (samples.isEmpty) return null;
    _filter.conditionInto(
      samples,
      samples,
      gain: _gain,
      enableDcBlocker: _enableDcBlocker,
      sampleRate: _sampleRate.toDouble(),
    );

    if (_aec.isEnabled) {
      _aec.processFloat64InPlace(samples, explicitReference: aecReference);
    }

    _bandpass.process(samples);

    final total = samples.length;
    int offset = 0;
    bool hasConfirmed = false;
    double confirmedPitch = 0.0;
    double confirmedClarity = 0.0;
    double confirmedRms = 0.0;
    int telemetryLength = 0;
    double latestRms = 0.0;

    PolyphonicMultiToneAnalysisResult? latestPolyphonic;
    ChordEntity? latestChord;
    List<double>? latestChroma;
    Float64List? latestMagnitudes;

    while (offset < total) {
      final chunkLen = math.min(_hopSize, total - offset);
      _pushToSlidingWindow(samples, offset, chunkLen);
      offset += chunkLen;

      if (_filled >= _firstEstimateSamples) {
        final int mpmLen = math.min(_filled, _windowSize);
        final result = _mpm.estimatePitch(
          Float64List.sublistView(_sliding, _filled - mpmLen, _filled),
          sampleRate: _sampleRate,
          scratch: _mpmScratch,
        );
        latestRms = result.rms;
        final gateOpen = _noiseGate.process(
          rms: latestRms,
          tonal: result.pitched,
          elapsedSeconds: chunkLen / _sampleRate,
        );
        latestMagnitudes = null;

        final enoughEvidence =
            result.pitched &&
            gateOpen &&
            mpmLen >=
                TunerDspConstants.minimumEvidenceSamples(
                  _sampleRate,
                  result.pitchHz,
                );
        if (enoughEvidence) {
          final confirmed = _toneLock.processFrame(
            rawPitchHz: result.pitchHz,
            clarity: result.clarity,
            config: _filterConfig,
          );
          if (confirmed != null) {
            hasConfirmed = true;
            confirmedPitch = _pitchStability.process(
              confirmed,
              timeMs: _filterConfig.pitchSmoothingMs,
              hop: chunkLen,
              sampleRate: _sampleRate,
            );
            confirmedClarity = result.clarity;
            confirmedRms = result.rms;
            telemetryLength = math.min(
              TunerDspConstants.telemetryWindowSamples,
              _filled,
            );
            _telemetryWindow.setRange(
              0,
              telemetryLength,
              _sliding,
              _filled - telemetryLength,
            );
          } else {
            _pitchStability.reset();
          }
        } else {
          _toneLock.reset();
          _pitchStability.reset();
        }

        if (_chordRecognitionEnabled) {
          if (gateOpen) {
            final int spectralLen = math.min(_filled, _spectralWindowSize);
            final Float64List magnitudes = _computeMagnitudeSpectrum(
              spectralLen,
            );
            latestMagnitudes = magnitudes;
            final poly = _multiToneDetector.detectFromMagnitudeSpectrum(
              magnitudes: magnitudes,
              fftSize: _fftEngine.fftSize,
              sampleRate: _sampleRate.toDouble(),
              rms: latestRms,
              a4Ref: _a4Ref,
            );
            latestPolyphonic = poly;
            latestChord = poly.chord;
            latestChroma = poly.chromaVector;
          } else {
            _chordRecognizer.reset();
            latestPolyphonic = PolyphonicMultiToneAnalysisResult.empty;
            latestChord = ChordEntity.none;
            latestChroma = PolyphonicMultiToneAnalysisResult.empty.chromaVector;
          }
        }
      }
    }

    TimbreAnalysisResult? timbre;
    final double? timbreFundamental = hasConfirmed
        ? confirmedPitch
        : (latestPolyphonic != null && latestPolyphonic.voices.isNotEmpty
              ? latestPolyphonic.voices.first.frequencyHz
              : null);

    if (timbreFundamental != null &&
        timbreFundamental > 20.0 &&
        _filled >= _firstEstimateSamples) {
      final Float64List magnitudes =
          latestMagnitudes ??
          _computeMagnitudeSpectrum(math.min(_filled, _spectralWindowSize));
      if (latestMagnitudes == null && latestChroma == null) {
        latestChroma = _chromaCalculator
            .calculateWithBassFromMagnitudeSpectrum(
              magnitudes: magnitudes,
              fftSize: _fftEngine.fftSize,
              sampleRate: _sampleRate.toDouble(),
              a4Ref: _a4Ref,
              rms: hasConfirmed ? confirmedRms : latestRms,
              midiScratch: _chromaMidiScratch,
            )
            .chroma;
      }
      timbre = _harmonicAnalyzer.analyzeFromMagnitudeSpectrum(
        fundamentalHz: timbreFundamental,
        magnitudes: magnitudes,
        fftSize: _fftEngine.fftSize,
        sampleRate: _sampleRate.toDouble(),
      );
    }

    _rmsThrottleCounter++;
    final shouldSendRms = (_rmsThrottleCounter % 2 == 0);

    if (hasConfirmed) {
      return PitchPipelineOutput(
        confirmedPitchHz: confirmedPitch,
        clarity: confirmedClarity,
        rms: confirmedRms,
        window: Float64List.sublistView(_telemetryWindow, 0, telemetryLength),
        sampleRate: _sampleRate,
        chromaVector: latestChroma,
        recognizedChord: latestChord,
        polyphonicAnalysis: latestPolyphonic,
        timbreAnalysis: timbre,
      );
    }

    if ((_chordRecognitionEnabled && latestPolyphonic != null) ||
        (shouldSendRms && _filled >= _firstEstimateSamples)) {
      return PitchPipelineOutput(
        confirmedPitchHz: null,
        clarity: 0.0,
        rms: latestRms,
        window: null,
        sampleRate: _sampleRate,
        chromaVector: latestChroma,
        recognizedChord: latestChord,
        polyphonicAnalysis: latestPolyphonic,
        timbreAnalysis: timbre,
      );
    }
    return null;
  }

  void _pushToSlidingWindow(Float64List source, int offset, int chunkLen) {
    final int n = _bufferCapacity;
    if (chunkLen >= n) {
      _sliding.setRange(0, n, source, offset + chunkLen - n);
      _filled = n;
    } else if (_filled + chunkLen > n) {
      final int keep = n - chunkLen;
      _sliding.setRange(0, keep, _sliding, chunkLen);
      _sliding.setRange(keep, n, source, offset);
      _filled = n;
    } else {
      _sliding.setRange(_filled, _filled + chunkLen, source, offset);
      _filled += chunkLen;
    }
  }
}
