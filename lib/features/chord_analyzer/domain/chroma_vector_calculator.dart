import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/radix2_fft_engine.dart';
import '../../../core/domain/theory/theory.dart';

/// Motor de extraccion de caracteristicas de cromagrama (Pitch Class Profile / Chroma Vectors).
/// Mapea la energia acustica continua en un vector normalizado de 12 clases cromaticas (C a B)
/// mediante una unica FFT radix-2 con ventana Hann precalculada e interpolacion parabolica.
/// Arquitectura de Dominio Puro en Dart: Cero dependencias de UI o plugins nativos.
class ChromaVectorCalculator {
  final int minMidiNote;
  final int maxMidiNote;

  const ChromaVectorCalculator({
    this.minMidiNote = 21, // A0 (27.50 Hz)
    this.maxMidiNote = 108, // C8 (4186.01 Hz)
  });

  /// Tamano de FFT minimo recomendado segun la frecuencia de muestreo efectiva.
  ///
  /// Garantiza ventana >= 4096 muestras (y 8192 a 96 kHz) para resolver
  /// semitonos adyacentes sin fuga espectral entre $C_4$ y $C\#_4$.
  static int fftSizeForSampleRate(double sampleRate) {
    final int minTarget = sampleRate > 48000.0 ? 8192 : 4096;
    return Radix2FftEngine.nextPowerOfTwo(minTarget);
  }

  /// Calcula el vector de cromagrama de 12 clases a partir de un bufer de muestras PCM normalizadas [-1.0, 1.0].
  List<double> calculateFromSamples({
    required List<double> samples,
    double sampleRate = 44100.0,
    double a4Ref = 440.0,
    double noiseGateRms = 0.008,
    Radix2FftEngine? fftEngine,
  }) {
    return calculateWithBassFromSamples(
      samples: samples,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      noiseGateRms: noiseGateRms,
      fftEngine: fftEngine,
    ).chroma;
  }

  /// Calcula el vector de cromagrama de 12 clases y la clase cromatica del bajo
  /// a partir de muestras PCM usando una unica FFT radix-2 con ventana Hann precalculada.
  ({List<double> chroma, int? bassPitchClass}) calculateWithBassFromSamples({
    required List<double> samples,
    double sampleRate = 44100.0,
    double a4Ref = 440.0,
    double noiseGateRms = 0.008,
    Radix2FftEngine? fftEngine,
  }) {
    if (samples.length < 64 || sampleRate <= 0.0) {
      return (chroma: List<double>.filled(12, 0.0), bassPitchClass: null);
    }

    // Comprobacion de energia cuadratica media (RMS) para rechazo de silencio
    double sumSquares = 0.0;
    final int n = samples.length;
    for (int i = 0; i < n; i++) {
      final double s = samples[i];
      sumSquares += s * s;
    }
    final double rms = math.sqrt(sumSquares / n);
    if (rms < noiseGateRms) {
      return (chroma: List<double>.filled(12, 0.0), bassPitchClass: null);
    }

    final int fftSize = fftEngine?.fftSize ?? fftSizeForSampleRate(sampleRate);
    final int analysisLength = math.min(n, fftSize);
    final Radix2FftEngine engine =
        fftEngine ?? Radix2FftEngine.reusableForSize(fftSize);
    final Float64List magnitudes = engine.computeMagnitudeSpectrum(
      samples,
      length: analysisLength,
    );

    return calculateWithBassFromMagnitudeSpectrum(
      magnitudes: magnitudes,
      fftSize: fftSize,
      sampleRate: sampleRate,
      a4Ref: a4Ref,
      rms: rms,
    );
  }

