import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/ffi/i_native_dsp_bridge.dart';
import '../../../core/audio/domain/ffi/native_dsp_bridge_fallback.dart';

/// Cancelador Adaptativo de Eco Acustico (AEC) basado en filtro FIR NLMS
/// (Normalized Least Mean Squares) con detector de doble habla (DTD).
///
/// Todos los buffers de coeficientes, historia y anillo de referencia se
/// preasignan en construccion para garantizar cero asignaciones en tiempo real
/// durante el bucle de practica. Puede acelerar el kernel via [INativeDspBridge]
/// o ejecutarse en Dart puro deterministicamente.
class NlmsAdaptiveEchoCanceller {
  static const int defaultTapCount = 256;
  static const int defaultRefRingCapacity = 16384;
  static const int defaultBlockScratchCapacity = 4096;

  final int tapCount;
  final INativeDspBridge _bridge;

  final Float32List _weights;
  final Float32List _refHistory;
  final Float32List _state = Float32List(8);
  final Float32List _refRing;
  int _refReadIdx = 0;
  int _refWriteIdx = 0;
  int _refAvailable = 0;

  Float32List _micScratch = Float32List(defaultBlockScratchCapacity);
  Float32List _refScratch = Float32List(defaultBlockScratchCapacity);
  Float32List _outScratch = Float32List(defaultBlockScratchCapacity);

  bool _enabled;

  NlmsAdaptiveEchoCanceller({
    this.tapCount = defaultTapCount,
    double stepSize = 0.5,
    double dtdThreshold = 1.5,
    double leakage = 1e-6,
    int refRingCapacity = defaultRefRingCapacity,
    bool enabled = false,
    INativeDspBridge? bridge,
  }) : assert(tapCount >= 16 && tapCount <= 4096),
       _enabled = enabled,
       _bridge = bridge ?? const NativeDspBridgeFallback(),
       _weights = Float32List(tapCount),
       _refHistory = Float32List(tapCount * 2),
       _refRing = Float32List(math.max(256, refRingCapacity)) {
    configure(stepSize: stepSize, dtdThreshold: dtdThreshold, leakage: leakage);
  }

  /// Indica si el filtrado adaptativo AEC esta habilitado (opt-in).
  bool get isEnabled => _enabled;

  /// Ultima estimacion de Echo Return Loss Enhancement (ERLE) en dB.
  double get erleDb => _state[7];

  /// Cantidad de muestras de referencia actualmente encoladas en el anillo.
  int get availableReferenceSamples => _refAvailable;

  /// Habilita o deshabilita el cancelador adaptativo. Al deshabilitar, limpia
  /// el anillo de referencia para evitar desalineacion al reactivar.
  void setEnabled(bool enabled) {
    if (_enabled == enabled) return;
    _enabled = enabled;
    if (!enabled) {
      clearReferenceBuffer();
    }
  }

  /// Actualiza los parametros de convergencia NLMS y umbral DTD.
  void configure({double? stepSize, double? dtdThreshold, double? leakage}) {
    if (stepSize != null) {
      _state[4] = stepSize.clamp(0.0, 1.95);
    }
    if (dtdThreshold != null) {
      _state[5] = dtdThreshold.clamp(0.1, 16.0);
    }
    if (leakage != null) {
      _state[6] = leakage.clamp(0.0, 0.01);
    }
  }

  /// Encola muestras mono de la senal de referencia (metronomo / backing track).
  void pushReferenceSamples(List<double> samples) {
    if (samples.isEmpty) return;
    final cap = _refRing.length;
    for (int i = 0; i < samples.length; i++) {
      final s = samples[i];
      _refRing[_refWriteIdx] = s.isFinite ? s : 0.0;
      _refWriteIdx = (_refWriteIdx + 1) % cap;
      if (_refAvailable < cap) {
        _refAvailable++;
      } else {
        _refReadIdx = (_refReadIdx + 1) % cap;
      }
    }
  }

  /// Procesa in-situ [micSamples] restando el eco estimado de [explicitReference]
  /// (si se provee) o del anillo de referencia encolado.
  void processFloat64InPlace(
    Float64List micSamples, {
    Float32List? explicitReference,
  }) {
    if (!_enabled || micSamples.isEmpty) return;
    final len = micSamples.length;
    _ensureBlockScratch(len);

    for (int i = 0; i < len; i++) {
      final m = micSamples[i];
      _micScratch[i] = m.isFinite ? m : 0.0;
    }

    if (explicitReference != null) {
      final copyLen = math.min(len, explicitReference.length);
      _refScratch.setRange(0, copyLen, explicitReference);
      for (int i = copyLen; i < len; i++) {
        _refScratch[i] = 0.0;
      }
    } else {
      _pullReferenceBlock(len);
    }

    final ok = _bridge.processAecNlms(
      micIn: Float32List.sublistView(_micScratch, 0, len),
      refIn: Float32List.sublistView(_refScratch, 0, len),
      out: Float32List.sublistView(_outScratch, 0, len),
      weights: _weights,
      refHistory: _refHistory,
      state: _state,
      tapCount: tapCount,
    );
    if (!ok) return;

    for (int i = 0; i < len; i++) {
      micSamples[i] = _outScratch[i];
    }
  }

  void _pullReferenceBlock(int len) {
    final cap = _refRing.length;
    final toRead = math.min(len, _refAvailable);
    for (int i = 0; i < toRead; i++) {
      _refScratch[i] = _refRing[_refReadIdx];
      _refReadIdx = (_refReadIdx + 1) % cap;
    }
    _refAvailable -= toRead;
    for (int i = toRead; i < len; i++) {
      _refScratch[i] = 0.0;
    }
  }

  void _ensureBlockScratch(int len) {
    if (_micScratch.length >= len) return;
    _micScratch = Float32List(len);
    _refScratch = Float32List(len);
    _outScratch = Float32List(len);
  }

  /// Limpia unicamente el anillo de referencia pendiente.
  void clearReferenceBuffer() {
    _refReadIdx = 0;
    _refWriteIdx = 0;
    _refAvailable = 0;
  }

  /// Reinicia pesos adaptativos, historia y estadisticas conservando capacidad.
  void reset() {
    _weights.fillRange(0, _weights.length, 0.0);
    _refHistory.fillRange(0, _refHistory.length, 0.0);
    _state[0] = 0.0;
    _state[1] = 0.0;
    _state[2] = 0.0;
    _state[3] = 0.0;
    _state[7] = 0.0;
    clearReferenceBuffer();
  }
}
