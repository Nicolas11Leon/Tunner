import 'dart:math' as math;

/// Constantes DSP del pipeline de deteccion de tono del afinador, con la
/// derivacion matematica de cada una (AGENTS.md, seccion 5.3).
///
/// Todas las magnitudes en muestras dependen de la frecuencia de muestreo
/// **efectiva** $f_s$ entregada por la plataforma, no de la solicitada. Para el
/// rango de la especificacion ($27.5\text{ Hz}$ a $4186\text{ Hz}$) la
/// derivacion completa, con tablas por $f_s$, esta en
/// `docs/03_technical_specifications/capture_pipeline_zero_copy_and_effective_sample_rate_specification.md`.
abstract final class TunerDspConstants {
  /// Umbral RMS de MPM expresado en dBFS: $20\log_{10}(0.005) = -46.0206$.
  /// Se comparte con el productor para dejar de despachar PCM tras el silencio.
  static const double workerSilenceThresholdDbfs = -46.020599913279624;

  /// Duración continua de muestras bajo el umbral antes de dormir el worker.
  static const int workerSilenceSleepAfterMicros = 2000000;

  /// Fundamental mas grave que debe resolverse: $A_0 = 27.5\text{ Hz}$.
  static const double lowestFundamentalHz = 27.5;

  /// Umbral de frecuencia minima (Hz) que separa instrumentos sub-graves de
  /// tesituras medias/agudas ($A_1 = 55.0\text{ Hz}$).
  ///
  /// Con $2.25$ periodos a $48000\text{ Hz}$, $55.0\text{ Hz}$ requiere
  /// $\lceil 2.25 \cdot 48000 / 55.0 \rceil = 1964 \le 2048$ muestras ($42.7\text{ ms}$).
  /// Instrumentos cuya fundamental minima cae por debajo de $55\text{ Hz}$ (bajo
  /// electrico $41.2\text{ Hz}$, contrabajo $30.87\text{ Hz}$, tuba $43.65\text{ Hz}$,
  /// piano $A_0 = 27.5\text{ Hz}$ o modo universal abierto) usan $4096$ muestras
  /// a $44.1/48\text{ kHz}$; guitarra ($82.41\text{ Hz}$) y voz ($65\text{ Hz}$)
  /// usan $2048$ muestras.
  static const double subBassWindowThresholdHz = 55.0;

  /// Periodos de [lowestFundamentalHz] que debe contener la ventana de analisis.
  ///
  /// La NSDF en el retardo $\tau$ suma $N - \tau$ productos. En el pico de
  /// $A_0$, $\tau = f_s/27.5$; con $N \ge 2.25\,\tau$ quedan al menos
  /// $1.25\,\tau$ muestras de solapamiento (mas de un periodo completo), que es
  /// el minimo para que el pico a $\tau$ sea un maximo local distinguible del
  /// lobulo de $2\tau$. Coincide con el criterio del corpus
  /// `AcousticSignalGenerator.windowSizeForSampleRate`.
  static const double minPeriodsInWindow = 2.25;

  /// Ventana de analisis $N$ en muestras: la menor potencia de dos
  /// $\ge \lceil 2.25 \cdot f_s / f_{\text{eff}} \rceil$, donde $f_{\text{eff}}$
  /// es $27.5\text{ Hz}$ si [minFrequencyHz] $< 55\text{ Hz}$ o $55.0\text{ Hz}$
  /// en caso contrario.
  ///
  /// | $f_s$ (Hz) | $N$ sub-grave ($< 55\text{ Hz}$) | $N$ adaptativa ($\ge 55\text{ Hz}$) |
  /// |-----------:|---------------------------------:|------------------------------------:|
  /// | 16000      | 2048 (128.0 ms)                  | 1024 (64.0 ms)                      |
  /// | 44100      | 4096 (92.9 ms)                   | 2048 (46.4 ms)                      |
  /// | 48000      | 4096 (85.3 ms)                   | 2048 (42.7 ms)                      |
  /// | 96000      | 8192 (85.3 ms)                   | 4096 (42.7 ms)                      |
  ///
  /// La potencia de dos permite FFT radix-2 sin relleno adicional y es el
  /// tamano natural de los analisis espectrales aguas abajo.
  static int analysisWindowSamples(
    int sampleRate, {
    double minFrequencyHz = lowestFundamentalHz,
  }) {
    final effectiveMinHz = minFrequencyHz >= subBassWindowThresholdHz
        ? subBassWindowThresholdHz
        : lowestFundamentalHz;
    final minimum = (minPeriodsInWindow * sampleRate / effectiveMinHz).ceil();
    int size = 64;
    while (size < minimum) {
      size <<= 1;
    }
    return size;
  }

