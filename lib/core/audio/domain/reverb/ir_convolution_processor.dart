import 'dart:math' as math;
import 'dart:typed_data';
import '../audio_dsp_constants.dart';

/// Procesador de convolucion particionada por FFT para respuesta al impulso (IR).
///
/// Reemplaza la convolucion directa en dominio temporal $O(N \cdot M)$ por
/// convolucion uniforme particionada por solapamiento y suma (Overlap-Add) mediante
/// FFT Radix-2, logrando complejidad $O(N \log B + N \lceil M/B \rceil)$ (y $O(N \log M)$
/// para bloques optimos) preservando equivalencia algebraica exacta:
/// $$y[n] = (x * h)[n] = \sum_{k=0}^{M-1} x[n - k] \cdot h[k]$$
class IrConvolutionProcessor {
  const IrConvolutionProcessor();

  /// Aplica convolucion lineal discreta particionada por FFT ($O(N \log M)$) entre
  /// [signal] y [impulseResponse].
  Float32List convolve(
    Float32List signal,
    Float32List impulseResponse, {
    bool normalize = true,
  }) {
    final int signalLength = signal.length;
    final int irLength = impulseResponse.length;

    if (signalLength == 0 || irLength == 0) {
      return Float32List(0);
    }

    final int outputLength = signalLength + irLength - 1;
    final Float32List output = Float32List(outputLength);

    final int blockSize = _selectPartitionSize(signalLength, irLength);
    final int fftSize = blockSize * IrConvolutionDspConstants.fftPaddingFactor;
    final int numIrPartitions = (irLength + blockSize - 1) ~/ blockSize;
    final int numSignalBlocks = (signalLength + blockSize - 1) ~/ blockSize;
    final int numOutBlocks = numSignalBlocks + numIrPartitions - 1;

    final _ConvolutionFftPlan plan = _ConvolutionFftPlan(fftSize);

    // Precalcular espectros de particiones de la respuesta al impulso H_p[k]
    final List<Float64List> irSpecsRe = List<Float64List>.generate(
      numIrPartitions,
      (_) => Float64List(fftSize),
    );
    final List<Float64List> irSpecsIm = List<Float64List>.generate(
      numIrPartitions,
      (_) => Float64List(fftSize),
    );
    for (int p = 0; p < numIrPartitions; p++) {
      final int offset = p * blockSize;
      final int copyLen = math.min(blockSize, irLength - offset);
      final Float64List hr = irSpecsRe[p];
      final Float64List hi = irSpecsIm[p];
      for (int k = 0; k < copyLen; k++) {
        hr[k] = impulseResponse[offset + k];
      }
      plan.transform(hr, hi, inverse: false);
    }

    // Precalcular espectros de bloques de senal X_b[k]
    final List<Float64List> sigSpecsRe = List<Float64List>.generate(
      numSignalBlocks,
      (_) => Float64List(fftSize),
    );
    final List<Float64List> sigSpecsIm = List<Float64List>.generate(
      numSignalBlocks,
      (_) => Float64List(fftSize),
    );
    for (int bx = 0; bx < numSignalBlocks; bx++) {
      final int offset = bx * blockSize;
      final int copyLen = math.min(blockSize, signalLength - offset);
      final Float64List xr = sigSpecsRe[bx];
      final Float64List xi = sigSpecsIm[bx];
      for (int k = 0; k < copyLen; k++) {
        xr[k] = signal[offset + k];
      }
      plan.transform(xr, xi, inverse: false);
    }

    // Acumulacion en dominio frecuencial y una sola IFFT por bloque de salida
    final Float64List accRe = Float64List(fftSize);
    final Float64List accIm = Float64List(fftSize);

    for (int m = 0; m < numOutBlocks; m++) {
      accRe.fillRange(0, fftSize, 0.0);
      accIm.fillRange(0, fftSize, 0.0);

      final int pStart = math.max(0, m - numSignalBlocks + 1);
      final int pEnd = math.min(numIrPartitions - 1, m);
      for (int p = pStart; p <= pEnd; p++) {
        final int bx = m - p;
        final Float64List xr = sigSpecsRe[bx];
        final Float64List xi = sigSpecsIm[bx];
        final Float64List hr = irSpecsRe[p];
        final Float64List hi = irSpecsIm[p];
        for (int k = 0; k < fftSize; k++) {
          final double xrk = xr[k];
          final double xik = xi[k];
          final double hrk = hr[k];
          final double hik = hi[k];
          accRe[k] += (xrk * hrk) - (xik * hik);
          accIm[k] += (xrk * hik) + (xik * hrk);
        }
      }

      plan.transform(accRe, accIm, inverse: true);

      final int outOffset = m * blockSize;
      final int limit = math.min(fftSize, outputLength - outOffset);
      for (int k = 0; k < limit; k++) {
        output[outOffset + k] += accRe[k];
      }
    }

    if (normalize) {
      double peak = 0.0;
      for (int i = 0; i < outputLength; i++) {
        final double absVal = output[i].abs();
        if (absVal > peak) peak = absVal;
      }
      if (peak > IrConvolutionDspConstants.peakNormalizationThreshold) {
        final double scale =
            IrConvolutionDspConstants.normalizedPeakCeiling / peak;
        for (int i = 0; i < outputLength; i++) {
          output[i] *= scale;
        }
      }
    }

    return output;
  }

