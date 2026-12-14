import '../domain/audio_engine_latency_metrics.dart';

/// Formatea el periodo reportado sin confundirlo con latencia hardware.
abstract final class AudioPeriodStatusFormatter {
  static const String limitation =
      'Es un periodo de búfer estimado; excluye convertidores, colas del '
      'sistema operativo, driver y latencia acústica de ida y vuelta.';

  static String format(AudioEngineLatencyMetrics metrics) {
    final frames = metrics.preferredPeriodFrames;
    final sampleRate = metrics.preferredSampleRate;
    final milliseconds = metrics.estimatedPeriodMs;
    if (frames == null || sampleRate == null || milliseconds == null) {
      return 'DATOS NATIVOS C11 NO DISPONIBLES';
    }
    final source = metrics.hasPlaybackPeriod
        ? 'PLAYBACK REPORTADO'
        : 'CALLBACK C11 CONFIGURADO';
    return 'PERIODO $source: $frames frames • '
        '${(sampleRate / 1000).toStringAsFixed(1)} kHz • '
        '${milliseconds.toStringAsFixed(2)} ms estimados';
  }
}
