import 'dart:typed_data';

import 'ffi/i_native_dsp_bridge.dart';

/// Resultado cuantitativo de la ejecución del benchmark determinista del motor DSP.
class DspBenchmarkResult {
  final String engineName;
  final bool isNative;
  final int iterations;
  final int blockSize;
  final int elapsedMicroseconds;
  final double throughputMegaSamplesPerSec;

  const DspBenchmarkResult({
    required this.engineName,
    required this.isNative,
    required this.iterations,
    required this.blockSize,
    required this.elapsedMicroseconds,
    required this.throughputMegaSamplesPerSec,
  });

  @override
  String toString() {
    return 'DspBenchmarkResult(engine: $engineName, native: $isNative, time: ${elapsedMicroseconds}us, throughput: ${throughputMegaSamplesPerSec.toStringAsFixed(2)} MSamples/s)';
  }
}

/// Contrato de dominio puro para la cadena de masterización de audio y mezcla multicanal.
abstract class IStudioMasterDspChain {
  /// Acceso al puente DSP subyacente (nativo o fallback).
  INativeDspBridge get bridge;

  /// Procesa un bloque de audio estéreo aplicando volumen maestro, mute, atenuación (dim)
  /// y colapso de fase monoaural mediante primitivas vectoriales aceleradas.
  void processMasterBlock(
    Float32List left,
    Float32List right, {
    double masterGain = 1.0,
    bool isMuted = false,
    bool isDimmed = false,
    bool isMono = false,
  });

  /// Suma linealmente un conjunto de canales de audio con sus respectivas ganancias ponderadas.
  void mixChannels(
    List<Float32List> channels,
    List<double> gains,
    Float32List out,
  );

  /// Ejecuta autocorrelación directa en el dominio temporal para estimación de pitch fundamental.
  void computeCorrelations(Float32List input, Float32List output);

  /// Ejecuta una prueba de rendimiento estandarizada del motor DSP.
  DspBenchmarkResult runBenchmark({int iterations = 100, int blockSize = 2048});

  /// Libera los buffers temporales scratch asignados por la cadena de masterización.
  void dispose();
}
