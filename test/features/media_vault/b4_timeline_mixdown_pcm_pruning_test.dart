import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/media_vault/data/timeline_mixdown_isolate_helper.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';

MediaAssetEntity _asset(String id, {Float32List? pcm, Uint8List? raw}) =>
    MediaAssetEntity(
      id: id,
      title: id,
      fileName: '$id.wav',
      extensionName: 'wav',
      kind: MediaAssetKind.audioTrack,
      durationMs: 1000,
      createdAt: DateTime.utc(2026, 11, 30),
      pcmSamples: pcm,
      rawBytes: raw,
    );

TimelineClipEntity _clip(
  String id,
  String assetId, {
  int startMs = 0,
  int durationMs = 100,
  double gain = 1.0,
}) => TimelineClipEntity(
  clipId: id,
  assetId: assetId,
  label: id,
  assetKind: MediaAssetKind.audioTrack,
  startMs: startMs,
  durationMs: durationMs,
  gain: gain,
);

Float32List _constant(int length, double value) =>
    Float32List(length)..fillRange(0, length, value);

void main() {
  const sampleRate = TimelineMixdownIsolateHelper.defaultExportSampleRate;

  group('B4: mixdown envia al Isolate solo el PCM referenciado', () {
    test(
      'collectReferencedPcm omite pistas silenciadas, activos ajenos y sin PCM',
      () {
        final project = TimelineProjectEntity(
          projectId: 'p',
          title: 'p',
          tracks: [
            TimelineTrackEntity(
              trackId: 't1',
              name: 'audible',
              kind: TimelineTrackKind.deckA,
              clips: [_clip('c1', 'a'), _clip('c2', 'sinPcm')],
            ),
            TimelineTrackEntity(
              trackId: 't2',
              name: 'muteada',
              kind: TimelineTrackKind.deckB,
              isMuted: true,
              clips: [_clip('c3', 'b')],
            ),
          ],
        );
        final assets = <String, MediaAssetEntity>{
          'a': _asset('a', pcm: _constant(100, 0.5)),
          'b': _asset('b', pcm: _constant(1000000, 0.5)),
          'z': _asset('z', raw: Uint8List(5000000)),
          'sinPcm': _asset('sinPcm'),
        };

        final pcm = TimelineMixdownIsolateHelper.collectReferencedPcm(
          project,
          assets,
        );

        expect(pcm.keys, <String>['a']);
        expect(identical(pcm['a'], assets['a']!.pcmSamples), isTrue);
      },
    );

    test('la ruta async produce bytes identicos a la ruta sincrona', () async {
      final project = TimelineProjectEntity(
        projectId: 'p',
        title: 'p',
        tracks: [
          TimelineTrackEntity(
            trackId: 't1',
            name: 'audible',
            kind: TimelineTrackKind.deckA,
            clips: [
              _clip('c1', 'a', durationMs: 20),
              _clip('c2', 'sinPcm', startMs: 500),
            ],
          ),
        ],
      );
      final assets = <String, MediaAssetEntity>{
        'a': _asset('a', pcm: _constant(882, 0.25)),
        'z': _asset('z', raw: Uint8List(1000000)),
      };

      final sync = TimelineMixdownIsolateHelper.renderWavMixdownSync(
        project: project,
        assetsById: assets,
        fileName: 'x.wav',
      );
      final async = await TimelineMixdownIsolateHelper.renderWavMixdownAsync(
        project: project,
        assetsById: assets,
        fileName: 'x.wav',
      );

      expect(async.success, isTrue);
      expect(async.bytes, orderedEquals(sync.bytes));
    });
  });

  group('B4: constantes del mixdown (DOC-PERF-2026-107, seccion 4.5)', () {
    DecodedWavAudio render(
      List<TimelineClipEntity> clips,
      Map<String, MediaAssetEntity> assets, {
      double trackVolume = 1.0,
    }) {
      final project = TimelineProjectEntity(
        projectId: 'p',
        title: 'p',
        tracks: [
          TimelineTrackEntity(
            trackId: 't',
            name: 't',
            kind: TimelineTrackKind.deckA,
            volume: trackVolume,
            clips: clips,
          ),
        ],
      );
      final result = TimelineMixdownIsolateHelper.renderWavMixdownSync(
        project: project,
        assetsById: assets,
        fileName: 'x.wav',
      );
      return CanonicalWavCodec.decode(result.bytes);
    }

    test('duracion minima 1000 ms para timelines mas cortos', () {
      final wav = render(
        [_clip('c', 'a', durationMs: 10)],
        {'a': _asset('a', pcm: _constant(10, 0.1))},
      );
      expect(
        wav.samples.length,
        TimelineMixdownIsolateHelper.minMixdownDurationMs * sampleRate ~/ 1000,
      );
    });

    test('clic de 50 ms (2205 muestras a 44.1 kHz) con pico 0.25 a 440 Hz', () {
      final wav = render([_clip('c', 'sinPcm')], {});
      final clickLen =
          (TimelineMixdownIsolateHelper.placeholderClickSeconds * sampleRate)
              .round();
      expect(clickLen, 2205);
      var peak = 0.0;
      for (var i = 0; i < clickLen; i++) {
        peak = peak < wav.samples[i].abs() ? wav.samples[i].abs() : peak;
      }
      expect(peak, lessThanOrEqualTo(0.25 + 1e-3));
      expect(peak, greaterThan(0.2));
      // Fuera de la ventana del clic no hay senal.
      expect(wav.samples[clickLen + 10].abs(), lessThan(1e-3));
    });

    test('la ganancia por clip se limita a 1.5 (+3.52 dB)', () {
      final wav = render(
        [_clip('c', 'a', durationMs: 100, gain: 10.0)],
        {'a': _asset('a', pcm: _constant(4410, 0.5))},
      );
      expect(
        wav.samples[100],
        closeTo(0.5 * TimelineMixdownIsolateHelper.maxClipGain, 1e-3),
      );
    });

    test('el recorte duro limita la mezcla a +/-1', () {
      final wav = render(
        [_clip('c1', 'a', durationMs: 100), _clip('c2', 'a', durationMs: 100)],
        {'a': _asset('a', pcm: _constant(4410, 0.9))},
      );
      for (var i = 0; i < 4410; i += 100) {
        expect(wav.samples[i].abs(), lessThanOrEqualTo(1.0));
      }
      expect(wav.samples[100], greaterThan(0.99));
    });

    test(
      'mezcla final rechaza recursos ausentes sin insertar tono de sustitucion (TF-MV01)',
      () {
        final project = TimelineProjectEntity(
          projectId: 'p_missing',
          title: 'Final Missing Test',
          tracks: [
            TimelineTrackEntity(
              trackId: 't1',
              name: 'Main',
              kind: TimelineTrackKind.deckA,
              clips: [_clip('c', 'sinPcm')],
            ),
          ],
        );
        final result = TimelineMixdownIsolateHelper.renderWavMixdownSync(
          project: project,
          assetsById: const {},
          fileName: 'final.wav',
          allowMissingAssetPlaceholder: false,
        );
        expect(result.success, isFalse);
        expect(result.bytes, isEmpty);
        expect(result.message, contains('sinPcm'));
      },
    );
  });
}
