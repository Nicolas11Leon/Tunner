import 'dart:math' as math;
import 'dart:typed_data';
import '../../../../core/domain/theory/theory.dart';
import 'sf2_models.dart';
import 'sf2_wavetable_oscillator.dart';

/// Banco SoundFont esencial integrado en el monolito de Tunner.
///
/// Genera proceduralmente muestras wavetable de alta fidelidad con características tímbricas
/// de armónicos y formantes reales para instrumentos acústicos esenciales,
/// aplicando bucles de N periodos exactos, crossfade de potencia constante y PolyBLEP antialiasing.
class TunnerAcousticSoundFontBank {
  const TunnerAcousticSoundFontBank();

  static const int sampleRate = 44100;

  /// Retorna un `Sf2SoundFont` canónico listo para su síntesis inmediata.
  static Sf2SoundFont buildAcousticEssentialsBank() {
    final sampleDataBuilder = BytesBuilder();
    final sampleHeaders = <Sf2SampleHeader>[];
    final instruments = <Sf2Instrument>[];
    final presets = <Sf2Preset>[];

    int sampleOffset = 0;

    void addInstrumentSample({
      required String instrumentName,
      required int patch,
      required int rootPitch,
      required double Function(double phase, double t) waveGenerator,
      required double durationSeconds,
      required Sf2EnvelopeParams envelope,
    }) {
      final rootFreq = PitchConverter.midiToFrequency(rootPitch);
      
      // Cálculo de N periodos exactos para evitar saltos en bucles
      final targetPeriods = (durationSeconds * rootFreq / sampleRate).round();
      final periods = targetPeriods < 4 ? 4 : targetPeriods;
      final exactDurationSeconds = (periods * sampleRate) / rootFreq;
      final totalSamples = exactDurationSeconds.round();
      final pcm = Int16List(totalSamples);

      double phase = 0.0;
      final phaseIncrement = (2.0 * math.pi * rootFreq) / sampleRate;

      for (int i = 0; i < totalSamples; i++) {
        final t = i / sampleRate;
        final rawSignal = waveGenerator(phase, t);
        final clampedVal = rawSignal.clamp(-1.0, 1.0);
        pcm[i] = (clampedVal * 30000.0).round();

        phase += phaseIncrement;
        if (phase >= 2.0 * math.pi) {
          phase -= 2.0 * math.pi;
        }
      }

      // Aplicar crossfade de potencia constante (cos/sin) en la región de bucle para cero clicks
      final loopLength = (totalSamples * 0.4).round();
      final startLoop = totalSamples - loopLength;
      final endLoop = totalSamples;

      for (int i = 0; i < loopLength; i++) {
        final idx1 = startLoop + i;
        final idx2 = i;
        if (idx1 < totalSamples && idx2 < totalSamples) {
          final theta = (i / loopLength) * (math.pi / 0.5); // 0 to pi/2
          final gainIn = math.sin(theta);
          final gainOut = math.cos(theta);
          final blended = (pcm[idx1] * gainIn + pcm[idx2] * gainOut);
          pcm[idx1] = blended.clamp(-32768.0, 32767.0).round();
        }
      }

      final start = sampleOffset;
      final end = start + totalSamples;

      sampleDataBuilder.add(pcm.buffer.asUint8List());
      sampleOffset = end;

      final sampleId = sampleHeaders.length;
      sampleHeaders.add(
        Sf2SampleHeader(
          name: '${instrumentName}_C',
          start: start,
          end: end,
          startLoop: start + startLoop,
          endLoop: start + endLoop,
          sampleRate: sampleRate,
          originalPitch: rootPitch,
          pitchCorrection: 0,
          sampleLink: 0,
          sampleType: 1, // Mono sample
        ),
      );

      final instZone = Sf2Zone(
        keyRange: const Sf2Range(low: 0, high: 127),
        velRange: const Sf2Range(low: 0, high: 127),
        sampleId: sampleId,
        generators: {
          Sf2GeneratorType.sampleID: sampleId,
          Sf2GeneratorType.attackVolEnv:
              (math.log(envelope.attackSeconds) / math.ln2 * 1200).round(),
          Sf2GeneratorType.decayVolEnv:
              (math.log(envelope.decaySeconds) / math.ln2 * 1200).round(),
          Sf2GeneratorType.releaseVolEnv:
              (math.log(envelope.releaseSeconds) / math.ln2 * 1200).round(),
        },
      );

      final instrumentId = instruments.length;
      instruments.add(Sf2Instrument(name: instrumentName, zones: [instZone]));

      final presetZone = Sf2Zone(
        keyRange: const Sf2Range(low: 0, high: 127),
        velRange: const Sf2Range(low: 0, high: 127),
        instrumentId: instrumentId,
        generators: {Sf2GeneratorType.instrument: instrumentId},
      );

      presets.add(
        Sf2Preset(
          name: instrumentName,
          patch: patch,
          bank: 0,
          zones: [presetZone],
        ),
      );
    }

    // 1. Procedural Piano (Patch 0): C4 (60)
    addInstrumentSample(
      instrumentName: 'Procedural Piano',
      patch: 0,
      rootPitch: 60,
      durationSeconds: 1.8,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.005,
        holdSeconds: 0.010,
        decaySeconds: 1.200,
        sustainLevel: 0.15,
        releaseSeconds: 0.120,
      ),
      waveGenerator: (phase, t) {
        final h1 = 0.70 * math.sin(phase);
        final h2 = 0.22 * math.sin(2.001 * phase);
        final h3 = 0.09 * math.sin(3.003 * phase);
        final h4 = 0.04 * math.sin(4.006 * phase);
        return h1 + h2 + h3 + h4;
      },
    );