  /// Convoluciona un par estereo L/R con respuestas al impulso independientes o identicas.
  List<Float32List> convolveStereo(
    Float32List leftSignal,
    Float32List rightSignal,
    Float32List impulseResponse, {
    bool normalize = true,
  }) {
    final outLeft = convolve(leftSignal, impulseResponse, normalize: normalize);
    final outRight = convolve(
      rightSignal,
      impulseResponse,
      normalize: normalize,
    );
    return [outLeft, outRight];
  }

  /// Genera una respuesta al impulso exponencial sintetica en base a tiempo de decaimiento RT60.
  static Float32List generateSyntheticIr({
    required double rt60Seconds,
    required double sampleRate,
    double initialDelayMs = 0.0,
  }) {
    final totalSamples = (rt60Seconds * sampleRate).round();
    final delaySamples =
        ((initialDelayMs / IrConvolutionDspConstants.millisecondsPerSecond) *
                sampleRate)
            .round();
    final ir = Float32List(totalSamples + delaySamples);

    final decayRate =
        IrConvolutionDspConstants.rt60LogAmplitude / (rt60Seconds * sampleRate);
    final random = math.Random(IrConvolutionDspConstants.syntheticIrRandomSeed);

    for (var i = 0; i < totalSamples; i++) {
      final env = math.exp(decayRate * i);
      final noise = (random.nextDouble() * 2.0) - 1.0;
      ir[delaySamples + i] = (noise * env).toDouble();
    }

    return ir;
  }

  static int _selectPartitionSize(int signalLength, int irLength) {
    final int maxLen = math.max(signalLength, irLength);
    if (maxLen <= IrConvolutionDspConstants.smallSignalThresholdSamples) {
      return _nextPow2(
        math.max(
          IrConvolutionDspConstants.minimumPartitionSamples,
          math.min(
            maxLen,
            IrConvolutionDspConstants.smallSignalThresholdSamples,
          ),
        ),
      );
    }
    return _nextPow2(
      math.min(
        math.max(
          irLength,
          IrConvolutionDspConstants.longIrMinimumPartitionSamples,
        ),
        IrConvolutionDspConstants.maximumPartitionSamples,
      ),
    );
  }

  static int _nextPow2(int minValue) {
    int p = IrConvolutionDspConstants.minimumPartitionSamples;
    while (p < minValue) {
      p <<= 1;
    }
    return p;
  }
}

class _ConvolutionFftPlan {
  final int size;
  final Int32List bitRev;
  final Float64List cosForward;
  final Float64List sinForward;
  final Float64List cosInverse;
  final Float64List sinInverse;

  _ConvolutionFftPlan(this.size)
    : bitRev = Int32List(size),
      cosForward = Float64List(size >> 1),
      sinForward = Float64List(size >> 1),
      cosInverse = Float64List(size >> 1),
      sinInverse = Float64List(size >> 1) {
    final int log2N = (math.log(size) / math.ln2).round();
    for (int i = 0; i < size; i++) {
      int x = i;
      int rev = 0;
      for (int b = 0; b < log2N; b++) {
        rev = (rev << 1) | (x & 1);
        x >>= 1;
      }
      bitRev[i] = rev;
    }

    final int half = size >> 1;
    final double step = 2.0 * math.pi / size;
    for (int k = 0; k < half; k++) {
      final double ang = step * k;
      final double c = math.cos(ang);
      final double s = math.sin(ang);
      cosForward[k] = c;
      sinForward[k] = -s;
      cosInverse[k] = c;
      sinInverse[k] = s;
    }
  }

  void transform(Float64List re, Float64List im, {required bool inverse}) {
    for (int i = 0; i < size; i++) {
      final int j = bitRev[i];
      if (i < j) {
        final double tr = re[i];
        final double ti = im[i];
        re[i] = re[j];
        im[i] = im[j];
        re[j] = tr;
        im[j] = ti;
      }
    }

    final Float64List cosT = inverse ? cosInverse : cosForward;
    final Float64List sinT = inverse ? sinInverse : sinForward;

    for (int len = 2; len <= size; len <<= 1) {
      final int half = len >> 1;
      final int step = size ~/ len;
      for (int i = 0; i < size; i += len) {
        for (int k = 0; k < half; k++) {
          final int tw = k * step;
          final double wRe = cosT[tw];
          final double wIm = sinT[tw];
          final int u = i + k;
          final int v = u + half;
          final double rv = re[v];
          final double iv = im[v];
          final double tRe = (rv * wRe) - (iv * wIm);
          final double tIm = (rv * wIm) + (iv * wRe);
          re[v] = re[u] - tRe;
          im[v] = im[u] - tIm;
          re[u] += tRe;
          im[u] += tIm;
        }
      }
    }

    if (inverse) {
      final double invN = 1.0 / size;
      for (int i = 0; i < size; i++) {
        re[i] *= invN;
        im[i] *= invN;
      }
    }
  }
}
