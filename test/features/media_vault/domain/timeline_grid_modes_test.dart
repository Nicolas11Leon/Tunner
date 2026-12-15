import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';

void main() {
  final project = TimelineProjectEntity.defaultWorkspace().copyWith(
    masterBpm: 120,
  );

  test('grid follows quarter notes, meter and free positions', () {
    final beat = project.copyWith(gridMode: TimelineGridMode.beat);
    final bar = project.copyWith(gridMode: TimelineGridMode.bar);
    final free = project.copyWith(gridMode: TimelineGridMode.free);
    expect(beat.quantizeMs(1200), 1000);
    expect(bar.quantizeMs(1200), 2000);
    expect(free.quantizeMs(1200), 1200);
    expect(free.quantizeMs(-1), 0);
    expect(bar.copyWith(meterNumerator: 3).quantizeMs(800), 1500);
    final compound = bar.copyWith(meterNumerator: 6, meterDenominator: 8);
    expect(compound.barDurationMs, 1500);
    expect(compound.quantizeMs(800), 1500);
    expect(compound.copyWith(masterBpm: 60).barDurationMs, 3000);
  });

  test('collisions advance to the next selected boundary', () {
    final track = TimelineTrackEntity(
      trackId: 'a',
      name: 'A',
      kind: TimelineTrackKind.deckA,
      clips: const [
        TimelineClipEntity(
          clipId: 'clip',
          assetId: 'asset',
          label: 'Clip',
          assetKind: MediaAssetKind.audioTrack,
          startMs: 0,
          durationMs: 1200,
        ),
      ],
    );
    expect(
      project
          .copyWith(gridMode: TimelineGridMode.bar)
          .resolveNonOverlappingStartMs(track, 0, 200),
      2000,
    );
    expect(
      project
          .copyWith(gridMode: TimelineGridMode.beat)
          .resolveNonOverlappingStartMs(track, 0, 200),
      1500,
    );
    expect(
      project
          .copyWith(gridMode: TimelineGridMode.free)
          .resolveNonOverlappingStartMs(track, 0, 200),
      1200,
    );
  });

  test('grid and meter round trip and legacy projects retain their mode', () {
    final saved = project.copyWith(
      gridMode: TimelineGridMode.bar,
      meterNumerator: 6,
      meterDenominator: 8,
    );
    final restored = TimelineProjectEntity.fromJson(saved.toJson());
    expect(restored.gridMode, TimelineGridMode.bar);
    expect(restored.meterNumerator, 6);
    expect(restored.meterDenominator, 8);
    expect(
      TimelineProjectEntity.fromJson({'snapToBeatgrid': false}).gridMode,
      TimelineGridMode.free,
    );
    expect(
      TimelineProjectEntity.fromJson({'snapToBeatgrid': true}).gridMode,
      TimelineGridMode.beat,
    );
    final invalid = TimelineProjectEntity.fromJson({
      'gridMode': 'unknown',
      'meterNumerator': -1,
      'meterDenominator': 3,
    });
    expect(invalid.gridMode, TimelineGridMode.beat);
    expect(invalid.meterNumerator, 4);
    expect(invalid.meterDenominator, 4);
  });
}
