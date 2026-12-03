import 'dart:math' as math;

/// Ley logaritmica calibrada en decibelios para faders de consola DJ.
///
/// Mapea la posicion normalizada del fader $u \in [0.0, 1.0]$ a decibelios:
/// - $u \le 0.004 \implies -96.0\text{ dB}$ (piso PCM de 16 bits, ganancia lineal exacta $0.0$).
/// - $u > 0.004 \implies 40.0 \cdot \log_{10}(u)\text{ dB}$ ($u = 1.0 \implies 0.0\text{ dB}$, $u \approx 0.7071 \implies -6.02\text{ dB}$).
abstract final class DjFaderLaw {
  static const double silenceDb = -96.0;
  static const double _minActivePosition = 0.004;

  static double faderPositionToDb(double position) {
    if (!position.isFinite || position <= _minActivePosition) {
      return silenceDb;
    }
    final double clamped = position.clamp(_minActivePosition, 1.0);
    final double db = 40.0 * (math.log(clamped) / math.ln10);
    return db <= silenceDb ? silenceDb : db.clamp(silenceDb, 0.0);
  }

  static double dbToLinear(double db) {
    if (!db.isFinite || db <= silenceDb) {
      return 0.0;
    }
    final double safeDb = db.clamp(silenceDb, 24.0);
    return math.pow(10.0, safeDb / 20.0).toDouble();
  }

  static double faderPositionToLinear(double position) {
    return dbToLinear(faderPositionToDb(position));
  }

  static double linearToDb(double linear) {
    if (!linear.isFinite || linear <= 1.584893192e-5) {
      return silenceDb;
    }
    return (20.0 * (math.log(linear) / math.ln10)).clamp(silenceDb, 24.0);
  }

  static String formatDb(double db) {
    if (!db.isFinite || db <= silenceDb + 0.5) {
      return '-inf dB';
    }
    final String sign = db > 0.05 ? '+' : '';
    return '$sign${db.toStringAsFixed(1)} dB';
  }
}
