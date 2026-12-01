import 'dart:math' as math;
import 'dart:typed_data';

/// Cuadro inmutable de audio PCM con metrologia acustica en decibelios Full
/// Scale (dBFS) y muestras normalizadas en coma flotante bajo demanda.
///
/// La conversion a [Float32List] es perezosa: la ruta del afinador solo
/// necesita [rawBytes] (que se transfiere al Isolate DSP) y las metricas
/// [rmsDb] / [peakDb], que se calculan en una unica pasada sobre los bytes sin
/// reservar memoria. Solo los consumidores que leen [samples] pagan la copia.
class AudioPcmFrame {
  /// Bytes PCM 16-bit little-endian con signo tal como los entrego el plugin.
  final Uint8List rawBytes;

  /// Frecuencia de muestreo efectiva del cuadro, en Hz.
  final int sampleRate;
  final int channels;
  final int timestampMicros;
  final double rmsDb;
  final double peakDb;

  Float32List? _samples;

  AudioPcmFrame({
    required Float32List samples,
    required this.rawBytes,
    required this.sampleRate,
    required this.channels,
    required this.timestampMicros,
    required this.rmsDb,
    required this.peakDb,
  }) : _samples = samples;

  AudioPcmFrame._lazy({
    required this.rawBytes,
    required this.sampleRate,
    required this.channels,
    required this.timestampMicros,
    required this.rmsDb,
    required this.peakDb,
  });

  /// Muestras normalizadas en $[-1, 1)$. Se materializan en la primera lectura
  /// y se reutilizan en lecturas posteriores.
  Float32List get samples => _samples ??= _decodePcm16(rawBytes);

  /// `true` si [samples] ya se materializo (diagnostico de copias evitadas).
  bool get samplesMaterialized => _samples != null;

  static Float32List _decodePcm16(Uint8List bytes) {
    final numSamples = bytes.lengthInBytes ~/ 2;
    final out = Float32List(numSamples);
    final byteData = ByteData.sublistView(bytes);
    for (int i = 0; i < numSamples; i++) {
      out[i] = byteData.getInt16(i * 2, Endian.little) / _int16Scale;
    }
    return out;
  }

  /// Divisor de normalizacion: $2^{15}$, de modo que $-32768 \mapsto -1.0$.
  static const double _int16Scale = 32768.0;

  /// Construye un cuadro a partir de un buffer de bytes PCM crudos (16-bit little-endian con signo).
  ///
  /// RMS y pico se calculan en una sola pasada sobre [bytes], sin crear el
  /// arreglo de muestras normalizadas.
  factory AudioPcmFrame.fromPcm16Bytes({
    required Uint8List bytes,
    int sampleRate = 44100,
    int channels = 1,
    int? timestampMicros,
  }) {
    final numSamples = bytes.lengthInBytes ~/ 2;
    final byteData = ByteData.sublistView(bytes);

    double sumSquares = 0.0;
    double maxPeak = 0.0;

    for (int i = 0; i < numSamples; i++) {
      final normalized = byteData.getInt16(i * 2, Endian.little) / _int16Scale;
      sumSquares += normalized * normalized;
      final absVal = normalized.abs();
      if (absVal > maxPeak) maxPeak = absVal;
    }

    final rms = numSamples > 0 ? math.sqrt(sumSquares / numSamples) : 0.0;
    final rmsDb = rms > 1e-5
        ? (20.0 * math.log(rms) / math.ln10).clamp(-100.0, 0.0)
        : -100.0;
    final peakDb = maxPeak > 1e-5
        ? (20.0 * math.log(maxPeak) / math.ln10).clamp(-100.0, 0.0)
        : -100.0;

    return AudioPcmFrame._lazy(
      rawBytes: bytes,
      sampleRate: sampleRate,
      channels: channels,
      timestampMicros: timestampMicros ?? DateTime.now().microsecondsSinceEpoch,
      rmsDb: rmsDb,
      peakDb: peakDb,
    );
  }

  /// Genera un cuadro de silencio digital de tamaño especificado.
  factory AudioPcmFrame.silence({
    int numSamples = 1024,
    int sampleRate = 44100,
    int channels = 1,
  }) {
    return AudioPcmFrame(
      samples: Float32List(numSamples),
      rawBytes: Uint8List(numSamples * 2),
      sampleRate: sampleRate,
      channels: channels,
      timestampMicros: DateTime.now().microsecondsSinceEpoch,
      rmsDb: -100.0,
      peakDb: -100.0,
    );
  }
}
