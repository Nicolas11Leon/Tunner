/// Estimador de la frecuencia de muestreo efectiva entregada por la plataforma.
///
/// Los plugins de captura (por ejemplo `record`) aceptan una frecuencia
/// solicitada en su configuracion, pero ninguno expone la frecuencia que el
/// sistema operativo realmente entrega: el hardware o el servidor de audio
/// pueden negociar otra. Un desajuste $\varepsilon = \hat{f_s}/f_s - 1$ desplaza
/// el tono estimado por $1200 \cdot \log_2(1 + \varepsilon)$ cents (unos
/// $146\text{ cents}$ si se asumen $44100\text{ Hz}$ sobre una captura real a
/// $48000\text{ Hz}$), por lo que el DSP debe conocer la frecuencia efectiva.
///
/// Este estimador es Dart puro (sin dependencias de plataforma). Mide el
/// caudal de muestras por unidad de tiempo monotono:
///
/// $$\hat{f_s} = \frac{\sum n_k}{t_k - t_0}$$
///
/// donde $t_0$ es la llegada del primer bloque (sus muestras se excluyen porque
/// terminaron de capturarse en $t_0$) y $n_k$ las muestras de los bloques
/// posteriores. Derivacion de las constantes:
///
/// - **Ventana minima [checkpointMicros] = 2 s.** El error de medida esta
///   acotado por la irregularidad de entrega, como maximo un bloque
///   $B/f_s$ (con $B = 1024$, $23.2\text{ ms}$): $\delta \le (B/f_s)/T =
///   0.0232/2 = 1.16\%$ para $T = 2\text{ s}$.
/// - **Tolerancia de ajuste [snapTolerance] = 4 %.** Las frecuencias
///   estandar adyacentes mas proximas son $44100$ y $48000\text{ Hz}$
///   (razon $1.0884$); la mitad geometrica es $\sqrt{1.0884} - 1 = 4.3\%$.
///   Con 4 % ($< 4.3\%$) ninguna medida puede ajustarse a dos candidatos, y
///   $1.16\% \ll 4\%$ deja margen para la irregularidad medida.
/// - **Confirmacion en [requiredConsecutiveAgreements] = 2 puntos de control
///   consecutivos.** Un unico tramo con estancamiento (jank) de $s$ segundos
///   sesga la medida en $s/T$; exigir dos medidas ajustadas al mismo valor
///   distinto del nominal evita corregir por un evento transitorio.
/// - **[maxCheckpoints] = 4** (ventana total 8 s) acota el trabajo: tras ello
///   la frecuencia queda fija y el estimador deja de consumir CPU.
///
/// En caso de duda (medida fuera de toda tolerancia) se conserva la
/// frecuencia nominal; el fallo seguro es "no corregir", nunca ajustar a un
/// valor erroneo.
class SampleRateEstimator {
  /// Frecuencias de muestreo estandar de captura PCM, en Hz.
  static const List<int> standardRates = <int>[
    8000,
    11025,
    16000,
    22050,
    32000,
    44100,
    48000,
    88200,
    96000,
  ];

  /// Tolerancia relativa para ajustar una medida a una frecuencia estandar.
  static const double snapTolerance = 0.04;

  /// Separacion entre puntos de control, en microsegundos (2 s).
  static const int checkpointMicros = 2000000;

  /// Numero maximo de puntos de control evaluados (ventana total 8 s).
  static const int maxCheckpoints = 4;

  /// Coincidencias consecutivas necesarias para sustituir la frecuencia nominal.
  static const int requiredConsecutiveAgreements = 2;

  /// Frecuencia negociada con la plataforma antes de medir, en Hz.
  final int nominalRate;

  int _effectiveRate;
  int? _baseMicros;
  int _samplesSinceBase = 0;
  int _checkpointsEvaluated = 0;
  int? _candidate;
  int _agreements = 0;
  bool _settled = false;

  SampleRateEstimator({required this.nominalRate})
    : assert(nominalRate > 0, 'nominalRate debe ser positivo'),
      _effectiveRate = nominalRate;

  /// Frecuencia de muestreo efectiva vigente, en Hz.
  int get effectiveRate => _effectiveRate;

  /// `true` cuando el estimador dejo de medir (ventana agotada o corregido).
  bool get isSettled => _settled;

  /// Devuelve la frecuencia estandar mas cercana a [measuredHz] dentro de
  /// [snapTolerance], o `null` si ninguna cumple.
  static int? snapToStandardRate(double measuredHz) {
    int? best;
    double bestDistance = snapTolerance;
    for (final rate in standardRates) {
      final distance = (measuredHz / rate - 1.0).abs();
      if (distance <= bestDistance) {
        bestDistance = distance;
        best = rate;
      }
    }
    return best;
  }

  /// Registra la llegada de un bloque de [sampleCount] muestras en el instante
  /// monotono [nowMicros]. Devuelve `true` si [effectiveRate] cambio.
  bool addSamples({required int sampleCount, required int nowMicros}) {
    if (_settled || sampleCount <= 0) return false;
    final base = _baseMicros;
    if (base == null) {
      _baseMicros = nowMicros;
      return false;
    }
    _samplesSinceBase += sampleCount;
    final elapsed = nowMicros - base;
    if (elapsed < checkpointMicros * (_checkpointsEvaluated + 1)) return false;

    _checkpointsEvaluated++;
    final measured = _samplesSinceBase * 1000000.0 / elapsed;
    final snapped = snapToStandardRate(measured);
    var changed = false;
    if (snapped == null || snapped == _effectiveRate) {
      _candidate = null;
      _agreements = 0;
    } else if (snapped == _candidate) {
      _agreements++;
    } else {
      _candidate = snapped;
      _agreements = 1;
    }
    if (_candidate != null && _agreements >= requiredConsecutiveAgreements) {
      _effectiveRate = _candidate!;
      changed = true;
      _settled = true;
    } else if (_checkpointsEvaluated >= maxCheckpoints) {
      _settled = true;
    }
    return changed;
  }
}
