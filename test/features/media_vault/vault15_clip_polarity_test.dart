import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/media_vault/data/timeline_mixdown_isolate_helper.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_file_backed_controller.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_clip_menu.dart';

TimelineClipEntity clip(String id) => TimelineClipEntity(
  clipId: id,
  assetId: 'a',
  label: 'Audio',
  assetKind: MediaAssetKind.audioTrack,
  startMs: 0,
  durationMs: 1000,
);

TimelineProjectEntity project(List<TimelineClipEntity> clips) =>
    TimelineProjectEntity(
      projectId: 'p',
      title: 'p',
      tracks: [
        TimelineTrackEntity(
          trackId: 't',
          name: 't',
          kind: TimelineTrackKind.deckA,
          clips: clips,
        ),
      ],
    );

void main() {
  test('mix settings persist, clamp and survive splitting', () {
    final edited = project([
      clip('c'),
    ]).setClipMix(trackId: 't', clipId: 'c', gain: 3, polarityInverted: true);
    final restored = TimelineProjectEntity.fromJson(edited.toJson());
    final c = restored.tracks.single.clips.single;
    expect(c.gain, TimelineClipEntity.maxGain);
    expect(c.polarityInverted, isTrue);
    expect(
      TimelineClipEntity.fromJson(clip('old').toJson()).polarityInverted,
      isFalse,
    );
    final split = restored.splitClip(
      trackId: 't',
      clipId: 'c',
      newClipId: 'r',
      atMs: 500,
    );
    expect(split.tracks.single.clips.every((c) => c.polarityInverted), isTrue);
    expect(
      MediaVaultFileBackedController.mixdownSignature(edited, {}),
      isNot(
        MediaVaultFileBackedController.mixdownSignature(
          edited.setClipMix(
            trackId: 't',
            clipId: 'c',
            gain: 1.5,
            polarityInverted: false,
          ),
          {},
        ),
      ),
    );
  });

  testWidgets('clip menu saves gain and polarity', (tester) async {
    (double, bool)? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaVaultClipMenu(
            clip: clip('c'),
            playheadMs: 0,
            onSplit: () {},
            onRemove: () {},
            onFades: (_) {},
            onMix: (gain, inverted) => result = (gain, inverted),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Editar clip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ganancia y polaridad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invertir polaridad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(result, (1.0, true));
  });

  test('opposite polarity cancels matching audio in the mixdown', () {
    final pcm = Float32List(48000)..fillRange(0, 48000, 0.2);
    final asset = MediaAssetEntity(
      id: 'a',
      title: 'a',
      fileName: 'a.wav',
      extensionName: 'wav',
      kind: MediaAssetKind.audioTrack,
      durationMs: 1000,
      createdAt: DateTime.utc(2026),
      sampleRate: 48000,
      pcmSamples: pcm,
    );
    final p = project([
      clip('c'),
      clip('r'),
    ]).setClipMix(trackId: 't', clipId: 'r', gain: 1, polarityInverted: true);
    final result = TimelineMixdownIsolateHelper.renderWavMixdownSync(
      project: p,
      assetsById: {'a': asset},
      fileName: 'x.wav',
      sampleRate: 48000,
    );
    final samples = const CanonicalWavCodec().tryDecode(result.bytes)!.samples;
    expect(samples.every((s) => s.abs() < 0.001), isTrue);
  });
}
