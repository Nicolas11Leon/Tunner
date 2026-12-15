import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/media_vault_headless_controller.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/domain/media_synergy_target.dart';

void main() {
  final asset = MediaAssetEntity(
    id: 'a',
    title: 'Base',
    fileName: 'base.wav',
    extensionName: 'wav',
    kind: MediaAssetKind.audioTrack,
    durationMs: 4000,
    createdAt: DateTime.utc(2026),
  );

  test('organiza, filtra y elimina clips del catálogo', () {
    final vault = MediaVaultHeadlessController();
    vault.registerAssets([asset]);
    expect(vault.findAsset('a'), asset);
    expect(
      vault.searchAssets(query: 'Base', kindFilter: MediaAssetKind.audioTrack),
      [asset],
    );
    expect(
      vault.placeAssetOnTrack(
        assetId: 'missing',
        trackId: 'track_deck_a',
        rawStartMs: 0,
      ),
      isNull,
    );
    expect(
      vault.placeAssetOnTrack(assetId: 'a', trackId: 'missing', rawStartMs: 0),
      isNull,
    );
    final id = vault.placeAssetOnTrack(
      assetId: 'a',
      trackId: 'track_deck_a',
      rawStartMs: 1000,
    )!;
    vault.moveClip(trackId: 'track_deck_a', clipId: id, rawStartMs: 2000);
    vault.trimClip(
      trackId: 'track_deck_a',
      clipId: id,
      trimStartMs: 100,
      trimEndMs: 2000,
    );
    vault.toggleTrackMute('track_deck_a');
    expect(vault.isTrackAudible('track_deck_a'), isFalse);
    vault.toggleTrackMute('track_deck_a');
    vault.toggleTrackSolo('track_deck_a');
    expect(vault.isTrackAudible('track_deck_b'), isFalse);
    vault.setTrackState('track_deck_a', isSolo: false);
    expect(vault.isTrackAudible('track_deck_a'), isTrue);
    expect(vault.isTrackAudible('missing'), isFalse);
    vault.removeClip(trackId: 'track_deck_a', clipId: id);
    vault.placeAssetOnTrack(
      assetId: 'a',
      trackId: 'track_deck_a',
      rawStartMs: 0,
    );
    expect(vault.removeAsset('a'), isTrue);
    expect(vault.removeAsset('a'), isFalse);
    expect(vault.project.tracks.first.clips, isEmpty);
    vault.clearAll();
    expect(vault.assets, isEmpty);
  });

  test('restaura catálogo, contador y opciones', () async {
    final vault = MediaVaultHeadlessController()..registerAsset(asset);
    vault.placeAssetOnTrack(
      assetId: 'a',
      trackId: 'track_deck_a',
      rawStartMs: 0,
    );
    vault.setMasterBpm(double.nan);
    expect(vault.project.masterBpm, 124);
    vault.setMasterBpm(999);
    expect(vault.project.masterBpm, 240);
    vault.setGridMode(TimelineGridMode.free);
    vault.setSnapToBeatgrid(true);
    final restored = MediaVaultHeadlessController();
    expect(restored.loadFromJsonString('[]'), isFalse);
    expect(restored.loadFromJsonString(vault.toJsonString()), isTrue);
    expect(restored.assets.map((a) => a.id), contains('a'));
    expect(
      restored.placeAssetOnTrack(
        assetId: 'a',
        trackId: 'track_deck_a',
        rawStartMs: 0,
      ),
      'clip_2',
    );
    await restored.importBytes(fileName: 'test.wav', bytes: Uint8List(0));
    await restored.exportTimeline(MediaExportFormat.wavMixdown);
    restored.loadFromJson({});
    expect(restored.assets, isEmpty);
  });
}
