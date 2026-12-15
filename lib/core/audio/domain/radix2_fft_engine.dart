import 'dart:math' as math;
import 'dart:typed_data';

/// Tablas inmutables precalculadas para una FFT radix-2 de tamano [fftSize].
///
/// Se construyen una sola vez por tamano de FFT en el Isolate actual y se
/// comparten entre instancias sin mutabilidad ni llamadas trigonometricas por hop.
class _FftLookupTables {
  final int fftSize;
  final int halfSize;
  final Int32List bitRev;
  final Float64List cosTable;
  final Float64List sinTable;
  final Map<int, Float64List> hannWindows = <int, Float64List>{};
  final Map<int, double> hannSums = <int, double>{};

  _FftLookupTables._({
    required this.fftSize,
    required this.halfSize,
    required this.bitRev,
    required this.cosTable,
    required this.sinTable,
  }) {
    _ensureHannWindow(fftSize);
  }

  factory _FftLookupTables.build(int fftSize) {
    final int halfSize = fftSize >> 1;
    final int log2N = (math.log(fftSize) / math.ln2).round();
    final bitRev = Int32List(fftSize);
    for (int i = 0; i < fftSize; i++) {
      int x = i;
      int rev = 0;
      for (int b = 0; b < log2N; b++) {
        rev = (rev << 1) | (x & 1);
        x >>= 1;
      }
      bitRev[i] = rev;
    }

    final cosTable = Float64List(halfSize);
    final sinTable = Float64List(halfSize);
    final double step = -2.0 * math.pi / fftSize;
    for (int k = 0; k < halfSize; k++) {
      final double angle = step * k;
      cosTable[k] = math.cos(angle);
      sinTable[k] = math.sin(angle);
    }

    return _FftLookupTables._(
      fftSize: fftSize,
      halfSize: halfSize,
      bitRev: bitRev,
      cosTable: cosTable,
      sinTable: sinTable,
    );
  }

  Float64List _ensureHannWindow(int length) {
    final existing = hannWindows[length];
    if (existing != null) return existing;

    final window = Float64List(length);
    double sum = 0.0;
    if (length <= 1) {
      if (length == 1) {
        window[0] = 1.0;
        sum = 1.0;
      }
    } else {
      final double twoPiOverDenom = 2.0 * math.pi / (length - 1);
      for (int i = 0; i < length; i++) {
        final double w = 0.5 * (1.0 - math.cos(twoPiOverDenom * i));
        window[i] = w;
        sum += w;
      }
    }
    hannWindows[length] = window;
    hannSums[length] = sum;
    return window;
  }
}

/// Motor FFT Cooley-Tukey radix-2 en Pure Dart con tablas trigonometricas,
/// permutacion bit-reversal, ventanas de Hann precalculadas y buffers scratch
/// preasignados.
///
/// Disenado para ejecutarse en regimen estacionario con cero reservas $O(N)$ y
/// cero llamadas `math.cos` / `math.sin` por hop. Cada instancia posee sus
/// propios buffers de trabajo (`_re`, `_im`, `_magnitudes`), por lo que no debe
/// compartirse entre llamadas concurrentes.
class Radix2FftEngine {
  static final Map<int, _FftLookupTables> _tablesCache =
      <int, _FftLookupTables>{};
  static final Map<int, Radix2FftEngine> _isolateScratchPool =
      <int, Radix2FftEngine>{};

  final int fftSize;
  final int halfSize;
  final _FftLookupTables _tables;
  final Float64List _re;
  final Float64List _im;
  final Float64List _magnitudes;

  Radix2FftEngine(this.fftSize)
    : assert(
        fftSize >= 64 && (fftSize & (fftSize - 1)) == 0,
        'fftSize must be a power of 2 >= 64',
      ),
      halfSize = fftSize >> 1,
      _tables = _tablesCache.putIfAbsent(
        fftSize,
        () => _FftLookupTables.build(fftSize),
      ),
      _re = Float64List(fftSize),
      _im = Float64List(fftSize),
      _magnitudes = Float64List((fftSize >> 1) + 1);

  /// Instancia reutilizable por tamano dentro del Isolate actual para llamadas
  /// sincronas sin estado (por ejemplo `ChromaVectorCalculator`).
  static Radix2FftEngine reusableForSize(int fftSize) {
    return _isolateScratchPool.putIfAbsent(
      fftSize,
      () => Radix2FftEngine(fftSize),
    );
  }

  /// Identidad del buffer real interno (para verificar cero reasignaciones).
  Object get realBufferIdentity => _re;

  /// Identidad del buffer de magnitudes interno (para verificar cero reasignaciones).
  Object get magnitudesBufferIdentity => _magnitudes;

  /// Identidad de la tabla de cosenos precalculada.
  Object get cosTableIdentity => _tables.cosTable;

  /// Retorna el espectro de magnitudes de la ultima transformada.
  Float64List get magnitudes => _magnitudes;

