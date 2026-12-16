import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

void main() {
  test('clamps visual sizing and rejects non-finite values', () {
    final vm = MediaVaultViewModel();
    addTearDown(vm.dispose);

    vm.setTrackHeight(500);
    expect(vm.trackHeight, 160);
    vm.setTrackHeight(10);
    expect(vm.trackHeight, 56);
    vm.setTrackHeight(double.nan);
    expect(vm.trackHeight, 56);

    vm.setZoom(500);
    expect(vm.pixelsPerSecond, 240);
    vm.setZoom(10);
    expect(vm.pixelsPerSecond, 30);
    vm.setZoom(double.infinity);
    expect(vm.pixelsPerSecond, 30);
  });

  test('splits a clip and applies isolated mix and fade edits', () {
    final vm = MediaVaultViewModel(
      initialTimeline: const TimelineProjectEntity(
        projectId: 'clip-edit',
        title: 'Clip editing',
        snapToBeatgrid: false,
        tracks: [
          TimelineTrackEntity(
            trackId: 'track-a',
            name: 'Audio',
            kind: TimelineTrackKind.deckA,
            clips: [
              TimelineClipEntity(
                clipId: 'clip-a',
                assetId: 'asset-a',
                label: 'Audio',
                assetKind: MediaAssetKind.audioTrack,
                startMs: 0,
                durationMs: 2000,
              ),
            ],
          ),
        ],
      ),
    );
    addTearDown(vm.dispose);

    vm.splitClip(trackId: 'track-a', clipId: 'clip-a', atMs: 1000);
    final split = vm.timeline.tracks.single.clips;
    expect(split, hasLength(2));
    expect(split.map((clip) => clip.durationMs), [1000, 1000]);

    final right = split.last;
    vm.setClipMix(
      trackId: 'track-a',
      clipId: right.clipId,
      gain: 0.6,
      polarityInverted: true,
    );
    vm.setClipFades(
      trackId: 'track-a',
      clipId: right.clipId,
      fades: const ClipFadeEnvelope(fadeInMs: 120, fadeOutMs: 80),
    );

    final edited = vm.timeline.tracks.single.clips.last;
    expect(edited.gain, 0.6);
    expect(edited.polarityInverted, isTrue);
    expect(edited.fades.fadeInMs, 120);
    expect(edited.fades.fadeOutMs, 80);
    expect(vm.timeline.tracks.single.clips.first.gain, 1.0);
  });
}
