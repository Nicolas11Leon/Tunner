import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/radix2_fft_engine.dart';
import '../../../core/domain/theory/theory.dart';
import 'chord_entity.dart';
import 'chroma_vector_calculator.dart';
import 'polyphonic_chord_recognizer.dart';
import 'polyphonic_pitch_entity.dart';

/// Detector DSP en Pure Dart para la descomposicion multitonal en tiempo real de notas simultaneas.
/// Emplea una unica FFT radix-2 con ventana Hann precalculada, Tamiz Armonico y Funcion de
/// Salience con sustraccion iterativa de armonicos superiores para aislar voces polifonicas.
class PolyphonicMultiToneDetector {
  final int minMidiNote;
  final int maxMidiNote;
  final int maxVoices;
  final double noiseGateRms;
  final double salienceThresholdRatio;

  final PolyphonicChordRecognizer _chordRecognizer;
  final ChromaVectorCalculator _chromaCalculator;

  // Buffers preasignados y reutilizables entre hops (cero asignaciones O(N) en regimen estacionario).
  Radix2FftEngine? _fftEngine;
  final Float64List _rawMagnitudes = Float64List(128);
  final Float64List _exactMidiFreqs = Float64List(128);
  final Float64List _remainingMags = Float64List(128);

  PolyphonicMultiToneDetector({
    this.minMidiNote = 40, // E2 (~82.41 Hz)
    this.maxMidiNote = 84, // C6 (~1046.50 Hz)
    this.maxVoices =
        6, // Hasta 6 cuerdas simultaneas de guitarra / voces de piano
    this.noiseGateRms = 0.008,
    this.salienceThresholdRatio = 0.22,
    PolyphonicChordRecognizer? chordRecognizer,
    ChromaVectorCalculator? chromaCalculator,
  }) : _chordRecognizer = chordRecognizer ?? PolyphonicChordRecognizer(),
       _chromaCalculator =
           chromaCalculator ??
           ChromaVectorCalculator(
             minMidiNote: minMidiNote,
             maxMidiNote: maxMidiNote,
           );

  /// Nombres silabicos de notas en espanol por clase cromatica [0..11].
  static const List<String> solfegeNames = [
    'Do',
    'Do#',
    'Re',
    'Re#',
    'Mi',
    'Fa',
    'Fa#',
    'Sol',
    'Sol#',
    'La',
    'La#',
    'Si',
  ];

