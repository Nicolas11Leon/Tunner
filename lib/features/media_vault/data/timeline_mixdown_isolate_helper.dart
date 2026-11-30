import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import '../domain/wav_pcm_codec.dart';

/// Helper de capa de datos para renderizar el mixdown WAV del timeline
/// y recortar segmentos PCM fuera del hilo principal mediante [Isolate.run].
class TimelineMixdownIsolateHelper {
  static const int defaultExportSampleRate = 44100;

  const TimelineMixdownIsolateHelper._();

  /// Renderiza el mixdown WAV completo de [project] en un Isolate secundario.
  static Future<MediaExportResult> renderWavMixdownAsync({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required String fileName,
    int sampleRate = defaultExportSampleRate,
  }) {
    return Isolate.run(
      () => renderWavMixdownSync(
        project: project,
        assetsById: assetsById,
        fileName: fileName,
        sampleRate: sampleRate,
      ),
    );
  }

  /// Recorta un buffer WAV desde [fromMs] en un Isolate secundario sin resintetizar el timeline.
  static Future<Uint8List> sliceWavFromMsAsync({
    required Uint8List wavBytes,
    required int fromMs,
  }) {
    if (fromMs <= 0) {
      return Future<Uint8List>.value(wavBytes);
    }
    return Isolate.run(() {
      const codec = WavPcmCodec();
      final decoded = codec.decode(wavBytes);
      if (decoded == null || decoded.monoSamples.isEmpty) {
        return wavBytes;
      }
      final startSample = math.min(
        decoded.monoSamples.length - 1,
        ((fromMs / 1000.0) * decoded.sampleRate).round().clamp(
          0,
          decoded.monoSamples.length - 1,
        ),
      );
      final sliced = Float64List.sublistView(decoded.monoSamples, startSample);
      return codec.encodeMono16Bit(sliced, sampleRate: decoded.sampleRate);
    });
  }

  /// Implementacion pura ejecutable dentro de un Isolate para mezclar pistas del timeline a WAV 16-bit.
  static MediaExportResult renderWavMixdownSync({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required String fileName,
    int sampleRate = defaultExportSampleRate,
  }) {
    if (project.isEmpty) {
      return MediaExportResult(
        success: false,
        fileName: fileName,
        bytes: Uint8List(0),
        message: 'La linea de tiempo esta vacia. Arrastra al menos un clip.',
      );
    }

    final totalMs = math.max(1000, project.totalDurationMs);
    final totalSamples = ((totalMs / 1000.0) * sampleRate).ceil();
    final mixBuffer = Float64List(totalSamples);

    for (final track in project.tracks) {
      if (!project.isTrackAudible(track)) {
        continue;
      }
      for (final clip in track.clips) {
        final asset = assetsById[clip.assetId];
        final startSample = ((clip.startMs / 1000.0) * sampleRate).round();
        final clipGain = (track.volume * clip.gain).clamp(0.0, 1.5);

        if (asset?.pcmSamples != null && asset!.pcmSamples!.isNotEmpty) {
          final src = asset.pcmSamples!;
          final maxLen = math.min(src.length, totalSamples - startSample);
          for (int i = 0; i < maxLen; i++) {
            final dstIdx = startSample + i;
            if (dstIdx >= 0 && dstIdx < mixBuffer.length) {
              mixBuffer[dstIdx] += src[i] * clipGain;
            }
          }
        } else {
          final clickLen = math.min(
            (0.05 * sampleRate).round(),
            totalSamples - startSample,
          );
          for (int i = 0; i < clickLen; i++) {
            final env = 1.0 - (i / math.max(1, clickLen));
            final s = math.sin(2.0 * math.pi * 440.0 * (i / sampleRate));
            final dstIdx = startSample + i;
            if (dstIdx >= 0 && dstIdx < mixBuffer.length) {
              mixBuffer[dstIdx] += s * env * 0.25 * clipGain;
            }
          }
        }
      }
    }

    for (int i = 0; i < mixBuffer.length; i++) {
      if (mixBuffer[i].abs() > 1.0) {
        mixBuffer[i] = mixBuffer[i] > 0 ? 1.0 : -1.0;
      }
    }

    const codec = WavPcmCodec();
    final wavBytes = codec.encodeMono16Bit(mixBuffer, sampleRate: sampleRate);
    return MediaExportResult(
      success: true,
      fileName: fileName,
      bytes: wavBytes,
      message:
          'Mixdown WAV exportado (${(wavBytes.length / 1024).toStringAsFixed(1)} KB).',
    );
  }
}
