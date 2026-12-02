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
/// caudal de muestras por unidad de tiempo monotono sobre **ventanas
/// disjuntas**: la tasa de cada punto de control es
///
/// $$\hat{f_s} = \frac{\sum n_k}{t_k - t_a}$$
///
/// donde $t_a$ es el instante de llegada del bloque que cerro el punto de
/// control anterior (o el fin del calentamiento) y $n_k$ las muestras de los
/// bloques posteriores a $t_a$. Las muestras del bloque que fija $t_a$ se
/// excluyen porque terminaron de capturarse en $t_a$. Dos mediciones
/// consecutivas nunca comparten muestras ni intervalo de tiempo, de modo que
/// una misma anomalia no puede contarse como dos confirmaciones.
/// Derivacion de las constantes:
///
/// - **Calentamiento [warmupMicros] = 500 ms.** Al abrir la captura, el
///   servidor de audio (PulseAudio, WASAPI) puede entregar de golpe un
///   pre-buffer acumulado de hasta ~250 ms en la segunda llegada: esas
///   muestras corresponden a tiempo anterior a $t_0$ y sesgarian la tasa en
///   $+250\text{ ms}/2\text{ s} = +12.5\%$ en la primera ventana. Se descarta
///   un intervalo de $2 \times 250\text{ ms} = 500\text{ ms}$ (margen 2x) antes
///   de anclar la primera ventana.
/// - **Ventana minima [checkpointMicros] = 2 s.** El error de medida esta
///   acotado por la irregularidad de entrega, como maximo un bloque
///   $B/f_s$ (con $B = 1024$, $23.2\text{ ms}$): $\delta \le (B/f_s)/T =
///   0.0232/2 = 1.16\%$ para $T = 2\text{ s}$. Cada ventana dura al menos
///   $T$.
/// - **Tolerancia de ajuste [snapTolerance] = 4 %.** Las frecuencias
///   estandar adyacentes mas proximas son $44100$ y $48000\text{ Hz}$
///   (razon $1.0884$); la mitad geometrica es $\sqrt{1.0884} - 1 = 4.3\%$.
///   Con 4 % ($< 4.3\%$) ninguna medida puede ajustarse a dos candidatos, y
///   $1.16\% \ll 4\%$ deja margen para la irregularidad medida.
/// - **Confirmacion en [requiredConsecutiveAgreements] = 2 ventanas
///   disjuntas consecutivas.** Un unico tramo con estancamiento (jank) de $s$
///   segundos sesga la medida de la ventana que lo contiene en $s/T_w$;
///   exigir dos ventanas independientes ajustadas al mismo valor distinto del
///   nominal evita corregir por un evento transitorio.
/// - **Bloque tardio.** Si un bloque llega con $t - t_a \ge 2T$ (estancamiento
///   largo), se evalua **un solo** punto de control y la ventana se reancla en
///   ese bloque; no se disparan puntos de control en cadena con la misma
///   medida.
/// - **[maxCheckpoints] = 4** acota el trabajo: tras ello la frecuencia queda
///   fija y el estimador deja de consumir CPU. La correccion llega como
///   minimo a $0.5 + 2 \times 2 = 4.5\text{ s}$; hasta entonces las muestras
///   se etiquetan con la frecuencia nominal (hasta $\pm 146$ cents de error
///   si la plataforma entrega 44100 vs 48000 Hz).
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

  /// Intervalo inicial descartado antes de anclar la primera ventana, en
  /// microsegundos (500 ms = 2 x pre-buffer maximo de 250 ms).
  static const int warmupMicros = 500000;

  /// Duracion minima de cada ventana disjunta, en microsegundos (2 s).
  static const int checkpointMicros = 2000000;

  /// Numero maximo de puntos de control evaluados (ventana total 8 s).
  static const int maxCheckpoints = 4;

  /// Coincidencias consecutivas necesarias para sustituir la frecuencia nominal.
  static const int requiredConsecutiveAgreements = 2;

  /// Frecuencia negociada con la plataforma antes de medir, en Hz.
  final int nominalRate;

  int _effectiveRate;
  int? _firstMicros;
  int? _anchorMicros;
  int _samplesSinceAnchor = 0;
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
    final first = _firstMicros;
    if (first == null) {
      _firstMicros = nowMicros;
      return false;
    }
    final anchor = _anchorMicros;
    if (anchor == null) {
      // Calentamiento: se ignora todo bloque (incluido un pre-buffer en rafaga)
      // hasta que transcurre warmupMicros; el bloque que lo cumple fija t_a.
      if (nowMicros - first >= warmupMicros) _anchorMicros = nowMicros;
      return false;
    }
    _samplesSinceAnchor += sampleCount;
    final elapsed = nowMicros - anchor;
    if (elapsed < checkpointMicros) return false;

    _checkpointsEvaluated++;
    final measured = _samplesSinceAnchor * 1000000.0 / elapsed;
    // Reancla: la siguiente ventana empieza aqui (disjunta de la actual).
    _anchorMicros = nowMicros;
    _samplesSinceAnchor = 0;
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