  /// Nombres internacionales de notas por clase cromatica [0..11].
  static const List<String> internationalNames = [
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

  /// Analiza un bufer de muestras PCM normalizadas y retorna el desglose multitonal polifonico.
  PolyphonicMultiToneAnalysisResult detectFromSamples({
    required List<double> samples,
    double sampleRate = 44100.0,
    double a4Ref = 440.0,
    Radix2FftEngine? fftEngine,
  }) {
    if (samples.length < 128 || sampleRate <= 0.0) {
      _chordRecognizer.reset();
      return PolyphonicMultiToneAnalysisResult.empty;
    }

    // 1. Verificacion de umbral de energia RMS (Noise Gate)
    double sumSq = 0.0;
    final int n = samples.length;
    for (int i = 0; i < n; i++) {
      final double s = samples[i];
      sumSq += s * s;
    }
    final double rms = math.sqrt(sumSq / n);
    if (rms < noiseGateRms) {
      _chordRecognizer.reset();
      return PolyphonicMultiToneAnalysisResult.empty;
    }

    final int targetFftSize =
        fftEngine?.fftSize ??
        ChromaVectorCalculator.fftSizeForSampleRate(sampleRate);
    final int analysisLength = math.min(n, targetFftSize);
    final Radix2FftEngine engine = fftEngine ?? _ensureFftEngine(targetFftSize);
    final Float64List magnitudes = engine.computeMagnitudeSpectrum(
      samples,
      length: analysisLength,
    );

    return detectFromMagnitudeSpectrum(
      magnitudes: magnitudes,
      fftSize: targetFftSize,
      sampleRate: sampleRate,
      rms: rms,
      a4Ref: a4Ref,
    );
  }

  Radix2FftEngine _ensureFftEngine(int fftSize) {
    final existing = _fftEngine;
    if (existing != null && existing.fftSize == fftSize) {
      return existing;
    }
    final created = Radix2FftEngine(fftSize);
    _fftEngine = created;
    return created;
  }

  /// Ejecuta extraccion de croma, reconocimiento de acorde y tamiz armonico
  /// directamente sobre un espectro de magnitudes FFT ya calculado (una sola FFT por hop).
  PolyphonicMultiToneAnalysisResult detectFromMagnitudeSpectrum({
    required Float64List magnitudes,
    required int fftSize,
    required double sampleRate,
    required double rms,
    double a4Ref = 440.0,
  }) {
    if (rms < noiseGateRms || sampleRate <= 0.0 || a4Ref <= 0.0) {
      _chordRecognizer.reset();
      return PolyphonicMultiToneAnalysisResult.empty;
    }

    // 2. Mapeo del espectro FFT a la grilla cromatica MIDI [minMidiNote..127]
    // (hasta 127 para capturar armonicos superiores de notas agudas en el tamiz).
    final int? bassPitchClass = _chromaCalculator
        .extractMidiMagnitudesFromSpectrum(
          magnitudes: magnitudes,
          fftSize: fftSize,
          sampleRate: sampleRate,
          outMidiMagnitudes: _rawMagnitudes,
          outExactFreqs: _exactMidiFreqs,
          a4Ref: a4Ref,
          rms: rms,
          minMidi: minMidiNote,
          maxMidi: 127,
          bassSearchMinMidi: minMidiNote,
          bassSearchMaxMidi: maxMidiNote,
        );

    // 3. Extraccion de Cromagrama y Reconocimiento de Acorde reutilizando la misma FFT
    final List<double> chroma = _chromaCalculator.calculateFromMidiMagnitudes(
      _rawMagnitudes,
      rms: rms,
      minMidi: minMidiNote,
      maxMidi: maxMidiNote,
      applyNonMaxSuppression: false,
    );
    final ChordEntity recognizedChord = _chordRecognizer.identifyFromChroma(
      chroma,
      bassPitchClass: bassPitchClass,
    );

    // 4. Algoritmo de Tamiz Armonico y Funcion de Salience
    final detectedVoices = <DetectedPolyphonicVoice>[];
    _remainingMags.setRange(0, 128, _rawMagnitudes);

    // Ponderaciones decrecientes para los primeros 5 armonicos (1f0, 2f0, 3f0, 4f0, 5f0)
    const harmonicWeights = [1.0, 0.65, 0.40, 0.25, 0.15];

    double maxInitialSalience = 0.0;

    for (int voiceIteration = 0; voiceIteration < maxVoices; voiceIteration++) {
      int bestMidi = -1;
      double highestSalience = 0.0;

      for (int candidate = minMidiNote; candidate <= maxMidiNote; candidate++) {
        final double cur = _remainingMags[candidate];
        if (cur < 0.008) continue;

        double salience = 0.0;
        final double baseFreq = PitchConverter.midiToFrequency(
          candidate,
          a4: a4Ref,
        );

        for (int h = 1; h <= 5; h++) {
          final double harmonicFreq = baseFreq * h;
          if (harmonicFreq >= sampleRate / 2.0) break;

          final double harmonicMidiExact =
              PitchConverter.frequencyToContinuousMidi(harmonicFreq, a4: a4Ref);
          final int harmonicMidi = harmonicMidiExact.round();
          if (harmonicMidi <= 127) {
            salience += _remainingMags[harmonicMidi] * harmonicWeights[h - 1];
          }
        }

        if (salience > highestSalience) {
          highestSalience = salience;
          bestMidi = candidate;
        }
      }

      if (voiceIteration == 0) {
        maxInitialSalience = highestSalience;
      }

      if (bestMidi == -1 ||
          highestSalience < 0.012 ||
          (maxInitialSalience > 0 &&
              highestSalience < maxInitialSalience * salienceThresholdRatio)) {
        break;
      }

      // Voz confirmada: derivar propiedades acusticas usando la frecuencia interpolada de la FFT
      final double nominalFreq = PitchConverter.midiToFrequency(
        bestMidi,
        a4: a4Ref,
      );
      final int pitchClass = bestMidi % 12;
      final int octave = (bestMidi ~/ 12) - 1;

      final double interpolatedFreq = _exactMidiFreqs[bestMidi];
      final double exactFreq = interpolatedFreq > 0.0
          ? interpolatedFreq
          : nominalFreq;
      final double centsDev = PitchConverter.centsBetween(
        exactFreq,
        nominalFreq,
      ).clamp(-50.0, 50.0);

      final double normalizedSalience = maxInitialSalience > 0
          ? (highestSalience / maxInitialSalience).clamp(0.0, 1.0)
          : 1.0;

      final role = _deriveHarmonicRole(pitchClass, recognizedChord);

      detectedVoices.add(
        DetectedPolyphonicVoice(
          noteName: solfegeNames[pitchClass],
          noteNameInternational: internationalNames[pitchClass],
          octave: octave,
          pitchClassIndex: pitchClass,
          frequencyHz: exactFreq,
          midiNumber: bestMidi,
          centsDeviation: centsDev,
          salience: normalizedSalience,
          harmonicRole: role,
        ),
      );

      // 5. Sustraccion del peine armonico de la voz confirmada
      final double baseFreq = nominalFreq;
      for (int h = 1; h <= 5; h++) {
        final double harmonicFreq = baseFreq * h;
        final double harmonicMidiExact =
            PitchConverter.frequencyToContinuousMidi(harmonicFreq, a4: a4Ref);
        final int harmonicMidi = harmonicMidiExact.round();
        if (harmonicMidi <= 127) {
          final double subtractionAmount =
              _remainingMags[harmonicMidi] * (0.80 / h);
          _remainingMags[harmonicMidi] = math.max(
            0.0,
            _remainingMags[harmonicMidi] - subtractionAmount,
          );
        }
      }
    }

    // 6. Ordenar voces de mas grave (bajo) a mas aguda (soprano)
    detectedVoices.sort((a, b) => a.midiNumber.compareTo(b.midiNumber));

    String voicingDesc = 'Silencio';
    if (detectedVoices.isEmpty) {
      voicingDesc = 'Sin voces detectadas';
    } else if (detectedVoices.length == 1) {
      voicingDesc = 'Monofonía / Nota Individual';
    } else if (detectedVoices.length == 2) {
      voicingDesc = 'Intervalo / Diada';
    } else if (detectedVoices.length == 3) {
      voicingDesc = 'Tríada Polifónica';
    } else if (detectedVoices.length == 4) {
      voicingDesc = 'Tétrada / Acorde de 4 Notas';
    } else {
      voicingDesc = 'Voicing Completo de ${detectedVoices.length} Voces';
    }

    return PolyphonicMultiToneAnalysisResult(
      voices: detectedVoices,
      chord: recognizedChord,
      voicingName: voicingDesc,
      isSilence: false,
      chromaVector: chroma,
    );
  }

  /// Deduce el papel armonico de una clase de altura en funcion del acorde reconocido.
  String _deriveHarmonicRole(int pitchClass, ChordEntity chord) {
    if (!chord.isRecognized) return 'Voz Polifónica';

    final root = chord.rootNoteIndex;
    final interval = (pitchClass - root + 12) % 12;

    switch (interval) {
      case 0:
        return 'Fundamental (Raíz)';
      case 3:
        return 'Tercera Menor';
      case 4:
        return 'Tercera Mayor';
      case 5:
        return 'Cuarta Justa';
      case 6:
        return 'Quinta Disminuida';
      case 7:
        return 'Quinta Justa';
      case 8:
        return 'Quinta Aumentada';
      case 10:
        return 'Séptima Menor';
      case 11:
        return 'Séptima Mayor';
      case 2:
        return 'Segunda / Novena';
      case 9:
        return 'Sexta / Treceava';
      default:
        return 'Nota Polifónica';
    }
  }
}
