part of 'stem_audio_synthesizer.dart';

mixin _StemFallbackSynthesisOperations {
  /// Sintetiza el stem de clics métricos del metrónomo como arreglo PCM.
  Float64List synthesizeMetronomeSamples({
    required HierarchicalScore score,
    required int bpm,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    required int totalSamples,
  }) {
    final buffer = Float64List(totalSamples);
    if (score.measures.isEmpty) return buffer;

    final safeBpm = bpm.clamp(20, 300);
    final TempoMap effectiveTempoMap =
        (score.tempoMap != null && bpm == score.baseBpm)
        ? score.tempoMap!
        : TempoMap.constant(safeBpm.toDouble());

    int currentMeasureStartTick960 = 0;

    for (final measure in score.measures) {
      final beatOffsets = measure.timeSignature.toTheory().beatStartTicks;

      for (int b = 0; b < beatOffsets.length; b++) {
        final beatTick960 = currentMeasureStartTick960 + beatOffsets[b];
        final beatStartSec = ticksToMs(beatTick960, effectiveTempoMap) / 1000.0;
        final beatStartSample = (beatStartSec * sampleRate).round();
        if (beatStartSample >= totalSamples) break;

        final isDownbeat = (b == 0);
        final clickBytes = PcmWavSynthesizer.generateMetronomeClickWav(
          isDownbeat: isDownbeat,
          sampleRate: sampleRate,
        );

        // Extraer muestras PCM de los datos del WAV (después de la cabecera de 44 bytes)
        final pcmData = ByteData.sublistView(clickBytes, 44);
        final clickSampleCount = pcmData.lengthInBytes ~/ 2;

        for (int c = 0; c < clickSampleCount; c++) {
          final targetIndex = beatStartSample + c;
          if (targetIndex >= totalSamples) break;
          final sampleVal = pcmData.getInt16(c * 2, Endian.little);
          buffer[targetIndex] += sampleVal.toDouble();
        }
      }

      currentMeasureStartTick960 += measure.timeSignature.totalTicks960;
    }

    return buffer;
  }
}
