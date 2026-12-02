import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/ffi/i_native_dsp_bridge.dart';
import 'instrument_acoustic_filter.dart';
import 'mcleod_pitch_method.dart';
import 'microphone_calibration_models.dart';
import 'pcm16_chunk_decoder.dart';
import 'signal_conditioning_filter.dart';
import 'tuner_dsp_constants.dart';

/// Resultado de procesar un bloque PCM en [PitchAnalysisPipeline].
class PitchPipelineOutput {
  /// Tono confirmado por el `ToneLockTracker` en Hz, o `null` si solo hay RMS.
  final double? confirmedPitchHz;
  final double clarity;
  final double rms;

  /// Ultimas muestras analizadas cuando [confirmedPitchHz] no es `null`.
  /// Es una vista del scratch del pipeline, valida hasta la siguiente llamada
  /// a [PitchAnalysisPipeline.processPcm16]; para enviarla a otro Isolate debe
  /// copiarse (`TransferableTypedData.fromList`).
  final Float64List? window;

  const PitchPipelineOutput({
    required this.confirmedPitchHz,
    required this.clarity,
    required this.rms,
    required this.window,
  });
}

/// Pipeline DSP puro del worker del afinador: decodificacion PCM16,
/// acondicionamiento (DC-blocker + ganancia), ventana deslizante, McLeod Pitch
/// Method y confirmacion tonal.
///
/// No depende de `dart:isolate`: el worker es una carcasa fina que traduce
/// mensajes a llamadas de este pipeline, lo que permite probarlo de forma
/// sincrona. Todos los buffers se preasignan al fijar la frecuencia de
/// muestreo efectiva ([setSampleRate]) y se reutilizan; en regimen estacionario
/// [processPcm16] no reserva arreglos de tamano $O(N)$.
class PitchAnalysisPipeline {
  final SignalConditioningFilter _filter = SignalConditioningFilter();
  final ToneLockTracker _toneLock = ToneLockTracker();
  final Pcm16ChunkDecoder _decoder = Pcm16ChunkDecoder();
  final McleodScratch _mpmScratch = McleodScratch();
  final Float64List _telemetryWindow = Float64List(
    TunerDspConstants.telemetryWindowSamples,
  );

  final INativeDspBridge? _bridge;

  InstrumentAcousticFilterConfig _filterConfig =
      InstrumentAcousticFilterConfig.universal();
  late McleodPitchMethod _mpm;
  double _gain = 1.0;
  bool _enableDcBlocker = true;

  int _sampleRate;
  int _windowSize = 0;
  int _hopSize = 0;
  int _firstEstimateSamples = 0;
  Float64List _sliding = Float64List(0);
  int _filled = 0;
  int _rmsThrottleCounter = 0;

  PitchAnalysisPipeline({int sampleRate = 44100, INativeDspBridge? bridge})
    : _bridge = bridge,
      _sampleRate = sampleRate {
    _mpm = McleodPitchMethod(
      minClarity: TunerDspConstants.workerMinClarity,
      bridge: _bridge,
    );
    _applyGeometry(resetSliding: true);
  }

  /// Indica si el pipeline delega la NSDF por FFT al puente nativo C FFI.
  bool get isUsingNativeDsp => _bridge?.isNativeAvailable ?? false;

  /// Frecuencia de muestreo efectiva vigente, en Hz.
  int get sampleRate => _sampleRate;

  /// Ventana de analisis $N$ vigente, en muestras.
  int get windowSize => _windowSize;

  /// Salto entre estimaciones vigente, en muestras.
  int get hopSize => _hopSize;

  /// Identidad del buffer deslizante (cambia solo al cambiar $N$).
  Object get slidingBufferIdentity => _sliding;

  /// Identidad del buffer de trabajo del decodificador PCM.
  Object get decoderScratchIdentity => _decoder.scratchIdentity;

  /// Identidad de los buffers NSDF del MPM.
  Object get mpmScratchIdentity => _mpmScratch.nsdf;

  void _applyGeometry({required bool resetSliding}) {
    final newWindowSize = TunerDspConstants.analysisWindowSamples(
      _sampleRate,
      minFrequencyHz: _filterConfig.effectiveWindowMinFrequencyHz,
    );
    final newHopSize = TunerDspConstants.realtimeHopSamples(newWindowSize);
    _firstEstimateSamples = TunerDspConstants.firstEstimateSamples(
      newWindowSize,
    );

    if (newWindowSize != _windowSize) {
      final previous = _sliding;
      final prevFilled = _filled;
      final nextSliding = Float64List(newWindowSize);
      int nextFilled = 0;
      if (!resetSliding && prevFilled > 0 && previous.isNotEmpty) {
        final copyCount = math.min(prevFilled, newWindowSize);
        nextSliding.setRange(0, copyCount, previous, prevFilled - copyCount);
        nextFilled = copyCount;
      }
      _windowSize = newWindowSize;
      _sliding = nextSliding;
      _filled = nextFilled;
      _mpmScratch.ensureCapacity(_windowSize);
    } else if (resetSliding) {
      _filled = 0;
    }
    _hopSize = newHopSize;
  }

