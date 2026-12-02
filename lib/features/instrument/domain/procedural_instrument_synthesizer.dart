import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart';
import '../../audio_synthesizer/domain/pcm_wav_synthesizer.dart';
import 'universal_instrument_definition.dart';
import 'instrument_customization_profile.dart';
import 'musical_phrase_entity.dart';

/// Motor de síntesis procedural acústica en memoria.
/// Emula cualquier instrumento del catálogo universal calculando la forma de onda
/// mediante síntesis aditiva armónica, envolvente ADSR, personalización tímbrica y micro-afinaciones.
class ProceduralInstrumentSynthesizer {
  static const int sampleRate = 44100;

  /// Genera un buffer PCM flotante normalizado [-1.0, 1.0] para una nota y duración dada.
  static Float32List synthesizeNote({
    required UniversalInstrumentDefinition instrument,
    required double frequencyHz,
    required double durationSeconds,
    double velocity = 0.8,
    int sampleRate = ProceduralInstrumentSynthesizer.sampleRate,
  }) {
    final customization = InstrumentCustomizationProfile.defaultFor(instrument);
    return synthesizeCustomNote(
      customization: customization,
      frequencyHz: frequencyHz,
      durationSeconds: durationSeconds,
      velocity: velocity,
      sampleRate: sampleRate,
    );
  }

  /// Genera un buffer PCM considerando el perfil completo de personalización del instrumento.
  static Float32List synthesizeCustomNote({
    required InstrumentCustomizationProfile customization,
    required double frequencyHz,
    required double durationSeconds,
    double velocity = 0.8,
    int sampleRate = ProceduralInstrumentSynthesizer.sampleRate,
  }) {
    final effectiveSampleRate = sampleRate > 0
        ? sampleRate
        : ProceduralInstrumentSynthesizer.sampleRate;
    final numSamples = (effectiveSampleRate * durationSeconds).toInt();
    if (numSamples <= 0) return Float32List(0);

    final buffer = Float32List(numSamples);

    final adsr = customization.instrument.timbralProfile.adsr;
    final baseHarmonics =
        customization.instrument.timbralProfile.harmonicOvertoneAmplitudes;
    final noiseRatio =
        customization.instrument.timbralProfile.noiseTransientRatio;
    final resonance = customization.resonanceFactor.clamp(0.0, 1.0);

    // Aplicar multiplicadores de personalización tímbrica y resonancia de caja
    final attackMs = adsr.attackMs * customization.attackMultiplier;
    final sustainLevel =
        (adsr.sustainLevel *
                customization.sustainMultiplier *
                (0.90 + 0.10 * resonance))
            .clamp(0.0, 1.0);
    final effectiveReleaseMs = adsr.releaseMs * (1.0 + resonance * 0.5);

    final attackSamples = (attackMs * effectiveSampleRate / 1000.0)
        .clamp(1.0, numSamples.toDouble())
        .toInt();
    final decaySamples = (adsr.decayMs * effectiveSampleRate / 1000.0)
        .clamp(1.0, numSamples.toDouble())
        .toInt();
    final releaseSamples = (effectiveReleaseMs * effectiveSampleRate / 1000.0)
        .clamp(1.0, numSamples.toDouble())
        .toInt();
    final sustainSamples = math.max(
      0,
      numSamples - attackSamples - decaySamples - releaseSamples,
    );

    final random = math.Random(42);
    double resonantState = 0.0;
    final double resonantFeedback = resonance * 0.35;

    for (int i = 0; i < numSamples; i++) {
      // 1. Ganancia ADSR
      double envelope = 0.0;
      if (i < attackSamples) {
        envelope = i / attackSamples;
      } else if (i < attackSamples + decaySamples) {
        final progress = (i - attackSamples) / decaySamples;
        envelope = 1.0 - progress * (1.0 - sustainLevel);
      } else if (i < attackSamples + decaySamples + sustainSamples) {
        envelope = sustainLevel;
      } else {
        final relProgress =
            (i - (attackSamples + decaySamples + sustainSamples)) /
            releaseSamples;
        envelope = sustainLevel * (1.0 - relProgress.clamp(0.0, 1.0));
      }

      // 2. Síntesis aditiva armónica con brillo ajustado
      double sampleValue = 0.0;
      final t = i / effectiveSampleRate;

      for (int h = 0; h < baseHarmonics.length; h++) {
        final harmonicFreq = frequencyHz * (h + 1);
        if (harmonicFreq < effectiveSampleRate / 2.0) {
          // Si h > 0 (sobretonos), se modula con harmonicBrightness
          final brightnessScale = (h == 0)
              ? 1.0
              : customization.harmonicBrightness;
          final amp = (baseHarmonics[h] * brightnessScale).clamp(0.0, 1.0);
          sampleValue += amp * math.sin(2.0 * math.pi * harmonicFreq * t);
        }
      }

      // 3. Transiente de ruido de ataque
      if (noiseRatio > 0.0 && i < attackSamples * 2) {
        final noise = (random.nextDouble() * 2.0 - 1.0) * noiseRatio;
        sampleValue += noise;
      }

      // 4. Resonancia fisica del cuerpo acustico (realimentacion resonante de primer orden)
      if (resonantFeedback > 0.0) {
        resonantState = sampleValue + resonantFeedback * resonantState;
        sampleValue =
            sampleValue * (1.0 - resonance * 0.25) +
            resonantState * (resonance * 0.25);
      }

      // 5. Normalización y escalado
      buffer[i] = (sampleValue * envelope * velocity * 0.35).clamp(-1.0, 1.0);
    }

    return buffer;
  }

