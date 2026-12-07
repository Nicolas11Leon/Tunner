import 'dart:io';
import 'dart:typed_data';

import 'package:tunner/core/music_domain/song_package_entity.dart';

import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../song_library/domain/alexandria_library_catalog.dart';
import '../../../song_library/domain/song_decomposer_service.dart';
import '../../domain/dj_audio_processor.dart';
import '../dj_console_view_model.dart';

/// Carga el contenido de [payload] en el deck [deckId] esperando (await) a que
/// el buffer de audio nuevo reemplace al anterior antes de retornar.
Future<void> loadPayloadIntoDjDeck(
  DjConsoleViewModel vm,
  String deckId,
  StudioDragPayload payload,
) async {
  switch (payload.kind) {
    case StudioDragPayloadKind.alexandriaSong:
      final rawQuery =
          (payload.metadata['presetId'] as String?) ??
          (payload.metadata['songId'] as String?) ??
          (payload.metadata['songQuery'] as String?) ??
          payload.id;
      final normalizedQuery = rawQuery.trim().toLowerCase();
      final titleQuery = payload.title.trim().toLowerCase();
      final curated = SongDecomposerService.getCuratedLibrary();
      SongPackage? matchedCurated;
      for (final song in curated) {
        final idLower = song.id.toLowerCase();
        final titleLower = song.title.toLowerCase();
        if (idLower == normalizedQuery ||
            titleLower == titleQuery ||
            (normalizedQuery.isNotEmpty && idLower.contains(normalizedQuery)) ||
            (titleQuery.isNotEmpty && titleLower.contains(titleQuery))) {
          matchedCurated = song;
          break;
        }
      }
      if (matchedCurated != null) {
        final samples = DjAudioProcessor().synthesizeSongPackageTrack(
          matchedCurated,
          deckId: deckId,
          durationMs: 16000,
        );
        await vm.loadTrackWithBeatTrackingAsync(
          deckId,
          title: matchedCurated.title,
          artist: matchedCurated.composer,
          audioSamples: samples,
          explicitBpm: matchedCurated.defaultBpm.toDouble(),
        );
        return;
      }

      AlexandriaSongPreset? alexPreset;
      for (final p in AlexandriaLibraryCatalog.presets) {
        if (p.id.toLowerCase() == normalizedQuery ||
            p.title.toLowerCase() == titleQuery) {
          alexPreset = p;
          break;
        }
      }
      final targetTitle = alexPreset?.title ?? payload.title;
      final targetBpm = alexPreset?.bpm ?? payload.bpm ?? 124.0;
      final targetArtist =
          alexPreset?.genre ?? payload.subtitle ?? 'Alexandria';
      final samples = DjAudioProcessor().synthesizePresetTrack(
        targetTitle,
        bpm: targetBpm,
        deckId: deckId,
        durationMs: 16000,
      );
      await vm.loadTrackWithBeatTrackingAsync(
        deckId,
        title: targetTitle,
        artist: targetArtist,
        audioSamples: samples,
        explicitBpm: targetBpm,
      );
      return;

    case StudioDragPayloadKind.scoreFile:
      SongPackage? songPackage = payload.metadata['songPackage'] is SongPackage
          ? payload.metadata['songPackage'] as SongPackage
          : null;
      if (songPackage == null) {
        final scoreId = (payload.metadata['scoreId'] as String?)?.toLowerCase();
        final titleLower = payload.title.trim().toLowerCase();
        for (final song in SongDecomposerService.getCuratedLibrary()) {
          if ((scoreId != null && song.id.toLowerCase() == scoreId) ||
              song.title.toLowerCase() == titleLower) {
            songPackage = song;
            break;
          }
        }
      }
      if (songPackage != null) {
        final samples = DjAudioProcessor().synthesizeSongPackageTrack(
          songPackage,
          deckId: deckId,
          durationMs: 16000,
        );
        await vm.loadTrackWithBeatTrackingAsync(
          deckId,
          title: songPackage.title,
          artist: songPackage.composer,
          audioSamples: samples,
          explicitBpm: songPackage.defaultBpm.toDouble(),
        );
        return;
      }
      final samples = DjAudioProcessor().synthesizePresetTrack(
        payload.title,
        bpm: payload.bpm ?? 120.0,
        deckId: deckId,
        durationMs: 8000,
      );
      await vm.loadTrackWithBeatTrackingAsync(
        deckId,
        title: payload.title,
        artist: payload.subtitle ?? 'Partitura',
        audioSamples: samples,
        explicitBpm: payload.bpm,
      );
      return;

    case StudioDragPayloadKind.audioFile:
    case StudioDragPayloadKind.mediaClip:
      if (payload.hasBinaryContent || payload.hasFilePath) {
        Uint8List? resolvedBytes = payload.bytes;
        if ((resolvedBytes == null || resolvedBytes.isEmpty) &&
            payload.hasFilePath) {
          final path = payload.filePath!;
          try {
            final diskFile = File(path);
            if (await diskFile.exists()) {
              resolvedBytes = await diskFile.readAsBytes();
            }
          } catch (_) {}
        }
        await vm.loadDeckTrack(
          deckId: deckId,
          filePath: payload.filePath,
          wavBytes: resolvedBytes,
          title: payload.title,
          artist: payload.subtitle,
          bpm: payload.bpm,
        );
        return;
      }
      final synthSamples = DjAudioProcessor().synthesizePresetTrack(
        payload.title,
        bpm: payload.bpm ?? 124.0,
        deckId: deckId,
        durationMs: 8000,
      );
      await vm.loadTrackWithBeatTrackingAsync(
        deckId,
        title: payload.title,
        artist: payload.subtitle ?? 'Estudio',
        audioSamples: synthSamples,
        explicitBpm: payload.bpm,
      );
      return;

    default:
      return;
  }
}
