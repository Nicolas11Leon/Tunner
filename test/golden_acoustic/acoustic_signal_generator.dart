import 'dart:math' as math;
import 'dart:typed_data';

/// Computes pitch deviation in cents between [measuredHz] and [expectedHz].
///
/// Formula: `1200 * log2(measuredHz / expectedHz)`.
double centsError(double measuredHz, double expectedHz) {
  return 1200.0 * (math.log(measuredHz / expectedHz) / math.ln2);
}

/// Spectral profiles supported by [AcousticSignalGenerator].
enum AcousticWaveformKind {
  /// Single sinusoid at fundamental frequency `f0`.
  pureSine,

  /// Harmonic series with `1 / h` amplitude decay for `h = 1..8` below Nyquist.
  harmonicInverseH,

  /// Harmonic series with `1 / sqrt(h)` amplitude decay for `h = 1..8` below Nyquist.
  harmonicInverseSqrtH,

  /// Weak fundamental (`0.25 * f0`, `1.0 * 2*f0`, `0.6 * 3*f0`) below Nyquist.
  weakFundamental,
}

/// Deterministic acoustic signal generator for truth-corpus evaluation.
///
/// Supports signals across `27.5 Hz` (`A0`, MIDI 21) through `4186.01 Hz`
/// (`C8`, MIDI 108) at `44100`, `48000`, and `96000 Hz`.
class AcousticSignalGenerator {
  static const double a0FrequencyHz = 27.5;
  static const double c8FrequencyHz = 4186.009044809578;
  static const int minPianoMidi = 21;
  static const int maxPianoMidi = 108;
  static const List<int> standardSampleRates = <int>[44100, 48000, 96000];
  static const int defaultSeed = 42;

  static const List<String> _noteNames = <String>[
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];

  final int seed;

  const AcousticSignalGenerator({this.seed = defaultSeed});

  /// Converts an equal-temperament [midi] note number to frequency in Hz.
  static double midiToFrequencyHz(int midi, {double a4Ref = 440.0}) {
    return a4Ref * math.pow(2.0, (midi - 69) / 12.0).toDouble();
  }

  /// Formats a [midi] note number as scientific pitch notation (e.g., `A0`, `C8`).
  static String midiToNoteLabel(int midi) {
    final pitchClass = ((midi % 12) + 12) % 12;
    final octave = (midi ~/ 12) - 1;
    return '${_noteNames[pitchClass]}$octave';
  }

  /// Returns a power-of-two window length covering at least [minPeriods] of
  /// `A0 (27.5 Hz)` at [sampleRate].
  ///
  /// At `44100 Hz` and `48000 Hz` with `minPeriods = 2.5`, returns `4096`.
  /// At `96000 Hz`, returns `8192` (~2.35 periods of `A0`, > 2 periods).
  static int windowSizeForSampleRate(
    int sampleRate, {
    double minFrequencyHz = a0FrequencyHz,
    double minPeriods = 2.25,
  }) {
    final minSamples = (minPeriods * sampleRate / minFrequencyHz).ceil();
    int size = 64;
    while (size < minSamples) {
      size *= 2;
    }
    return size;
  }

  /// Generates a normalized `Float64List` signal for [kind].
  Float64List generateWaveform({
    required double frequencyHz,
    required int sampleRate,
    required int sampleCount,
    required AcousticWaveformKind kind,
    double amplitude = 0.8,
  }) {
    switch (kind) {
      case AcousticWaveformKind.pureSine:
        return pureSine(
          frequencyHz: frequencyHz,
          sampleRate: sampleRate,
          sampleCount: sampleCount,
          amplitude: amplitude,
        );
      case AcousticWaveformKind.harmonicInverseH:
        return harmonicSeriesInverseH(
          frequencyHz: frequencyHz,
          sampleRate: sampleRate,
          sampleCount: sampleCount,
          amplitude: amplitude,
        );
      case AcousticWaveformKind.harmonicInverseSqrtH:
        return harmonicSeriesInverseSqrtH(
          frequencyHz: frequencyHz,
          sampleRate: sampleRate,
          sampleCount: sampleCount,
          amplitude: amplitude,
        );
      case AcousticWaveformKind.weakFundamental:
        return weakFundamental(
          frequencyHz: frequencyHz,
          sampleRate: sampleRate,
          sampleCount: sampleCount,
          amplitude: amplitude,
        );
    }
  }

