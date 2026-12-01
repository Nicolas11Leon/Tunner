import 'dart:math' as math;
import 'dart:typed_data';
import '../../guided_lessons/domain/instrument_pedagogy_adapter_engine.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import '../../sheet_music/domain/score_tree.dart';

/// Resultado del analisis espectral FFT Radix-2 sobre una ventana acustica.
class FftSpectralFrameResult {
  final List<int> detectedMidiNotes;
  final List<String> noteNames;
  final double spectralCentroidHz;
  final double oddHarmonicRatio;
  final double rmsEnergy;
  final InstrumentFamily estimatedFamily;
  final InstrumentClef recommendedClef;

  const FftSpectralFrameResult({
    required this.detectedMidiNotes,
    required this.noteNames,
    required this.spectralCentroidHz,
    required this.oddHarmonicRatio,
    required this.rmsEnergy,
    required this.estimatedFamily,
    required this.recommendedClef,
  });

  bool get isSilent => detectedMidiNotes.isEmpty;

  static const FftSpectralFrameResult empty = FftSpectralFrameResult(
    detectedMidiNotes: [],
    noteNames: [],
    spectralCentroidHz: 0.0,
    oddHarmonicRatio: 0.0,
    rmsEnergy: 0.0,
    estimatedFamily: InstrumentFamily.percussion,
    recommendedClef: InstrumentClef.treble,
  );
}

/// Motor de dominio en Dart puro para descomposicion polifonica mediante
/// Transformada Rapida de Fourier (FFT Cooley-Tukey Radix-2).
///
/// Precomputa de forma anticipada (zero lazy computation) las tablas de ventana
/// de Hann, permutacion bit-reversal, factores de giro trigonometricos y buffers
/// de trabajo en memoria contigua, cubriendo el espectro completo desde A0
/// (27.50 Hz, MIDI 21) hasta C8 (4186.01 Hz, MIDI 108).
class FftPolyphonicInstrumentDecomposer {
  final int fftSize;
  final int minMidiNote;
  final int maxMidiNote;
  final int maxSimultaneousVoices;
  final double noiseGateRms;
  final double salienceThresholdRatio;

  late final Float64List _hannWindow;
  late final Int32List _bitReverseTable;
  late final Float64List _twiddleCos;
  late final Float64List _twiddleSin;

  late final Float64List _realBuffer;
  late final Float64List _imagBuffer;
  late final Float64List _magnitudesBuffer;
  late final Float64List _midiEnergyBuffer;
  late final Float64List _remainingBuffer;

  static const InstrumentPedagogyAdapterEngine _adapter =
      InstrumentPedagogyAdapterEngine();
  static const List<double> _harmonicWeights = [1.0, 0.65, 0.40, 0.25, 0.15];

  /// Construye el motor precomputando todas las tablas y buffers de trabajo.
  FftPolyphonicInstrumentDecomposer({
    this.fftSize = 8192,
    this.minMidiNote = 21, // A0 (27.50 Hz)
    this.maxMidiNote = 108, // C8 (4186.01 Hz)
    this.maxSimultaneousVoices = 8,
    this.noiseGateRms = 0.005,
    this.salienceThresholdRatio = 0.20,
  }) : assert(fftSize >= 512 && (fftSize & (fftSize - 1)) == 0,
            'fftSize debe ser potencia de dos >= 512') {
    _precomputeTables();
  }

  void _precomputeTables() {
    _hannWindow = Float64List(fftSize);
    for (int i = 0; i < fftSize; i++) {
      _hannWindow[i] =
          0.5 * (1.0 - math.cos((2.0 * math.pi * i) / (fftSize - 1)));
    }

    final int bits = (math.log(fftSize) / math.ln2).round();
    _bitReverseTable = Int32List(fftSize);
    for (int i = 0; i < fftSize; i++) {
      int reversed = 0;
      int x = i;
      for (int b = 0; b < bits; b++) {
        reversed = (reversed << 1) | (x & 1);
        x >>= 1;
      }
      _bitReverseTable[i] = reversed;
    }

    final int half = fftSize ~/ 2;
    _twiddleCos = Float64List(half);
    _twiddleSin = Float64List(half);
    for (int k = 0; k < half; k++) {
      final double angle = -2.0 * math.pi * k / fftSize;
      _twiddleCos[k] = math.cos(angle);
      _twiddleSin[k] = math.sin(angle);
    }

    _realBuffer = Float64List(fftSize);
    _imagBuffer = Float64List(fftSize);
    _magnitudesBuffer = Float64List(half);
    _midiEnergyBuffer = Float64List(128);
    _remainingBuffer = Float64List(128);
  }

