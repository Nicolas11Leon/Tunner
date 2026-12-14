import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_engine_latency_metrics.dart';
import 'package:tunner/core/audio/presentation/audio_period_status_formatter.dart';

void main() {
  group('AudioEngineLatencyMetrics', () {
    test('calculates playback period with the backend sample rate', () {
      const metrics = AudioEngineLatencyMetrics(
        configuredSampleRate: 44100,
        configuredBlockFrames: 512,
        playbackSampleRate: 48000,
        playbackPeriodFrames: 256,
      );

      expect(metrics.estimatedPeriodMs, closeTo(1000 * 256 / 48000, 1e-9));
      expect(metrics.preferredPeriodFrames, 256);
      expect(metrics.preferredSampleRate, 48000);
      expect(
        AudioPeriodStatusFormatter.format(metrics),
        'PERIODO PLAYBACK REPORTADO: 256 frames • 48.0 kHz • 5.33 ms estimados',
      );
    });

    test('falls back to configured callback and labels its source', () {
      const metrics = AudioEngineLatencyMetrics(
        configuredSampleRate: 48000,
        configuredBlockFrames: 128,
        playbackSampleRate: null,
        playbackPeriodFrames: null,
      );

      expect(metrics.estimatedPeriodMs, closeTo(1000 * 128 / 48000, 1e-9));
      expect(
        AudioPeriodStatusFormatter.format(metrics),
        'PERIODO CALLBACK C11 CONFIGURADO: 128 frames • 48.0 kHz • 2.67 ms estimados',
      );
      expect(
        AudioPeriodStatusFormatter.format(metrics),
        isNot(contains('LATENCIA')),
      );
    });

    test('does not divide by zero when native metrics are unavailable', () {
      const metrics = AudioEngineLatencyMetrics.unavailable();

      expect(metrics.estimatedPeriodMs, isNull);
      expect(
        AudioPeriodStatusFormatter.format(metrics),
        'DATOS NATIVOS C11 NO DISPONIBLES',
      );
    });
  });
}
