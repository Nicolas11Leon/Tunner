import 'dart:typed_data';

/// Contrato formal de dominio para la pasarela de procesamiento digital de señales (DSP)
/// acelerado por hardware mediante bibliotecas nativas C/C++/Rust o fallback en Dart puro.
abstract class INativeDspBridge {
  /// Indica si la biblioteca nativa C/Rust está cargada y activa en el sistema.
  bool get isNativeAvailable;

  /// Nombre descriptivo del motor de ejecución activo ('Native C/Rust SIMD' o 'Pure Dart SIMD Fallback').
  String get engineName;

  /// Aplica una ganancia escalar continua sobre un búfer de audio en bloque.
  void applyGain(Float32List buffer, double gain);

  /// Realiza la suma vectorial en bloque de dos señales de entrada (mezcla digital):
  /// [out] = [a] + [b]
  void vectorSum(Float32List a, Float32List b, Float32List out);

  /// Calcula la autocorrelación normalizada de una señal de entrada para estimación
  /// de periodo fundamental o análisis de fase:
  /// r[k] = sum_{n} x[n] * x[n + k]
  void autoCorrelate(Float32List input, Float32List output);

  /// Calcula la Funcion de Diferencia Cuadrada Normalizada (NSDF) para los
  /// retardos [0..min(maxLag, input.length - 2)] mediante FFT (Wiener-Khinchin).
  ///
  /// Retorna `true` si el motor nativo completo el calculo en [nsdfOut], o
  /// `false` si se debe usar el respaldo en Dart puro.
  bool computeNsdf(Float64List input, Float64List nsdfOut, int maxLag);

  /// Ejecuta un bloque del filtro adaptativo NLMS para Cancelacion de Eco Acustico (AEC).
  ///
  /// Opera sobre buffers preasignados (`weights` de longitud `tapCount`,
  /// `refHistory` de longitud `2 * tapCount`, `state` de longitud `8`) sin
  /// asignaciones en tiempo real. Retorna `true` si el bloque fue procesado.
  bool processAecNlms({
    required Float32List micIn,
    required Float32List refIn,
    required Float32List out,
    required Float32List weights,
    required Float32List refHistory,
    required Float32List state,
    required int tapCount,
  });
}
