import 'dart:math' as math;
import 'dart:typed_data';

/// Referencia y estimación en PCM16 mono. Véase DOC_VAULT12_LOOPBACK.
abstract final class VaultLoopbackSignal {
  static const double durationSeconds = 0.16;
  static const double maxDelaySeconds = 0.75;
  static const double minCorrelation = 0.65;
  static const double peakMargin = 0.08;

  /// Barrido lineal de 600 a 2400 Hz con ventana Hann y amplitud 0,25.
  static Uint8List reference(int rate) {
    final count = (rate * durationSeconds).round();
    final bytes = Uint8List(count * 2);
    final view = ByteData.sublistView(bytes);
    for (var i = 0; i < count; i++) {
      final t = i / rate;
      final phase =
          2 *
          math.pi *
          (600 * t + (2400 - 600) * t * t / (2 * durationSeconds));
      final window = 0.5 - 0.5 * math.cos(2 * math.pi * i / (count - 1));
      view.setInt16(
        i * 2,
        (8191 * window * math.sin(phase)).round(),
        Endian.little,
      );
    }
    return bytes;
  }

  /// Correlación normalizada; devuelve null si falta señal o hay dos máximos similares.
  /// El diezmado de la suma conserva todos los desplazamientos candidatos.
  static ({int delay, double score})? estimate(
    Uint8List reference,
    Uint8List captured,
    int rate,
  ) {
    final r = ByteData.sublistView(reference);
    final c = ByteData.sublistView(captured);
    final n = reference.length ~/ 2;
    final maxLag = math.min(
      (rate * maxDelaySeconds).round(),
      captured.length ~/ 2 - n,
    );
    if (n < 2 || maxLag < 0) return null;
    const stride = 4;
    double energy = 0;
    for (var i = 0; i < n; i += stride) {
      final x = r.getInt16(i * 2, Endian.little).toDouble();
      energy += x * x;
    }
    if (energy == 0) return null;
    final scores = Float64List(maxLag + 1);
    var best = 0.0;
    var lag = 0;
    for (var k = 0; k <= maxLag; k++) {
      var dot = 0.0;
      var power = 0.0;
      for (var i = 0; i < n; i += stride) {
        final x = r.getInt16(i * 2, Endian.little);
        final y = c.getInt16((i + k) * 2, Endian.little);
        dot += x * y;
        power += y * y;
      }
      final score = power == 0 ? 0.0 : dot.abs() / math.sqrt(energy * power);
      scores[k] = score;
      if (score > best) {
        best = score;
        lag = k;
      }
    }
    if (best < minCorrelation) return null;
    final exclusion = (rate * 0.02).round();
    for (var k = 0; k <= maxLag; k++) {
      if ((k - lag).abs() > exclusion && scores[k] > best - peakMargin) {
        return null;
      }
    }
    return (delay: lag, score: best);
  }

  /// Construye RIFF PCM16 mono sin convertir cada muestra a coma flotante.
  static Uint8List wav(Uint8List pcm, int rate) {
    final bytes = Uint8List(44 + pcm.length);
    final d = ByteData.sublistView(bytes);
    void tag(int offset, String value) =>
        bytes.setRange(offset, offset + value.length, value.codeUnits);
    tag(0, 'RIFF');
    d.setUint32(4, 36 + pcm.length, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    d.setUint32(16, 16, Endian.little);
    d.setUint16(20, 1, Endian.little);
    d.setUint16(22, 1, Endian.little);
    d.setUint32(24, rate, Endian.little);
    d.setUint32(28, rate * 2, Endian.little);
    d.setUint16(32, 2, Endian.little);
    d.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    d.setUint32(40, pcm.length, Endian.little);
    bytes.setRange(44, bytes.length, pcm);
    return bytes;
  }
}