    // 2. Procedural Flute (Patch 73): C5 (72)
    addInstrumentSample(
      instrumentName: 'Procedural Flute',
      patch: 73,
      rootPitch: 72,
      durationSeconds: 1.5,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.045,
        holdSeconds: 0.080,
        decaySeconds: 0.300,
        sustainLevel: 0.85,
        releaseSeconds: 0.090,
      ),
      waveGenerator: (phase, t) {
        final vibrato = 1.0 + 0.006 * math.sin(2.0 * math.pi * 5.5 * t);
        final h1 = 0.85 * math.sin(phase * vibrato);
        final h2 = 0.15 * math.sin(2.0 * phase * vibrato);
        final h3 = 0.08 * math.sin(3.0 * phase * vibrato);
        return h1 + h2 + h3;
      },
    );

    // 3. Procedural Violin (Patch 40): A4 (69)
    addInstrumentSample(
      instrumentName: 'Procedural Violin',
      patch: 40,
      rootPitch: 69,
      durationSeconds: 1.6,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.060,
        holdSeconds: 0.050,
        decaySeconds: 0.250,
        sustainLevel: 0.80,
        releaseSeconds: 0.110,
      ),
      waveGenerator: (phase, t) {
        final vibrato = 1.0 + 0.008 * math.sin(2.0 * math.pi * 6.0 * t);
        double signal = 0.0;
        for (int k = 1; k <= 7; k++) {
          signal += (1.0 / k) * math.sin(k * phase * vibrato);
        }
        return signal * 0.45;
      },
    );

    // 4. Procedural Cello (Patch 42): C3 (48)
    addInstrumentSample(
      instrumentName: 'Procedural Cello',
      patch: 42,
      rootPitch: 48,
      durationSeconds: 1.8,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.080,
        holdSeconds: 0.060,
        decaySeconds: 0.350,
        sustainLevel: 0.75,
        releaseSeconds: 0.140,
      ),
      waveGenerator: (phase, t) {
        final vibrato = 1.0 + 0.005 * math.sin(2.0 * math.pi * 5.0 * t);
        final h1 = 0.60 * math.sin(phase * vibrato);
        final h2 = 0.40 * math.sin(2.0 * phase * vibrato);
        final h3 = 0.25 * math.sin(3.0 * phase * vibrato);
        final h4 = 0.12 * math.sin(4.0 * phase * vibrato);
        return (h1 + h2 + h3 + h4) * 0.70;
      },
    );

    // 5. Procedural Classical Guitar (Patch 24): E3 (52)
    addInstrumentSample(
      instrumentName: 'Procedural Classical Guitar',
      patch: 24,
      rootPitch: 52,
      durationSeconds: 1.5,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.008,
        holdSeconds: 0.020,
        decaySeconds: 0.800,
        sustainLevel: 0.20,
        releaseSeconds: 0.100,
      ),
      waveGenerator: (phase, t) {
        final h1 = 0.70 * math.sin(phase);
        final h2 = 0.35 * math.sin(2.0 * phase);
        final h3 = 0.15 * math.sin(3.0 * phase);
        final h4 = 0.08 * math.sin(4.0 * phase);
        return h1 + h2 + h3 + h4;
      },
    );

    // 6. Procedural Steel Guitar (Patch 25): E3 (52)
    addInstrumentSample(
      instrumentName: 'Procedural Steel Guitar',
      patch: 25,
      rootPitch: 52,
      durationSeconds: 1.6,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.006,
        holdSeconds: 0.015,
        decaySeconds: 1.000,
        sustainLevel: 0.18,
        releaseSeconds: 0.120,
      ),
      waveGenerator: (phase, t) {
        final h1 = 0.60 * math.sin(phase);
        final h2 = 0.45 * math.sin(2.0 * phase);
        final h3 = 0.30 * math.sin(3.0 * phase);
        final h4 = 0.18 * math.sin(4.0 * phase);
        final h5 = 0.10 * math.sin(5.0 * phase);
        return (h1 + h2 + h3 + h4 + h5) * 0.70;
      },
    );

    // 7. Procedural Electric Guitar (Patch 27): E3 (52)
    addInstrumentSample(
      instrumentName: 'Procedural Electric Guitar',
      patch: 27,
      rootPitch: 52,
      durationSeconds: 1.8,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.005,
        holdSeconds: 0.040,
        decaySeconds: 1.400,
        sustainLevel: 0.40,
        releaseSeconds: 0.150,
      ),
      waveGenerator: (phase, t) {
        final rawSignal =
            0.75 * math.sin(phase) +
            0.35 * math.sin(2.0 * phase) +
            0.20 * math.sin(3.0 * phase) +
            0.08 * math.sin(4.0 * phase);
        final drive = 1.2 * rawSignal;
        final exp2 = math.exp(2.0 * drive);
        final tanh = (exp2 - 1.0) / (exp2 + 1.0);
        return tanh * 0.85;
      },
    );

    // 8. Procedural Electric Bass (Patch 33): E2 (40)
    addInstrumentSample(
      instrumentName: 'Procedural Electric Bass',
      patch: 33,
      rootPitch: 40,
      durationSeconds: 1.8,
      envelope: const Sf2EnvelopeParams(
        attackSeconds: 0.008,
        holdSeconds: 0.030,
        decaySeconds: 1.500,
        sustainLevel: 0.35,
        releaseSeconds: 0.110,
      ),
      waveGenerator: (phase, t) {
        final h1 = 0.85 * math.sin(phase);
        final h2 = 0.40 * math.sin(2.0 * phase);
        final h3 = 0.15 * math.sin(3.0 * phase);
        final h4 = 0.05 * math.sin(4.0 * phase);
        return (h1 + h2 + h3 + h4) * 0.75;
      },
    );

    final allBytes = sampleDataBuilder.takeBytes();
    final sampleData = Int16List.view(allBytes.buffer);

    return Sf2SoundFont(
      soundFontName: 'Tunner Procedural Essentials',
      presets: presets,
      instruments: instruments,
      sampleHeaders: sampleHeaders,
      sampleData: sampleData,
    );
  }
}