  /// Fija la frecuencia de muestreo efectiva. Si cambia, recalcula la ventana
  /// ($N$, hop, umbral) y descarta el estado deslizante, porque las muestras
  /// acumuladas pertenecen a otra base de tiempo.
  void setSampleRate(int sampleRate) {
    if (sampleRate <= 0 || sampleRate == _sampleRate) return;
    _sampleRate = sampleRate;
    _applyGeometry(resetSliding: true);
    _filter.reset();
    _toneLock.reset();
    _decoder.reset();
  }

  void applyCalibrationProfile(MicrophoneCalibrationProfile profile) {
    _gain = profile.digitalGain;
    _enableDcBlocker = profile.enableDcBlocker;
    _filter.calibratedDcOffset = profile.calibratedDcOffset;
    _mpm = McleodPitchMethod(
      silenceThreshold: profile.noiseGateThreshold,
      minClarity: _effectiveMinClarity,
      bridge: _bridge,
    );
    _filter.reset();
    _toneLock.reset();
  }

  void applyInstrumentFilter(InstrumentAcousticFilterConfig config) {
    _filterConfig = config;
    _mpm = McleodPitchMethod(
      silenceThreshold: _mpm.silenceThreshold,
      minClarity: _effectiveMinClarity,
      bridge: _bridge,
    );
    _applyGeometry(resetSliding: false);
    _toneLock.reset();
  }

  double get _effectiveMinClarity => _filterConfig.enabled
      ? _filterConfig.minClarity
      : TunerDspConstants.workerMinClarity;

  /// Procesa un bloque PCM16 little-endian. Devuelve `null` si no hay nada que
  /// reportar (bloque vacio o aun sin muestras suficientes).
  PitchPipelineOutput? processPcm16(Uint8List bytes) {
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

    final total = samples.length;
    int offset = 0;
    bool hasConfirmed = false;
    double confirmedPitch = 0.0;
    double confirmedClarity = 0.0;
    double confirmedRms = 0.0;
    int telemetryLength = 0;
    double latestRms = 0.0;

    while (offset < total) {
      final chunkLen = math.min(_hopSize, total - offset);
      _pushToSlidingWindow(samples, offset, chunkLen);
      offset += chunkLen;

      if (_filled >= _firstEstimateSamples) {
        final result = _mpm.estimatePitch(
          Float64List.sublistView(_sliding, 0, _filled),
          sampleRate: _sampleRate,
          scratch: _mpmScratch,
        );
        latestRms = result.rms;

        if (result.pitched) {
          final confirmed = _toneLock.processFrame(
            rawPitchHz: result.pitchHz,
            clarity: result.clarity,
            config: _filterConfig,
          );
          if (confirmed != null) {
            hasConfirmed = true;
            confirmedPitch = confirmed;
            confirmedClarity = result.clarity;
            confirmedRms = result.rms;
            telemetryLength = math.min(
              TunerDspConstants.telemetryWindowSamples,
              _filled,
            );
            // Instantanea de la cola de la ventana: el buffer deslizante se
            // sobrescribira en los hops siguientes del mismo bloque.
            _telemetryWindow.setRange(
              0,
              telemetryLength,
              _sliding,
              _filled - telemetryLength,
            );
          }
        } else {
          _toneLock.reset();
        }
      }
    }

    _rmsThrottleCounter++;
    final shouldSendRms = (_rmsThrottleCounter % 2 == 0);

    if (hasConfirmed) {
      return PitchPipelineOutput(
        confirmedPitchHz: confirmedPitch,
        clarity: confirmedClarity,
        rms: confirmedRms,
        window: Float64List.sublistView(_telemetryWindow, 0, telemetryLength),
      );
    }
    if (shouldSendRms && _filled >= _firstEstimateSamples) {
      return PitchPipelineOutput(
        confirmedPitchHz: null,
        clarity: 0.0,
        rms: latestRms,
        window: null,
      );
    }
    return null;
  }

  void _pushToSlidingWindow(Float64List source, int offset, int chunkLen) {
    final n = _windowSize;
    if (chunkLen >= n) {
      _sliding.setRange(0, n, source, offset + chunkLen - n);
      _filled = n;
    } else if (_filled + chunkLen > n) {
      final keep = n - chunkLen;
      _sliding.setRange(0, keep, _sliding, chunkLen);
      _sliding.setRange(keep, n, source, offset);
      _filled = n;
    } else {
      _sliding.setRange(_filled, _filled + chunkLen, source, offset);
      _filled += chunkLen;
    }
  }
}
