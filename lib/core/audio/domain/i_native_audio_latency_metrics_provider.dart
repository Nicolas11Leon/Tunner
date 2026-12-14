import 'audio_engine_latency_metrics.dart';
import 'i_studio_audio_device_matrix_service.dart';

extension StudioAudioLatencyMetricsAccess on IStudioAudioDeviceMatrixService {
  AudioEngineLatencyMetrics get audioLatencyMetrics =>
      this is INativeAudioLatencyMetricsProvider
      ? (this as INativeAudioLatencyMetricsProvider).audioLatencyMetrics
      : const AudioEngineLatencyMetrics.unavailable();
}