  /// Extrae magnitudes por semitono MIDI [0..127] y frecuencias interpoladas
  /// desde un espectro de magnitudes FFT ya calculado. Retorna la clase
  /// cromatica [0..11] de la nota mas grave significativa, o `null`.
  int? extractMidiMagnitudesFromSpectrum({
    required Float64List magnitudes,
    required int fftSize,
    required double sampleRate,
    required Float64List outMidiMagnitudes,
    Float64List? outExactFreqs,
    double a4Ref = 440.0,
    double rms = 1.0,
    int? minMidi,
    int? maxMidi,
    int? bassSearchMinMidi,
    int? bassSearchMaxMidi,
  }) {
    outMidiMagnitudes.fillRange(0, outMidiMagnitudes.length, 0.0);
    outExactFreqs?.fillRange(0, outExactFreqs.length, 0.0);

    final int halfSize = fftSize >> 1;
    if (magnitudes.length <= halfSize || sampleRate <= 0.0 || a4Ref <= 0.0) {
      return null;
    }

    final int startMidi = (minMidi ?? minMidiNote).clamp(0, 127);
    final int endMidi = (maxMidi ?? maxMidiNote).clamp(startMidi, 127);
    final double minFreq = PitchConverter.continuousMidiToFrequency(
      startMidi - 0.5,
      a4: a4Ref,
    );
    final double maxFreq = math.min(
      sampleRate * 0.49,
      PitchConverter.continuousMidiToFrequency(endMidi + 0.5, a4: a4Ref),
    );
    if (maxFreq <= minFreq) return null;

    final int minBin = math.max(1, (minFreq * fftSize / sampleRate).floor());
    final int maxBin = math.min(
      halfSize - 1,
      (maxFreq * fftSize / sampleRate).ceil(),
    );
    if (maxBin < minBin) return null;

    double maxMag = 0.0;
    for (int k = minBin; k <= maxBin; k++) {
      final double m = magnitudes[k];
      if (m > maxMag) maxMag = m;
    }
    if (maxMag < 1e-6) return null;

    final double peakThreshold = math.max(
      0.002,
      math.max(rms * 0.05, maxMag * 0.04),
    );
    final double binToHz = sampleRate / fftSize;

    for (int k = minBin; k <= maxBin; k++) {
      final double center = magnitudes[k];
      if (center <= peakThreshold) continue;
      final double left = magnitudes[k - 1];
      final double right = magnitudes[k + 1];
      if (center <= left || center < right) continue;

      double delta = 0.0;
      if (left > 1e-12 && right > 1e-12) {
        final double y1 = math.log(left);
        final double y2 = math.log(center);
        final double y3 = math.log(right);
        final double denom = y1 - 2.0 * y2 + y3;
        if (denom.abs() > 1e-12) {
          delta = (0.5 * (y1 - y3) / denom).clamp(-0.5, 0.5);
        }
      } else {
        final double denom = left - 2.0 * center + right;
        if (denom.abs() > 1e-12) {
          delta = (0.5 * (left - right) / denom).clamp(-0.5, 0.5);
        }
      }

      final double exactFreq = (k + delta) * binToHz;
      if (exactFreq <= 0.0) continue;

      final double correctedAmp =
          center / Radix2FftEngine.hannMainLobeGain(delta);
      final double midiContinuous = PitchConverter.frequencyToContinuousMidi(
        exactFreq,
        a4: a4Ref,
      );
      final int roundedMidi = midiContinuous.round();
      if (roundedMidi >= startMidi && roundedMidi <= endMidi) {
        final double deviation = (midiContinuous - roundedMidi).abs();
        if (deviation <= 0.48 &&
            correctedAmp > outMidiMagnitudes[roundedMidi]) {
          outMidiMagnitudes[roundedMidi] = correctedAmp;
          if (outExactFreqs != null) {
            outExactFreqs[roundedMidi] = exactFreq;
          }
        }
      }
    }

    final int bStart = (bassSearchMinMidi ?? startMidi).clamp(
      startMidi,
      endMidi,
    );
    final int bEnd = (bassSearchMaxMidi ?? endMidi).clamp(bStart, endMidi);
    double maxBassRangeMag = 0.0;
    for (int m = bStart; m <= bEnd; m++) {
      if (outMidiMagnitudes[m] > maxBassRangeMag) {
        maxBassRangeMag = outMidiMagnitudes[m];
      }
    }
    if (maxBassRangeMag <= 0.0) return null;

    final double bassThreshold = math.max(0.004, maxBassRangeMag * 0.20);
    for (int m = bStart; m <= bEnd; m++) {
      if (outMidiMagnitudes[m] >= bassThreshold) {
        return m % 12;
      }
    }
    return null;
  }

