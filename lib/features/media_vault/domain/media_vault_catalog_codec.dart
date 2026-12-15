import 'dart:convert';
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../domain/media_asset_entity.dart';

/// Versioned catalog serialization with read compatibility for the v1 shape.
abstract final class MediaVaultCatalogCodec {
  static Uint8List encode(Iterable<MediaAssetEntity> assets) =>
      Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'version': 2,
            'assets': assets
                .map((asset) => asset.toMetadataJson(includeRawBytes: true))
                .toList(growable: false),
          }),
        ),
      );

  static List<MediaAssetEntity> decode(
    Uint8List bytes, {
    bool extractMissingPeaks = true,
  }) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) return const <MediaAssetEntity>[];
    final list = decoded['assets'];
    if (list is! List) return const <MediaAssetEntity>[];
    const codec = CanonicalWavCodec();
    final results = <MediaAssetEntity>[];
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      var entity = MediaAssetEntity.fromMetadataJson(item);
      if (entity.pcmSamples == null &&
          entity.rawBytes != null &&
          entity.extensionName.toLowerCase() == 'wav') {
        final wav = codec.tryDecode(entity.rawBytes!);
        if (wav != null) {
          entity = entity.copyWith(
            pcmSamples: Float32List.fromList(wav.samples),
            waveformPeaks: extractMissingPeaks && entity.waveformPeaks.isEmpty
                ? codec.extractPeaks(wav.samples)
                : entity.waveformPeaks,
          );
        }
      }
      results.add(entity);
    }
    return results;
  }
}
