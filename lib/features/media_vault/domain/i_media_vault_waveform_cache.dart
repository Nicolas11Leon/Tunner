import 'media_asset_entity.dart';

abstract interface class IMediaVaultWaveformCache {
  Future<List<MediaAssetEntity>> restore(Iterable<MediaAssetEntity> assets);
}