  /// Calcula el cromagrama y la clase del bajo a partir de un espectro de
  /// magnitudes FFT ya calculado sin volver a transformar las muestras.
  ({List<double> chroma, int? bassPitchClass})
  calculateWithBassFromMagnitudeSpectrum({
    required Float64List magnitudes,
    required int fftSize,
    required double sampleRate,
    double a4Ref = 440.0,
    double rms = 1.0,
    int? minMidi,
    int? maxMidi,
    Float64List? midiScratch,
  }) {
    final Float64List midiMags = midiScratch ?? Float64List(128);
    final int? bassPitchClass = extractMidiMagnitudesFromSpectrum(
      magnitudes: magnitudes,
      fftSize: fftSize,
      sampleRate: sampleRate,
      outMidiMagnitudes: midiMags,
      a4Ref: a4Ref,
      rms: rms,
      minMidi: minMidi,
      maxMidi: maxMidi,
    );

    final List<double> chroma = calculateFromMidiMagnitudes(
      midiMags,
      rms: rms,
      minMidi: minMidi,
      maxMidi: maxMidi,
      applyNonMaxSuppression: false,
    );
    return (chroma: chroma, bassPitchClass: bassPitchClass);
  }

  /// Proyecta un espectro ya calculado sobre la grilla MIDI [0..127] en un vector
  /// de cromagrama normalizado de 12 clases.
  List<double> calculateFromMidiMagnitudes(
    List<double> rawMags, {
    required double rms,
    int? minMidi,
    int? maxMidi,
    bool applyNonMaxSuppression = true,
  }) {
    if (rawMags.length < 128) {
      return List.filled(12, 0.0);
    }

    final int startMidi = (minMidi ?? minMidiNote).clamp(0, 127);
    final int endMidi = (maxMidi ?? maxMidiNote).clamp(startMidi, 127);
    final chroma = List<double>.filled(12, 0.0);
    final double peakThreshold = applyNonMaxSuppression
        ? math.max(0.02, rms * 0.15)
        : math.max(0.002, rms * 0.05);

    for (int midi = startMidi; midi <= endMidi; midi++) {
      final double cur = rawMags[midi];
      if (cur <= peakThreshold) continue;
      if (applyNonMaxSuppression) {
        final double prev = midi > startMidi ? rawMags[midi - 1] : 0.0;
        final double next = midi < endMidi ? rawMags[midi + 1] : 0.0;
        if (cur <= prev || cur <= next) continue;
      }
      final int pitchClass = midi % 12;
      chroma[pitchClass] += cur;
    }

    return normalizeChroma(chroma);
  }

  /// Calcula el vector de cromagrama a partir de un espectro discreto de frecuencias y amplitudes.
  List<double> calculateFromFrequencies({
    required Map<double, double> frequencyAmplitudes,
    double a4Ref = 440.0,
  }) {
    final chroma = List<double>.filled(12, 0.0);

    for (final entry in frequencyAmplitudes.entries) {
      final double freq = entry.key;
      final double amp = entry.value;

      if (freq <= 20.0 || amp <= 0.0001) continue;

      // Calculo del semitono MIDI continuo
      final double midi = PitchConverter.frequencyToContinuousMidi(
        freq,
        a4: a4Ref,
      );
      final int roundedMidi = midi.round();

      if (roundedMidi >= 21 && roundedMidi <= 108) {
        final int pitchClass = ((roundedMidi % 12) + 12) % 12;
        final double deviation = (midi - roundedMidi).abs();
        final double weight = math.max(0.0, 1.0 - deviation * 2.0);
        chroma[pitchClass] += amp * weight;
      }
    }

    return normalizeChroma(chroma);
  }

  /// Normaliza el vector de 12 clases a longitud euclidea unitaria L2.
  static List<double> normalizeChroma(List<double> rawChroma) {
    double sumSquares = 0.0;
    for (int i = 0; i < 12; i++) {
      sumSquares += rawChroma[i] * rawChroma[i];
    }

    final double norm = math.sqrt(sumSquares);
    if (norm < 1e-7) {
      return List.filled(12, 0.0);
    }

    return List<double>.generate(12, (i) => rawChroma[i] / norm);
  }
}