  /// Sintetiza una estrofa musical completa reproduciendo secuencialmente cada una de sus notas.
  static Float32List synthesizePhrase({
    required InstrumentCustomizationProfile customization,
    required MusicalPhraseEntity phrase,
    int? bpmOverride,
    int sampleRate = ProceduralInstrumentSynthesizer.sampleRate,
  }) {
    final effectiveSampleRate = sampleRate > 0
        ? sampleRate
        : ProceduralInstrumentSynthesizer.sampleRate;
    final bpm = bpmOverride ?? phrase.defaultBpm;
    final tempoMap = TempoMap.constant((bpm > 0 ? bpm : 120).toDouble());
    final secondsPerTick =
        ticksToMs(legacyTickToPpq960Factor, tempoMap) / 1000.0;

    // Calcular tamaño total del buffer
    final totalDurationSeconds = phrase.totalTicks * secondsPerTick;
    final totalSamples = (effectiveSampleRate * totalDurationSeconds).toInt();
    final phraseBuffer = Float32List(totalSamples);

    int writeOffset = 0;

    for (final note in phrase.notes) {
      final noteDuration = note.durationTicks * secondsPerTick;
      final noteSampleCount = (effectiveSampleRate * noteDuration).toInt();

      if (!note.isRest) {
        // Calcular frecuencia exacta considerando micro-afinaciones y temperamento
        final freqHz = customization.calculateFrequencyForMidiNote(
          note.midiNote,
        );

        final noteBuffer = synthesizeCustomNote(
          customization: customization,
          frequencyHz: freqHz,
          durationSeconds: noteDuration,
          velocity: note.velocity,
          sampleRate: effectiveSampleRate,
        );

        // Copiar muestras al buffer de la estrofa
        for (
          int i = 0;
          i < noteBuffer.length && (writeOffset + i) < totalSamples;
          i++
        ) {
          phraseBuffer[writeOffset + i] += noteBuffer[i];
        }
      }

      writeOffset += noteSampleCount;
    }

    return phraseBuffer;
  }

  /// Convierte un buffer PCM flotante [-1.0, 1.0] a un archivo canónico WAV PCM de 16 bits.
  static Uint8List floatBufferToWavBytes(
    Float32List floatSamples, {
    int sampleRate = sampleRate,
  }) {
    final pcmBytes = ByteData(floatSamples.length * 2);
    for (int i = 0; i < floatSamples.length; i++) {
      final sample = (floatSamples[i] * 32767.0)
          .clamp(-32768.0, 32767.0)
          .round();
      pcmBytes.setInt16(i * 2, sample, Endian.little);
    }
    final header = PcmWavSynthesizer.buildWavHeader(
      pcmDataBytes: pcmBytes.lengthInBytes,
      sampleRate: sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );
    final result = Uint8List(header.length + pcmBytes.lengthInBytes);
    result.setRange(0, header.length, header);
    result.setRange(
      header.length,
      result.length,
      pcmBytes.buffer.asUint8List(),
    );
    return result;
  }
}
