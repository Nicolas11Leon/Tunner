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
  /// Fundamental mas grave que debe resolverse: $A_0 = 27.5\text{ Hz}$.
  static const double lowestFundamentalHz = 27.5;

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
  /// $\ge \lceil 2.25 \cdot f_s / 27.5 \rceil$.
  ///
  /// | $f_s$ (Hz) | minimo (muestras) | $N$  | $N/f_s$ (ms) |
  /// |-----------:|------------------:|-----:|-------------:|
  /// | 16000      | 1310              | 2048 | 128.0        |
  /// | 44100      | 3608              | 4096 | 92.9         |
  /// | 48000      | 3928              | 4096 | 85.3         |
  /// | 96000      | 7855              | 8192 | 85.3         |
  ///
  /// La potencia de dos permite indexado por mascara y es el tamano natural de
  /// los analisis espectrales de telemetria aguas abajo.
  static int analysisWindowSamples(int sampleRate) {
    final minimum = (minPeriodsInWindow * sampleRate / lowestFundamentalHz)
        .ceil();
    int size = 64;
    while (size < minimum) {
      size <<= 1;
    }
    return size;
  }

  /// Salto entre estimaciones: $N/4$ (solapamiento del $75\,\%$).
  ///
  /// Con $N = 4096$ y $f_s = 44100\text{ Hz}$: $1024$ muestras = $23.2\text{ ms}$,
  /// es decir ~43 actualizaciones/s, por encima de los 30 fps de la UI y
  /// suficiente para que el `ToneLockTracker` (2 cuadros) confirme en
  /// $\approx 46\text{ ms}$. Un hop mayor ($N/2$) duplica la latencia de
  /// bloqueo; uno menor ($N/8$) duplica el costo $O(N \cdot \tau_{\max})$ por
  /// segundo sin aportar informacion nueva apreciable.
  static int hopSamples(int analysisWindow) => analysisWindow >> 2;

  /// Muestras acumuladas necesarias para la primera estimacion: $N/2$.
  ///
  /// Con $N = 4096$ son $2048$ muestras ($46.4\text{ ms}$ a $44.1\text{ kHz}$),
  /// que contienen $\ge 1.28$ periodos de $A_0$ y $>10$ periodos de $C_4$:
  /// la nota sostenida aguda se confirma en la mitad de tiempo que el registro
  /// grave, que solo alcanza resolucion plena con la ventana llena
  /// ($N/f_s = 92.9\text{ ms}$).
  static int firstEstimateSamples(int analysisWindow) => analysisWindow >> 1;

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