  /// Generates a pure sine wave at [frequencyHz].
  Float64List pureSine({
    required double frequencyHz,
    required int sampleRate,
    required int sampleCount,
    double amplitude = 0.8,
  }) {
    return _synthesizePartials(
      frequencyHz: frequencyHz,
      sampleRate: sampleRate,
      sampleCount: sampleCount,
      partialWeights: const <int, double>{1: 1.0},
      amplitude: amplitude,
    );
  }

  /// Generates a harmonic series with `1/h` amplitudes (`h = 1..8`, below Nyquist).
  Float64List harmonicSeriesInverseH({
    required double frequencyHz,
    required int sampleRate,
    required int sampleCount,
    int maxHarmonic = 8,
    double amplitude = 0.8,
  }) {
    final weights = <int, double>{
      for (int h = 1; h <= maxHarmonic; h++) h: 1.0 / h,
    };
    return _synthesizePartials(
      frequencyHz: frequencyHz,
      sampleRate: sampleRate,
      sampleCount: sampleCount,
      partialWeights: weights,
      amplitude: amplitude,
    );
  }

  /// Generates a harmonic series with `1/sqrt(h)` amplitudes (`h = 1..8`, below Nyquist).
  Float64List harmonicSeriesInverseSqrtH({
    required double frequencyHz,
    required int sampleRate,
    required int sampleCount,
    int maxHarmonic = 8,
    double amplitude = 0.8,
  }) {
    final weights = <int, double>{
      for (int h = 1; h <= maxHarmonic; h++) h: 1.0 / math.sqrt(h),
    };
    return _synthesizePartials(
      frequencyHz: frequencyHz,
      sampleRate: sampleRate,
      sampleCount: sampleCount,
      partialWeights: weights,
      amplitude: amplitude,
    );
  }

  /// Generates a weak-fundamental spectrum (`0.25` at `h=1`, `1.0` at `h=2`, `0.6` at `h=3`).
  Float64List weakFundamental({
    required double frequencyHz,
    required int sampleRate,
    required int sampleCount,
    double amplitude = 0.8,
  }) {
    return _synthesizePartials(
      frequencyHz: frequencyHz,
      sampleRate: sampleRate,
      sampleCount: sampleCount,
      partialWeights: const <int, double>{1: 0.25, 2: 1.0, 3: 0.6},
      amplitude: amplitude,
    );
  }

  /// Returns a copy of [signal] mixed with deterministic zero-mean white Gaussian noise.
  ///
  /// [noiseRelativeDb] specifies the noise RMS relative to the signal RMS
  /// (default `-30.0` dB, equivalent to `+30 dB` SNR).
  Float64List addWhiteNoise({
    required Float64List signal,
    double noiseRelativeDb = -30.0,
    int? customSeed,
  }) {
    if (signal.isEmpty) {
      return Float64List(0);
    }

    double sumSq = 0.0;
    for (int i = 0; i < signal.length; i++) {
      sumSq += signal[i] * signal[i];
    }
    final signalRms = math.sqrt(sumSq / signal.length);
    if (signalRms == 0.0) {
      return Float64List.fromList(signal);
    }

    final rng = math.Random(customSeed ?? seed);
    final noise = Float64List(signal.length);
    double noiseMean = 0.0;

    // Box-Muller transform for deterministic zero-mean Gaussian white noise.
    for (int i = 0; i < signal.length; i += 2) {
      final u1 = math.max(1e-12, rng.nextDouble());
      final u2 = rng.nextDouble();
      final mag = math.sqrt(-2.0 * math.log(u1));
      final z0 = mag * math.cos(2.0 * math.pi * u2);
      final z1 = mag * math.sin(2.0 * math.pi * u2);
      noise[i] = z0;
      noiseMean += z0;
      if (i + 1 < signal.length) {
        noise[i + 1] = z1;
        noiseMean += z1;
      }
    }
    noiseMean /= signal.length;

    double noiseSumSq = 0.0;
    for (int i = 0; i < noise.length; i++) {
      noise[i] -= noiseMean;
      noiseSumSq += noise[i] * noise[i];
    }
    final actualNoiseRms = math.sqrt(noiseSumSq / noise.length);
    final targetNoiseRms = signalRms * math.pow(10.0, noiseRelativeDb / 20.0);
    final scale = actualNoiseRms > 0.0 ? targetNoiseRms / actualNoiseRms : 0.0;

    final output = Float64List(signal.length);
    for (int i = 0; i < signal.length; i++) {
      output[i] = signal[i] + noise[i] * scale;
    }
    return output;
  }

