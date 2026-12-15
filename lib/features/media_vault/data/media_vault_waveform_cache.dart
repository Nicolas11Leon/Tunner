import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../domain/media_asset_entity.dart';
import '../domain/i_media_vault_waveform_cache.dart';

List<double> _extractWaveformPeaks(List<double> samples) =>
    const CanonicalWavCodec().extractPeaks(samples);

Future<List<double>> _extractInIsolate(
  List<double> pcm,
  List<double> Function(List<double>) extract,
) => Isolate.run(() => extract(pcm));

/// Disk cache for legacy catalog entries that do not contain waveform peaks.
class MediaVaultWaveformCache implements IMediaVaultWaveformCache {
  static const int version = 1;
  final StudioFileSystemRepository storage;
  final bool runInIsolate;
  final List<double> Function(List<double>) extractPeaks;

  const MediaVaultWaveformCache(
    this.storage, {
    this.runInIsolate = true,
    this.extractPeaks = _extractWaveformPeaks,
  });

  String _path(MediaAssetEntity asset) {
    final id = base64Url.encode(utf8.encode(asset.id)).replaceAll('=', '');
    return 'media_vault/waveforms/v$version/$id.json';
  }

  Map<String, Object?> _identity(MediaAssetEntity asset) => {
    'version': version,
    'id': asset.id,
    'createdAt': asset.createdAt.toUtc().toIso8601String(),
    'durationMs': asset.durationMs,
    'sampleRate': asset.sampleRate,
    'sourcePath': asset.storageRelativePath,
    'rawLength': asset.rawBytes?.length,
    'sampleCount': asset.pcmSamples?.length,
  };

  @override
  Future<List<MediaAssetEntity>> restore(
    Iterable<MediaAssetEntity> assets,
  ) async {
    final result = <MediaAssetEntity>[];
    for (final asset in assets) {
      if (asset.waveformPeaks.isNotEmpty ||
          asset.pcmSamples == null ||
          asset.pcmSamples!.isEmpty) {
        result.add(asset);
        continue;
      }
      final identity = _identity(asset);
      List<double>? peaks;
      try {
        final bytes = await storage.readFile(_path(asset));
        final entry = jsonDecode(utf8.decode(bytes));
        if (entry is Map<String, dynamic> &&
            jsonEncode(entry['identity']) == jsonEncode(identity) &&
            entry['peaks'] is List) {
          final values = entry['peaks'] as List;
          if (values.isNotEmpty &&
              values.every((v) => v is num && v.isFinite && v >= 0 && v <= 1)) {
            peaks = values
                .map((v) => (v as num).toDouble())
                .toList(growable: false);
          }
        }
      } catch (_) {
        // A missing or damaged cache entry can be rebuilt from PCM.
      }
      if (peaks == null) {
        final pcm = asset.pcmSamples!;
        peaks = runInIsolate
            ? await _extractInIsolate(pcm, extractPeaks)
            : extractPeaks(pcm);
        try {
          final bytes = Uint8List.fromList(
            utf8.encode(jsonEncode({'identity': identity, 'peaks': peaks})),
          );
          await storage.saveFile(relativePath: _path(asset), bytes: bytes);
        } catch (_) {
          // The catalog remains usable when the cache cannot be written.
        }
      }
      result.add(asset.copyWith(waveformPeaks: peaks));
    }
    return result;
  }
}
