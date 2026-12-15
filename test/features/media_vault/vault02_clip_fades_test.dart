import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/media_vault/data/timeline_mixdown_isolate_helper.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';

TimelineClipEntity _clip({ClipFadeEnvelope fades = const ClipFadeEnvelope()}) =>
    TimelineClipEntity(
      clipId: 'c',
      assetId: 'a',
      label: 'Audio',
      assetKind: MediaAssetKind.audioTrack,
      startMs: 100,
      durationMs: 1000,
      trimStartMs: 200,
      fades: fades,
    );

TimelineProjectEntity _project(TimelineClipEntity clip) =>
    TimelineProjectEntity(
      projectId: 'p',
      title: 'p',
      tracks: [
        TimelineTrackEntity(
          trackId: 't',
          name: 't',
          kind: TimelineTrackKind.deckA,
          clips: [clip],
        ),
      ],
    );

void main() {
  test('split preserves source and both fade phases', () {
    const fades = ClipFadeEnvelope(
      fadeInMs: 800,
      fadeOutMs: 700,
      inCurve: ClipFadeCurve.exponential,
    );
    final project = _project(_clip(fades: fades));
    final split = project.splitClip(
      trackId: 't',
      clipId: 'c',
      newClipId: 'r',
      atMs: 500,
    );
    final left = split.tracks.single.clips.first;
    final right = split.tracks.single.clips.last;
    expect(left.trimEndMs, 600);
    expect(right.trimStartMs, 600);
    expect(left.durationMs + right.durationMs, 1000);
    for (final t in [0, 100, 399, 400, 700, 999]) {
      final piece = t < 400 ? left : right;
      final local = t < 400 ? t : t - 400;
      expect(
        piece.fades.gainAt(local.toDouble(), piece.durationMs.toDouble()),
        closeTo(fades.gainAt(t.toDouble(), 1000), 1e-10),
      );
    }
    expect(
      project
          .splitClip(trackId: 't', clipId: 'c', newClipId: 'r', atMs: 100)
          .tracks
          .single
          .clips
          .length,
      1,
    );
  });

  test('fade settings round trip and old projects default to unity', () {
    const fades = ClipFadeEnvelope(
      fadeInMs: 200,
      outCurve: ClipFadeCurve.exponential,
      fadeOutMs: 300,
    );
    final restored = TimelineClipEntity.fromJson(_clip(fades: fades).toJson());
    expect(restored.fades.toJson(), fades.toJson());
    final old = _clip().toJson()..remove('fades');
    expect(TimelineClipEntity.fromJson(old).fades.gainAt(0, 1000), 1);
    final edited = _project(_clip()).setClipFades(
      trackId: 't',
      clipId: 'c',
      fades: const ClipFadeEnvelope(fadeInMs: 2000, fadeOutMs: -1),
    );
    expect(edited.tracks.single.clips.single.fades.fadeInMs, 1000);
    expect(edited.tracks.single.clips.single.fades.fadeOutMs, 0);
  });

  test('mixdown applies fade to PCM', () {
    final pcm = Float32List(48000 * 2)..fillRange(0, 48000 * 2, 0.2);
    final asset = MediaAssetEntity(
      id: 'a',
      title: 'a',
      fileName: 'a.wav',
      extensionName: 'wav',
      kind: MediaAssetKind.audioTrack,
      durationMs: 2000,
      createdAt: DateTime.utc(2026),
      sampleRate: 48000,
      pcmSamples: pcm,
    );
    final result = TimelineMixdownIsolateHelper.renderWavMixdownSync(
      project: _project(
        _clip(fades: const ClipFadeEnvelope(fadeInMs: 500, fadeOutMs: 500)),
      ),
      assetsById: {'a': asset},
      fileName: 'x.wav',
      sampleRate: 48000,
    );
    final samples = const CanonicalWavCodec().tryDecode(result.bytes)!.samples;
    final start = (0.1 * 48000).round();
    expect(samples[start].abs(), lessThan(0.01));
    expect(
      samples[start + 12000].abs(),
      greaterThan(samples[start + 1000].abs()),
    );
    expect(
      samples[start + 47000].abs(),
      lessThan(samples[start + 12000].abs()),
    );
  });
}