  /// Retorna la ventana de Hann simetrica precalculada para [length] muestras.
  Float64List getHannWindow(int length) {
    return _tables._ensureHannWindow(length.clamp(1, fftSize));
  }

  /// Retorna la suma coherente $S_w = \sum w[n]$ de la ventana de Hann de longitud [length].
  double getHannWindowSum(int length) {
    final clamped = length.clamp(1, fftSize);
    _tables._ensureHannWindow(clamped);
    return _tables.hannSums[clamped] ?? clamped.toDouble();
  }

  /// Aplica ventana de Hann precalculada a [samples] (con zero-padding si
  /// `length < fftSize`) y ejecuta una unica FFT radix-2 in-place usando
  /// tablas de twiddle precalculadas.
  ///
  /// Devuelve una vista al buffer interno [_magnitudes] de longitud
  /// `fftSize ~/ 2 + 1`, calibrado en amplitud pico real ($2 / S_w$).
  Float64List computeMagnitudeSpectrum(
    List<double> samples, {
    int start = 0,
    int? length,
  }) {
    final int available = samples.length - start;
    if (available <= 0) {
      _magnitudes.fillRange(0, _magnitudes.length, 0.0);
      return _magnitudes;
    }

    final int usedLength = math.min(length ?? available, fftSize);
    if (usedLength < 2) {
      _magnitudes.fillRange(0, _magnitudes.length, 0.0);
      return _magnitudes;
    }

    final Float64List hann = getHannWindow(usedLength);
    final double hannSum = getHannWindowSum(usedLength);
    final Int32List bitRev = _tables.bitRev;
    final Float64List cosTable = _tables.cosTable;
    final Float64List sinTable = _tables.sinTable;

    _im.fillRange(0, fftSize, 0.0);
    if (usedLength < fftSize) {
      _re.fillRange(0, fftSize, 0.0);
    }

    for (int i = 0; i < usedLength; i++) {
      _re[bitRev[i]] = samples[start + i] * hann[i];
    }

    for (int len = 2; len <= fftSize; len <<= 1) {
      final int half = len >> 1;
      final int step = fftSize ~/ len;
      for (int i = 0; i < fftSize; i += len) {
        // W^0 = 1: the first butterfly needs only complex addition/subtraction.
        final int firstV = i + half;
        final double firstRe = _re[i], firstIm = _im[i];
        final double otherRe = _re[firstV], otherIm = _im[firstV];
        _re[i] = firstRe + otherRe;
        _im[i] = firstIm + otherIm;
        _re[firstV] = firstRe - otherRe;
        _im[firstV] = firstIm - otherIm;
        for (int k = 1; k < half; k++) {
          final int twiddleIdx = k * step;
          final double wRe = cosTable[twiddleIdx];
          final double wIm = sinTable[twiddleIdx];
          final int u = i + k;
          final int v = u + half;
          final double reU = _re[u], imU = _im[u];
          final double reV = _re[v], imV = _im[v];
          final double tRe = reV * wRe - imV * wIm;
          final double tIm = reV * wIm + imV * wRe;
          _re[v] = reU - tRe;
          _im[v] = imU - tIm;
          _re[u] = reU + tRe;
          _im[u] = imU + tIm;
        }
      }
    }

    final double scale = hannSum > 1e-9 ? (2.0 / hannSum) : (2.0 / usedLength);
    _magnitudes[0] =
        math.sqrt(_re[0] * _re[0] + _im[0] * _im[0]) * (scale * 0.5);
    for (int k = 1; k < halfSize; k++) {
      final double r = _re[k];
      final double im = _im[k];
      _magnitudes[k] = math.sqrt(r * r + im * im) * scale;
    }
    _magnitudes[halfSize] =
        math.sqrt(
          _re[halfSize] * _re[halfSize] + _im[halfSize] * _im[halfSize],
        ) *
        (scale * 0.5);

    return _magnitudes;
  }

  /// Ganancia teorica del lobulo principal de la ventana de Hann para un
  /// desplazamiento fraccionario [deltaBins] en $[-0.5, 0.5]$.
  ///
  /// $W_{\text{Hann}}(\delta) = \frac{\sin(\pi\delta)}{\pi\delta(1 - \delta^2)}$.
  static double hannMainLobeGain(double deltaBins) {
    final double absDelta = deltaBins.abs();
    if (absDelta < 1e-6) return 1.0;
    if ((1.0 - absDelta).abs() < 1e-6) return 0.5;
    final double piDelta = math.pi * deltaBins;
    return math.sin(piDelta) / (piDelta * (1.0 - deltaBins * deltaBins));
  }

  /// Devuelve la potencia de 2 mayor o igual a [minSize] (minimo 64).
  static int nextPowerOfTwo(int minSize) {
    int size = 64;
    while (size < minSize) {
      size <<= 1;
    }
    return size;
  }
}
