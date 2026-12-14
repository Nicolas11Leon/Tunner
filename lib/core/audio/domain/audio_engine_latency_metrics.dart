/// Datos del periodo de callback C11 y del periodo interno de playback reportado.
/// No describe latencia acústica ni ida y vuelta.
class AudioEngineLatencyMetrics {
  final int configuredSampleRate;
  final int configuredBlockFrames;
  final int? playbackSampleRate;
  final int? playbackPeriodFrames;

  const AudioEngineLatencyMetrics({
    required this.configuredSampleRate,
    required this.configuredBlockFrames,
    required this.playbackSampleRate,
    required this.playbackPeriodFrames,
  });

  const AudioEngineLatencyMetrics.unavailable()
    : configuredSampleRate = 0,
      configuredBlockFrames = 0,
      playbackSampleRate = null,
      playbackPeriodFrames = null;

  bool get hasPlaybackPeriod =>
      playbackSampleRate != null &&
      playbackSampleRate! > 0 &&
      playbackPeriodFrames != null &&
      playbackPeriodFrames! > 0;

  int? get preferredPeriodFrames => hasPlaybackPeriod
      ? playbackPeriodFrames
      : configuredBlockFrames > 0
      ? configuredBlockFrames
      : null;

  int? get preferredSampleRate => hasPlaybackPeriod
      ? playbackSampleRate
      : configuredSampleRate > 0
      ? configuredSampleRate
      : null;

  double? get estimatedPeriodMs {
    final frames = preferredPeriodFrames;
    final rate = preferredSampleRate;
    if (frames == null || rate == null || rate <= 0) return null;
    return 1000.0 * frames / rate;
  }
}

/// Capacidad opcional de un servicio de matriz respaldado por telemetría C11.
abstract interface class INativeAudioLatencyMetricsProvider {
  AudioEngineLatencyMetrics get audioLatencyMetrics;
}
