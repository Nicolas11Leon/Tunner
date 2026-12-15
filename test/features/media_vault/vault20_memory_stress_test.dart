import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/data/timeline_mixdown_isolate_helper.dart';
import 'package:tunner/features/media_vault/domain/in_memory_media_vault_repository.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';

void main() {
  test(
    '64 clips stay within the Float32 budget and release catalog references',
    () {
      const clipCount = 64;
      const samplesPerClip = 44100;
      final repository = InMemoryMediaVaultRepository(seedDefaultAssets: false);
      for (var cycle = 0; cycle < 4; cycle++) {
        final assets = <String, MediaAssetEntity>{};
        final clips = <TimelineClipEntity>[];
        final mutedClips = <TimelineClipEntity>[];
        for (var i = 0; i < clipCount; i++) {
          final id = 'asset_${cycle}_$i';
          final pcm = Float32List(samplesPerClip)
            ..fillRange(0, samplesPerClip, 0.1);
          final asset = MediaAssetEntity(
            id: id,
            title: id,
            fileName: '$id.wav',
            extensionName: 'wav',
            kind: MediaAssetKind.audioTrack,
            durationMs: 1000,
            createdAt: DateTime.utc(2026),
            pcmSamples: pcm,
          );
          repository.upsert(asset);
          assets[id] = asset;
          final clip = TimelineClipEntity(
            clipId: 'clip_$i',
            assetId: id,
            label: id,
            assetKind: MediaAssetKind.audioTrack,
            startMs: i * 1000,
            durationMs: 1000,
          );
          (i < 48 ? clips : mutedClips).add(clip);
        }
        final fileAsset = MediaAssetEntity(
          id: 'file',
          title: 'file',
          fileName: 'file.wav',
          extensionName: 'wav',
          kind: MediaAssetKind.audioTrack,
          durationMs: 1000,
          createdAt: DateTime.utc(2026),
          storageRelativePath: 'media_vault/assets/file.wav',
        );
        repository.upsert(fileAsset);
        assets[fileAsset.id] = fileAsset;
        final project = TimelineProjectEntity(
          projectId: 'stress',
          title: 'stress',
          tracks: [
            TimelineTrackEntity(
              trackId: 'audible',
              name: 'audible',
              kind: TimelineTrackKind.deckA,
              clips: clips,
            ),
            TimelineTrackEntity(
              trackId: 'muted',
              name: 'muted',
              kind: TimelineTrackKind.deckB,
              isMuted: true,
              clips: mutedClips,
            ),
          ],
        );
        final bytes = repository.getAll().fold<int>(
          0,
          (sum, asset) => sum + (asset.pcmSamples?.lengthInBytes ?? 0),
        );
        expect(bytes, clipCount * samplesPerClip * Float32List.bytesPerElement);
        expect(fileAsset.pcmSamples, isNull);
        final selected = TimelineMixdownIsolateHelper.collectReferencedPcm(
          project,
          assets,
        );
        expect(selected.length, clips.length);
        for (final entry in selected.entries) {
          expect(identical(entry.value, assets[entry.key]!.pcmSamples), isTrue);
        }
        selected.clear();
        repository.clear();
        assets.clear();
        expect(repository.getAll(), isEmpty);
        expect(selected, isEmpty);
      }
    },
  );
}