  /// Salto nominal entre estimaciones: $N/4$ (solapamiento del $75\,\%$).
  ///
  /// Con $N = 4096$ y $f_s = 44100\text{ Hz}$: $1024$ muestras = $23.2\text{ ms}$,
  /// es decir ~43 actualizaciones/s.
  static int hopSamples(int analysisWindow) => analysisWindow >> 2;

  /// Cota inferior del salto en tiempo real: $256$ muestras ($5.8\text{ ms}$ a $44.1\text{ kHz}$).
  static const int minRealtimeHopSamples = 256;

  /// Cota superior del salto en tiempo real: $512$ muestras ($11.6\text{ ms}$ a $44.1\text{ kHz}$).
  static const int maxRealtimeHopSamples = 512;

  /// Salto en tiempo real acotado a $[256, 512]$ muestras:
  /// $H = \operatorname{clamp}(N / 4, 256, 512)$.
  ///
  /// Mantiene latencia de refresco de $10.7\text{--}11.6\text{ ms}$ ($86\text{--}94\text{ Hz}$)
  /// a $48/44.1\text{ kHz}$ tanto en ventanas de $2048$ como de $4096$ muestras,
  /// amortizada por la complejidad $O(N \log N)$ de la NSDF por FFT.
  static int realtimeHopSamples(int analysisWindow) =>
      (analysisWindow >> 2).clamp(minRealtimeHopSamples, maxRealtimeHopSamples);

  /// Antiguedad maxima aceptada para un cuadro PCM en cola del worker DSP ($45\text{ ms}$).
  ///
  /// Equivale a ~4 hops de $512$ muestras a $44.1\text{ kHz}$ ($4 \cdot 11.6\text{ ms} = 46.4\text{ ms}$)
  /// o ~2 bloques de entrada de $1024$ muestras. Superar este presupuesto indica
  /// atraso del worker y dispara el descarte de cuadros obsoletos.
  static const int maxBacklogFrameAgeMicros = 45000;

  /// Maximo de cuadros en vuelo sin acuse antes de activar descarte preventivo
  /// en el hilo productor cuando la cola excede [maxBacklogFrameAgeMicros].
  static const int maxInFlightBacklogFrames = 4;

  /// Muestras acumuladas necesarias para la primera estimacion: $N/2$.
  ///
  /// Con $N = 4096$ son $2048$ muestras ($46.4\text{ ms}$ a $44.1\text{ kHz}$),
  /// que contienen $\ge 1.28$ periodos de $A_0$ y $>10$ periodos de $C_4$:
  /// la nota sostenida aguda se confirma en la mitad de tiempo que el registro
  /// grave, que solo alcanza resolucion plena con la ventana llena
  /// ($N/f_s = 92.9\text{ ms}$).
  static int firstEstimateSamples(int analysisWindow) => analysisWindow >> 1;