  /// Ejecuta FFT Cooley-Tukey Radix-2 in-place sobre los arreglos [real] e [imag].
  void computeRadix2Fft(Float64List real, Float64List imag) {
    for (int i = 0; i < fftSize; i++) {
      final int j = _bitReverseTable[i];
      if (i < j) {
        final double tr = real[i];
        real[i] = real[j];
        real[j] = tr;
        final double ti = imag[i];
        imag[i] = imag[j];
        imag[j] = ti;
      }
    }

    for (int size = 2; size <= fftSize; size <<= 1) {
      final int halfSize = size >> 1;
      final int tableStep = fftSize ~/ size;
      for (int start = 0; start < fftSize; start += size) {
        int twiddleIndex = 0;
        for (int k = 0; k < halfSize; k++) {
          final int evenIdx = start + k;
          final int oddIdx = evenIdx + halfSize;
          final double cosVal = _twiddleCos[twiddleIndex];
          final double sinVal = _twiddleSin[twiddleIndex];

          final double tReal =
              real[oddIdx] * cosVal - imag[oddIdx] * sinVal;
          final double tImag =
              real[oddIdx] * sinVal + imag[oddIdx] * cosVal;

          real[oddIdx] = real[evenIdx] - tReal;
          imag[oddIdx] = imag[evenIdx] - tImag;
          real[evenIdx] += tReal;
          imag[evenIdx] += tImag;

          twiddleIndex += tableStep;
        }
      }
    }
  }