  /// Generates a polyphonic mixture from MIDI note numbers with optional harmonics.
  Float64List generatePolyphonicChord({
    required List<int> midiNotes,
    required int sampleRate,
    required int sampleCount,
    double a4Ref = 440.0,
    double amplitude = 0.8,
    List<double> harmonicWeights = const <double>[1.0, 0.35, 0.15],
  }) {
    final buffer = Float64List(sampleCount);
    if (midiNotes.isEmpty || sampleCount <= 0) {
      return buffer;
    }

    final nyquist = sampleRate / 2.0;
    final twoPiOverFs = 2.0 * math.pi / sampleRate;

    for (final midi in midiNotes) {
      final f0 = midiToFrequencyHz(midi, a4Ref: a4Ref);
      for (int hIdx = 0; hIdx < harmonicWeights.length; hIdx++) {
        final h = hIdx + 1;
        final freq = f0 * h;
        if (freq >= nyquist) break;
        final weight = harmonicWeights[hIdx];
        if (weight <= 0.0) continue;
        final omega = twoPiOverFs * freq;
        for (int n = 0; n < sampleCount; n++) {
          buffer[n] += weight * math.sin(omega * n);
        }
      }
    }

    double maxAbs = 0.0;
    for (int n = 0; n < sampleCount; n++) {
      final absVal = buffer[n].abs();
      if (absVal > maxAbs) maxAbs = absVal;
    }
    if (maxAbs > 0.0) {
      final scale = amplitude / maxAbs;
      for (int n = 0; n < sampleCount; n++) {
        buffer[n] *= scale;
      }
    }

    return buffer;
  }

  /// Converts a [Float64List] buffer to [Float32List].
  static Float32List toFloat32(Float64List samples) {
    final out = Float32List(samples.length);
    for (int i = 0; i < samples.length; i++) {
      out[i] = samples[i];
    }
    return out;
  }

  Float64List _synthesizePartials({
    required double frequencyHz,
    required int sampleRate,
    required int sampleCount,
    required Map<int, double> partialWeights,
    required double amplitude,
  }) {
    final buffer = Float64List(sampleCount);
    if (sampleCount <= 0 || frequencyHz <= 0.0 || sampleRate <= 0) {
      return buffer;
    }

    final nyquist = sampleRate / 2.0;
    final twoPiOverFs = 2.0 * math.pi / sampleRate;
    final activePartials = <MapEntry<int, double>>[];

    for (final entry in partialWeights.entries) {
      if (entry.key >= 1 &&
          entry.value > 0.0 &&
          entry.key * frequencyHz < nyquist) {
        activePartials.add(entry);
      }
    }

    if (activePartials.isEmpty) {
      return buffer;
    }

    for (final partial in activePartials) {
      final omega = twoPiOverFs * frequencyHz * partial.key;
      final weight = partial.value;
      for (int n = 0; n < sampleCount; n++) {
        buffer[n] += weight * math.sin(omega * n);
      }
    }

    double maxAbs = 0.0;
    for (int n = 0; n < sampleCount; n++) {
      final absVal = buffer[n].abs();
      if (absVal > maxAbs) maxAbs = absVal;
    }
    if (maxAbs > 0.0) {
      final scale = amplitude / maxAbs;
      for (int n = 0; n < sampleCount; n++) {
        buffer[n] *= scale;
      }
    }

    return buffer;
  }
}
