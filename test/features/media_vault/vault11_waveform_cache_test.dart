import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/features/media_vault/data/media_vault_waveform_cache.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';

class _Storage extends NoOpStudioFileSystemRepository {
  final files = <String, Uint8List>{};
  int writes = 0;
  bool fail = false;

  @override
  Future<Uint8List> readFile(String path) async {
    if (fail) throw StateError('unavailable');
    return files[path] ?? Uint8List(0);
  }

  @override
  Future<void> saveFile({
    required String relativePath,
    required Uint8List bytes,
  }) async {
    if (fail) throw StateError('unavailable');
    writes++;
    files[relativePath] = bytes;
  }
}

MediaAssetEntity _asset({int year = 2026, double amplitude = 0.5}) =>
    MediaAssetEntity(
      id: 'asset',
      title: 'a',
      fileName: 'a.wav',
      extensionName: 'wav',
      kind: MediaAssetKind.audioTrack,
      durationMs: 1000,
      createdAt: DateTime.utc(year),
      pcmSamples: Float32List(44100)..fillRange(0, 44100, amplitude),
    );

void main() {
  test('reuses disk peaks and invalidates a changed source identity', () async {
    final storage = _Storage();
    var computations = 0;
    final cache = MediaVaultWaveformCache(
      storage,
      runInIsolate: false,
      extractPeaks: (samples) {
        computations++;
        return const CanonicalWavCodec().extractPeaks(samples);
      },
    );
    final first = (await cache.restore([_asset()])).single;
    expect(first.waveformPeaks, isNotEmpty);
    expect(storage.writes, 1);
    final hit = (await cache.restore([_asset()])).single;
    expect(hit.waveformPeaks, first.waveformPeaks);
    expect(storage.writes, 1);
    expect(computations, 1);
    final changed = (await cache.restore([
      _asset(year: 2025, amplitude: 0.1),
    ])).single;
    expect(changed.waveformPeaks, isNot(first.waveformPeaks));
    expect(storage.writes, 2);
    expect(computations, 2);
  });

  test('default extraction runs in a background isolate', () async {
    final cache = MediaVaultWaveformCache(_Storage());
    expect((await cache.restore([_asset()])).single.waveformPeaks, isNotEmpty);
  });

  test('recovers from corrupt entries and storage failures', () async {
    final storage = _Storage();
    final cache = MediaVaultWaveformCache(storage, runInIsolate: false);
    await cache.restore([_asset()]);
    storage.files.updateAll((_, _) => Uint8List.fromList([0xff]));
    expect((await cache.restore([_asset()])).single.waveformPeaks, isNotEmpty);
    expect(storage.writes, 2);
    storage.fail = true;
    expect((await cache.restore([_asset()])).single.waveformPeaks, isNotEmpty);
  });
}