  /// Analiza un frame PCM normalizado en [-1.0, 1.0] desde [startOffset] mediante FFT Radix-2,
  /// extrayendo multiples notas simultaneas de cualquier instrumento (A0 a C8) sin alocaciones extra.
  FftSpectralFrameResult analyzeFrame(
    List<double> frameSamples, {
    int startOffset = 0,
    double sampleRate = 44100.0,
    double a4Ref = 440.0,
  }) {
    final int available = frameSamples.length - startOffset;
    if (startOffset < 0 || available < 128 || sampleRate <= 0.0) {
      return FftSpectralFrameResult.empty;
    }

    final int copyLen = math.min(available, fftSize);
    double sumSq = 0.0;
    for (int i = 0; i < copyLen; i++) {
      final double v = frameSamples[startOffset + i];
      sumSq += v * v;
    }
    final double rms = math.sqrt(sumSq / copyLen);
    if (rms < noiseGateRms) {
      return FftSpectralFrameResult.empty;
    }

    _realBuffer.fillRange(0, fftSize, 0.0);
    _imagBuffer.fillRange(0, fftSize, 0.0);
    for (int i = 0; i < copyLen; i++) {
      _realBuffer[i] = frameSamples[startOffset + i] * _hannWindow[i];
    }

    computeRadix2Fft(_realBuffer, _imagBuffer);

    final int halfBins = fftSize ~/ 2;
    _magnitudesBuffer.fillRange(0, halfBins, 0.0);
    final double normFactor = 4.0 / fftSize;

    double weightedFreqSum = 0.0;
    double totalMagSum = 0.0;
    final double binHz = sampleRate / fftSize;

    for (int k = 1; k < halfBins; k++) {
      final double r = _realBuffer[k];
      final double im = _imagBuffer[k];
      final double mag = math.sqrt(r * r + im * im) * normFactor;
      _magnitudesBuffer[k] = mag;
      weightedFreqSum += (k * binHz) * mag;
      totalMagSum += mag;
    }

    final double spectralCentroidHz =
        totalMagSum > 1e-9 ? weightedFreqSum / totalMagSum : 0.0;

    _midiEnergyBuffer.fillRange(0, 128, 0.0);
    final int minBin = math.max(1, (25.0 / binHz).floor());
    final int maxBin = math.min(halfBins - 2, (4500.0 / binHz).ceil());

    for (int k = minBin; k <= maxBin; k++) {
      final double cur = _magnitudesBuffer[k];
      if (cur < 0.008) continue;
      if (cur <= _magnitudesBuffer[k - 1] || cur < _magnitudesBuffer[k + 1]) continue;

      final double alpha = _magnitudesBuffer[k - 1];
      final double beta = cur;
      final double gamma = _magnitudesBuffer[k + 1];
      final double denom = alpha - (2.0 * beta) + gamma;
      final double delta =
          denom.abs() > 1e-12 ? (0.5 * (alpha - gamma) / denom) : 0.0;

      final double refinedFreq = (k + delta.clamp(-0.5, 0.5)) * binHz;
      if (refinedFreq < 25.0 || refinedFreq >= sampleRate / 2.0) continue;

      final int midi =
          (69.0 + 12.0 * (math.log(refinedFreq / a4Ref) / math.ln2)).round();
      if (midi >= minMidiNote && midi <= maxMidiNote) {
        if (cur > _midiEnergyBuffer[midi]) {
          _midiEnergyBuffer[midi] = cur;
        }
      }
    }

    _remainingBuffer.setRange(0, 128, _midiEnergyBuffer);
    final detectedMidis = <int>[];
    double maxInitialSalience = 0.0;

    for (int voice = 0; voice < maxSimultaneousVoices; voice++) {
      int bestMidi = -1;
      double bestSalience = 0.0;

      for (int candidate = minMidiNote; candidate <= maxMidiNote; candidate++) {
        final double fundMag = _remainingBuffer[candidate];
        if (fundMag < 0.012) continue;

        final double baseFreq =
            a4Ref * math.pow(2.0, (candidate - 69) / 12.0);
        double salience = 0.0;

        for (int h = 1; h <= _harmonicWeights.length; h++) {
          final double harmFreq = baseFreq * h;
          if (harmFreq >= sampleRate / 2.0) break;
          final int harmMidi =
              (69.0 + 12.0 * (math.log(harmFreq / a4Ref) / math.ln2)).round();
          if (harmMidi >= 0 && harmMidi <= 127) {
            salience += _remainingBuffer[harmMidi] * _harmonicWeights[h - 1];
          }
        }

        if (salience > bestSalience) {
          bestSalience = salience;
          bestMidi = candidate;
        }
      }

      if (bestMidi == -1) break;
      if (voice == 0) {
        maxInitialSalience = bestSalience;
      } else if (bestSalience < maxInitialSalience * salienceThresholdRatio) {
        break;
      }

      if (!detectedMidis.contains(bestMidi)) {
        detectedMidis.add(bestMidi);
      }

      final double chosenFreq =
          a4Ref * math.pow(2.0, (bestMidi - 69) / 12.0);
      for (int h = 1; h <= _harmonicWeights.length; h++) {
        final double harmFreq = chosenFreq * h;
        if (harmFreq >= sampleRate / 2.0) break;
        final int harmMidi =
            (69.0 + 12.0 * (math.log(harmFreq / a4Ref) / math.ln2)).round();
        if (harmMidi >= 0 && harmMidi <= 127) {
          _remainingBuffer[harmMidi] = math.max(
            0.0,
            _remainingBuffer[harmMidi] -
                (_midiEnergyBuffer[bestMidi] * _harmonicWeights[h - 1] * 0.90),
          );
        }
      }
    }

    detectedMidis.sort();
    final noteNames =
        detectedMidis.map((m) => _adapter.midiToNoteName(m)).toList();

    final double oddHarmonicRatio = _computeOddHarmonicRatio(
      detectedMidis.isNotEmpty ? detectedMidis.first : 69,
      _midiEnergyBuffer,
      a4Ref,
      sampleRate,
    );

    final estimatedFamily = _inferInstrumentFamily(
      detectedMidis: detectedMidis,
      spectralCentroidHz: spectralCentroidHz,
      oddHarmonicRatio: oddHarmonicRatio,
    );

    final recommendedClef = _inferRecommendedClef(detectedMidis);

    return FftSpectralFrameResult(
      detectedMidiNotes: List.unmodifiable(detectedMidis),
      noteNames: List.unmodifiable(noteNames),
      spectralCentroidHz: spectralCentroidHz,
      oddHarmonicRatio: oddHarmonicRatio,
      rmsEnergy: rms,
      estimatedFamily: estimatedFamily,
      recommendedClef: recommendedClef,
    );
  }

