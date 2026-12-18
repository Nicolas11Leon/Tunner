import 'dart:typed_data';

import '../../../core/audio/domain/audio_resampler.dart';
import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../audio_synthesizer/domain/sf2/i_soundfont_synthesizer_service.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import 'timeline_mixdown_isolate_helper.dart';
import 'vault_audio_encoder.dart';

class VaultTimelineAudioExporter {
  final VaultAudioEncoder encoder;
  final ResampleQuality resampleQuality;
  final ISoundFontSynthesizerService? soundFontService;
  final int sampleRate;
  const VaultTimelineAudioExporter({
    required this.encoder,
    required this.resampleQuality,
    required this.soundFontService,
    required this.sampleRate,
  });

  Future<MediaExportResult> export(
    TimelineProjectEntity project,
    Map<String, MediaAssetEntity> assets,
    MediaExportFormat format,
    String baseName, [
    void Function(double)? onProgress,
  ]) async {
    final compressed =
        format == MediaExportFormat.flacMixdown ||
        format == MediaExportFormat.mp3Mixdown;
    final fileName = '$baseName.${format.fileExtension}';
    try {
      final rendered = await TimelineMixdownIsolateHelper.renderWavMixdownAsync(
        project: project,
        assetsById: assets,
        fileName: fileName,
        sampleRate: sampleRate,
        resampleQuality: resampleQuality,
        soundFontService: soundFontService,
        sampleFormat: format == MediaExportFormat.wavMixdown
            ? WavSampleFormat.pcm16
            : WavSampleFormat.pcm24,
        allowMissingAssetPlaceholder: false,
        onProgress: onProgress == null
            ? null
            : (value) => onProgress(value * (compressed ? 0.8 : 0.95)),
      );
      if (!rendered.success) return rendered;
      if (!compressed) {
        onProgress?.call(1);
        return rendered;
      }
      return await encoder.encode(
        wav: rendered.bytes,
        fileName: fileName,
        format: format,
        durationMs: project.totalDurationMs < 1000
            ? 1000
            : project.totalDurationMs,
        onProgress: onProgress == null
            ? null
            : (value) => onProgress(0.8 + value * 0.2),
      );
    } catch (error) {
      return MediaExportResult(
        success: false,
        fileName: fileName,
        bytes: Uint8List(0),
        message: 'No se pudo exportar la mezcla: $error',
      );
    }
  }
}
