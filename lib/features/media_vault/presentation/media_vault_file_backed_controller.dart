import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/i_studio_file_streaming_audio_channel.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../domain/i_media_io_port.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';

/// Coordinates large local assets while keeping file access out of the view model.
class MediaVaultFileBackedController {
  static const Set<String> streamableAudioExtensions = <String>{'wav', 'flac'};

  static Future<MediaImportResult?> importAudioSelection({
    required PlatformPickedFile file,
    required IPlatformFileStreamingPicker picker,
    required StudioFileSystemRepository? repository,
    required IMediaIoService ioService,
  }) {
    final extension = file.name.toLowerCase().split('.').last;
    if (!streamableAudioExtensions.contains(extension) ||
        repository is! IStudioWorkspaceFileStreamRepository ||
        file.path == null ||
        file.path!.isEmpty) {
      return Future<MediaImportResult?>.value();
    }
    final id = 'asset_${DateTime.now().microsecondsSinceEpoch}';
    final relativePath = 'media_vault/assets/$id.$extension';
    final storage = repository as IStudioWorkspaceFileStreamRepository;
    return ioService.importAudioStream(
      fileName: file.name,
      chunks: picker.openFileRead(file.path!),
      storageRelativePath: relativePath,
      storage: storage,
    );
  }

  static Future<bool> playPreview({
    required MediaAssetEntity asset,
    required StudioFileSystemRepository? repository,
    required IStudioAudioEngine? audioEngine,
    bool Function()? canPlay,
  }) async {
    final relativePath = asset.storageRelativePath;
    if (relativePath == null) return false;
    if (repository is! IStudioWorkspaceFileStreamRepository ||
        audioEngine == null) {
      throw StateError('No hay canal de streaming file-backed disponible.');
    }
    final storage = repository as IStudioWorkspaceFileStreamRepository;
    final path = await storage.resolveExistingFilePath(relativePath);
    if (canPlay != null && !canPlay()) return true;
    final channel = audioEngine.getChannel('media-vault-preview');
    if (channel is! IStudioFileStreamingAudioChannel) {
      throw StateError('El motor no expone reproducción nativa file-backed.');
    }
    final streamingChannel = channel as IStudioFileStreamingAudioChannel;
    await streamingChannel.loadFileStreamSource(
      filePath: path,
      title: asset.title,
      duration: Duration(milliseconds: asset.durationMs),
    );
    if (canPlay != null && !canPlay()) {
      await channel.stop();
      return true;
    }
    await channel.setVolume(0.85);
    await channel.play();
    return true;
  }

  static bool requiresFileBackedMixdownFallback(
    TimelineProjectEntity timeline,
    Map<String, MediaAssetEntity> assetsById,
  ) => timeline.tracks.expand((track) => track.clips).any((clip) {
    final asset = assetsById[clip.assetId];
    return asset?.storageRelativePath != null &&
        (asset?.pcmSamples == null || asset!.pcmSamples!.isEmpty);
  });

  static String mixdownSignature(
    TimelineProjectEntity timeline,
    Map<String, MediaAssetEntity> assetsById,
  ) {
    final sb = StringBuffer()
      ..write(timeline.projectId)
      ..write('|');
    for (final track in timeline.tracks) {
      final audible = timeline.isTrackAudible(track);
      sb
        ..write(track.trackId)
        ..write(':')
        ..write(audible ? '1' : '0')
        ..write(':')
        ..write(track.volume.toStringAsFixed(4))
        ..write('[');
      if (audible) {
        for (final clip in track.clips) {
          final asset = assetsById[clip.assetId];
          sb
            ..write(clip.clipId)
            ..write('@')
            ..write(clip.assetId)
            ..write('@')
            ..write(clip.startMs)
            ..write('@')
            ..write(clip.durationMs)
            ..write('@')
            ..write(clip.trimStartMs)
            ..write('@')
            ..write(clip.trimEndMs ?? -1)
            ..write('@')
            ..write(clip.gain.toStringAsFixed(4))
            ..write(clip.polarityInverted ? "-" : "+")
            ..write('@')
            ..write(clip.fades.toJson().toString())
            ..write('@')
            ..write(asset?.sampleRate ?? 0)
            ..write('@')
            ..write(asset?.pcmSamples?.length ?? 0)
            ..write(';');
        }
      }
      sb.write(']|');
    }
    return sb.toString();
  }

  const MediaVaultFileBackedController._();
}