  double _computeOddHarmonicRatio(
    int fundamentalMidi,
    Float64List midiEnergy,
    double a4Ref,
    double sampleRate,
  ) {
    final double baseFreq =
        a4Ref * math.pow(2.0, (fundamentalMidi - 69) / 12.0);
    double oddSum = 0.0;
    double totalSum = 0.0;
    for (int h = 1; h <= 6; h++) {
      final double f = baseFreq * h;
      if (f >= sampleRate / 2.0) break;
      final int m = (69.0 + 12.0 * (math.log(f / a4Ref) / math.ln2)).round();
      if (m < 0 || m > 127) continue;
      final double e = midiEnergy[m];
      totalSum += e;
      if (h.isOdd) oddSum += e;
    }
    return totalSum > 1e-9 ? oddSum / totalSum : 0.5;
  }

  InstrumentFamily _inferInstrumentFamily({
    required List<int> detectedMidis,
    required double spectralCentroidHz,
    required double oddHarmonicRatio,
  }) {
    if (detectedMidis.length >= 3) {
      return spectralCentroidHz >= 1800.0
          ? InstrumentFamily.strings
          : InstrumentFamily.percussion;
    }
    if (oddHarmonicRatio > 0.72 && spectralCentroidHz < 1800.0) {
      return InstrumentFamily.woodwinds;
    }
    if (spectralCentroidHz > 1900.0) {
      return InstrumentFamily.brass;
    }
    return InstrumentFamily.strings;
  }

  InstrumentClef _inferRecommendedClef(List<int> detectedMidis) {
    if (detectedMidis.isEmpty) return InstrumentClef.treble;
    final bool hasTreble = detectedMidis.any((m) => m >= 60);
    final bool hasBass = detectedMidis.any((m) => m < 60);
    if (hasTreble && hasBass) return InstrumentClef.grandStaff;
    return hasBass ? InstrumentClef.bass : InstrumentClef.treble;
  }

  /// Descompone una senal de audio PCM continua en compases metricamente validos,
  /// agrupando sub-ticks consecutivos con el mismo acorde o nota detectada.
  List<MeasureEntity> decomposeSamplesToMeasures({
    required List<double> samples,
    double sampleRate = 44100.0,
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    double a4Ref = 440.0,
  }) {
    if (samples.isEmpty || sampleRate <= 0.0) {
      return [
        MeasureEntity(
          index: 0,
          timeSignature: timeSignature,
          notes: [
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: timeSignature.totalTicks,
            ),
          ],
        ),
      ];
    }

    final int safeBpm = bpm.clamp(20, 300);
    final double secondsPerTick = (60.0 / safeBpm) / 4.0;
    final int samplesPerTick = math.max(1, (secondsPerTick * sampleRate).round());
    final int totalTicks =
        math.max(1, (samples.length / samplesPerTick).ceil());
    final int ticksPerMeasure = timeSignature.totalTicks;
    final int measureCount =
        math.max(1, (totalTicks / ticksPerMeasure).ceil());

    final measures = <MeasureEntity>[];

    for (int mIdx = 0; mIdx < measureCount; mIdx++) {
      final List<List<String>> tickSlices = [];
      for (int t = 0; t < ticksPerMeasure; t++) {
        final int globalTick = (mIdx * ticksPerMeasure) + t;
        final int startSample = globalTick * samplesPerTick;
        if (startSample >= samples.length) {
          tickSlices.add(const []);
          continue;
        }
        final analysis = analyzeFrame(
          samples,
          startOffset: startSample,
          sampleRate: sampleRate,
          a4Ref: a4Ref,
        );
        tickSlices.add(analysis.noteNames);
      }

      final notes = <HierarchicalNote>[];
      int cursor = 0;
      while (cursor < ticksPerMeasure) {
        final currentSlice = tickSlices[cursor];
        final signature = currentSlice.join(',');
        int runLength = 1;
        while (cursor + runLength < ticksPerMeasure &&
            tickSlices[cursor + runLength].join(',') == signature) {
          runLength++;
        }

        if (currentSlice.isEmpty) {
          notes.add(
            HierarchicalNote.rest(
              startTick: cursor,
              durationTicks: runLength,
            ),
          );
        } else {
          for (final noteName in currentSlice) {
            notes.add(
              HierarchicalNote.note(
                startTick: cursor,
                durationTicks: runLength,
                noteName: noteName,
              ),
            );
          }
        }
        cursor += runLength;
      }

      measures.add(
        MeasureEntity(
          index: mIdx,
          timeSignature: timeSignature,
          notes: List.unmodifiable(notes),
        ),
      );
    }

    return measures;
  }
}
