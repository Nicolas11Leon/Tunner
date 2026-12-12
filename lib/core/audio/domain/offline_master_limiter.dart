import 'dart:math' as math;
import 'dart:typed_data';
import 'audio_dsp_constants.dart';

/// Limitador maestro look-ahead de fase cero para procesamiento offline.
///
/// Inspecciona el pico maximo en una ventana futura `[i, i + L)` mediante una
/// cola monotonica O(N) y aplica una envolvente suave ataque/relajacion sin
/// introducir retardo de muestras ni desplazamiento de fase en los clips.
class OfflineMasterLimiter {
  /// Techo lineal por defecto: 0.998 (~ -0.017 dBFS). Evita desbordamiento en
  /// cuantizacion PCM 16/24-bit preservando > 0.99 de excursion dinamica util.
  static const double defaultCeilingLinear = LimiterDspConstants.defaultCeiling;

  /// Ventana de anticipacion look-ahead: 5.0 ms (220 muestras a 44.1 kHz).
  static const double defaultLookaheadMs =
      LimiterDspConstants.defaultLookaheadMs;

  /// Constante de tiempo de ataque de envolvente: 1.5 ms para atenuacion suave
  /// de transitorios dentro de la ventana look-ahead.
  static const double defaultAttackMs = LimiterDspConstants.defaultAttackMs;

  /// Constante de tiempo de recuperacion exponencial: 50.0 ms.
  static const double defaultReleaseMs = LimiterDspConstants.defaultReleaseMs;

  static const double _minPeakDenom = LimiterDspConstants.minimumPeak;

  const OfflineMasterLimiter._();

  /// Limita in-place un buffer monoaural [samples] y retorna la reduccion maxima
  /// aplicada en decibelios (<= 0.0 dB).
  static double processMonoInPlace(
    Float64List samples, {
    required int sampleRate,
    double ceilingLinear = defaultCeilingLinear,
    double lookaheadMs = defaultLookaheadMs,
    double attackMs = defaultAttackMs,
    double releaseMs = defaultReleaseMs,
  }) {
    if (samples.isEmpty) return 0.0;
    return processStereoInPlace(
      left: samples,
      right: null,
      sampleRate: sampleRate,
      ceilingLinear: ceilingLinear,
      lookaheadMs: lookaheadMs,
      attackMs: attackMs,
      releaseMs: releaseMs,
    );
  }

  /// Limita in-place canales estereo acoplados ([left] y opcionalmente [right])
  /// manteniendo la imagen estereo intacta. Retorna reduccion maxima en dB (<= 0.0).
  static double processStereoInPlace({
    required Float64List left,
    Float64List? right,
    required int sampleRate,
    double ceilingLinear = defaultCeilingLinear,
    double lookaheadMs = defaultLookaheadMs,
    double attackMs = defaultAttackMs,
    double releaseMs = defaultReleaseMs,
  }) {
    final int len = right != null
        ? math.min(left.length, right.length)
        : left.length;
    if (len <= 0) return 0.0;

    final int sr = sampleRate > 0 ? sampleRate : 44100;
    final double ceiling = ceilingLinear.isFinite && ceilingLinear > 0.0
        ? ceilingLinear.clamp(0.05, 1.0)
        : defaultCeilingLinear;

    final int lookaheadSamples = math.max(
      1,
      (lookaheadMs * LimiterDspConstants.millisecondsToSeconds * sr).round(),
    );
    final double attackCoeff =
        1.0 -
        math.exp(
          -1.0 /
              math.max(
                1.0,
                attackMs * LimiterDspConstants.millisecondsToSeconds * sr,
              ),
        );
    final double releaseCoeff =
        1.0 -
        math.exp(
          -1.0 /
              math.max(
                1.0,
                releaseMs * LimiterDspConstants.millisecondsToSeconds * sr,
              ),
        );

    // Magnitud de pico enlazada por trama
    final peaks = Float64List(len);
    for (int i = 0; i < len; i++) {
      final double l = left[i].isFinite ? left[i].abs() : 0.0;
      final double r = (right != null && right[i].isFinite)
          ? right[i].abs()
          : 0.0;
      peaks[i] = l > r ? l : r;
    }

    // Maximo deslizante O(N) sobre la ventana [i, min(len, i + lookaheadSamples))
    final deque = Int32List(len);
    int head = 0;
    int tail = 0;
    int pushedEnd = 0;

    double envelopeGain = 1.0;
    double minGainApplied = 1.0;

    for (int i = 0; i < len; i++) {
      final int winEnd = math.min(len, i + lookaheadSamples);
      while (pushedEnd < winEnd) {
        final double val = peaks[pushedEnd];
        while (tail > head && peaks[deque[tail - 1]] <= val) {
          tail--;
        }
        deque[tail++] = pushedEnd;
        pushedEnd++;
      }
      while (head < tail && deque[head] < i) {
        head++;
      }

      final double windowMax = head < tail ? peaks[deque[head]] : 0.0;
      final double targetGain =
          (windowMax > ceiling && windowMax > _minPeakDenom)
          ? (ceiling / windowMax)
          : 1.0;

      if (targetGain < envelopeGain) {
        envelopeGain += attackCoeff * (targetGain - envelopeGain);
      } else {
        envelopeGain += releaseCoeff * (targetGain - envelopeGain);
      }

      double g = envelopeGain;
      final double instantPeak = peaks[i];
      if (instantPeak > ceiling && instantPeak * g > ceiling) {
        g = ceiling / instantPeak;
        envelopeGain = g;
      }
      if (g < minGainApplied) {
        minGainApplied = g;
      }

      final double sL = left[i].isFinite ? left[i] : 0.0;
      left[i] = (sL * g).clamp(-ceiling, ceiling);
      if (right != null) {
        final double sR = right[i].isFinite ? right[i] : 0.0;
        right[i] = (sR * g).clamp(-ceiling, ceiling);
      }
    }

    if (minGainApplied >= 0.999999) {
      return 0.0;
    }
    return 20.0 * (math.log(minGainApplied) / math.ln10);
  }
}