  /// Muestras necesarias para confirmar un candidato grave: ceil(2.25 fs / f).
  /// Los candidatos desde 55 Hz conservan la estimación temprana.
  static int minimumEvidenceSamples(int sampleRate, double frequencyHz) {
    if (sampleRate <= 0 || !frequencyHz.isFinite || frequencyHz <= 0) {
      return 0;
    }
    if (frequencyHz >= subBassWindowThresholdHz) return 0;
    return (minPeriodsInWindow * sampleRate / frequencyHz).ceil();
  }

  /// Ventana minima para analisis espectral, cromagrama y acordes polifonicos.
  ///
  /// Con $N \ge 4096$ a $44.1\text{ kHz}$ la resolucion por bin es
  /// $\Delta f = 44100/4096 \approx 10.77\text{ Hz}$, suficiente para separar
  /// semitonos en el registro central ($C_4\text{--}C\#_4 = 15.55\text{ Hz}$);
  /// con $1024$ muestras ($\Delta f = 43.07\text{ Hz}$) la fuga espectral
  /// confunde triadas (por ejemplo, Do mayor hacia C#dim).
  static const int minSpectralWindowSamples = 4096;

  /// Tamano de ventana/FFT para espectro, croma y acordes segun la frecuencia
  /// de muestreo efectiva $f_s$: $\max(4096, \text{analysisWindowSamples}(f_s))$.
  ///
  /// | $f_s$ (Hz) | $N_{\text{FFT}}$ | $\Delta f$ (Hz) |
  /// |-----------:|-----------------:|----------------:|
  /// | 16000      | 4096             | 3.91            |
  /// | 44100      | 4096             | 10.77           |
  /// | 48000      | 4096             | 11.72           |
  /// | 96000      | 8192             | 11.72           |
  static int spectralWindowSamples(int sampleRate) {
    final pitchWindow = analysisWindowSamples(sampleRate);
    return pitchWindow >= minSpectralWindowSamples
        ? pitchWindow
        : minSpectralWindowSamples;
  }

  /// Ventana de telemetria de forma de onda entregada para calibracion DC: $1024$ muestras.
  ///
  /// El analisis espectral de acordes, croma y armonicos ya no depende de esta
  /// ventana reducida, sino de [spectralWindowSamples] ($\ge 4096$) dentro del
  /// Isolate DSP.
  static const int telemetryWindowSamples = 1024;

  /// Claridad NSDF minima del worker en modo universal: $0.65$.
  ///
  /// Para una senal periodica de potencia $S$ con ruido blanco incorrelado de
  /// potencia $N_p$, el pico de la NSDF vale
  /// $r'(\tau) = \dfrac{2S}{2(S + N_p)} = \dfrac{1}{1 + N_p/S}$. Despejando la
  /// relacion senal-ruido: $\text{SNR} = \dfrac{c}{1 - c}$. Con $c = 0.65$,
  /// $\text{SNR} = 1.857$ ($+2.69\text{ dB}$): se acepta un tono hasta con ese
  /// ruido en banda. Valores menores admiten ruido; valores mayores rechazan
  /// notas graves con ataque debil. Los perfiles de instrumento aplican su
  /// propio `minClarity` (0.70 a 0.82) por encima de este suelo.
  static const double workerMinClarity = 0.65;

  /// SNR en dB equivalente a una claridad NSDF [clarity] en $(0, 1)$.
  static double clarityToSnrDb(double clarity) {
    return 10.0 * math.log(clarity / (1.0 - clarity)) / math.ln10;
  }

  /// Duracion en milisegundos de [samples] muestras a [sampleRate] Hz:
  /// $t = 1000 \cdot n / f_s$.
  static double samplesToMs(int samples, int sampleRate) {
    return 1000.0 * samples / sampleRate;
  }

  /// Desplazamiento en cents por un error relativo de frecuencia de muestreo:
  /// $1200 \cdot \log_2(\hat{f_s}/f_s)$.
  static double sampleRateMismatchCents({
    required int assumedRate,
    required int actualRate,
  }) {
    return 1200.0 * math.log(assumedRate / actualRate) / math.ln2;
  }
}
