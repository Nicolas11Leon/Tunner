import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/in_memory_media_vault_repository.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/media_asset_query.dart';
import 'package:tunner/features/media_vault/domain/media_vault_catalog_codec.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

void main() {
  final asset = MediaAssetEntity(
    id: 'a',
    title: 'Piano nocturno',
    fileName: 'piano.wav',
    extensionName: 'wav',
    kind: MediaAssetKind.audioTrack,
    durationMs: 90500,
    bpm: 120,
    camelotKey: '8A',
    tags: const ['Jazz', 'Estudio'],
    createdAt: DateTime.utc(2026),
  );

  test('combines text, type, tempo, key and inclusive duration ranges', () {
    expect(
      asset.matchesFilter(query: 'piano jazz bpm:120 key:8a dur:90..91'),
      isTrue,
    );
    expect(asset.matchesFilter(query: 'bpm:100..120 dur:90.5'), isTrue);
    expect(asset.matchesFilter(query: 'bpm:121..140'), isFalse);
    expect(asset.matchesFilter(query: 'key:8B'), isFalse);
    expect(asset.matchesFilter(query: 'dur:91..100'), isFalse);
    expect(
      asset.matchesFilter(query: 'audio', kindFilter: MediaAssetKind.stem),
      isFalse,
    );
    for (final query in ['bpm:', 'bpm:120..90', 'dur:NaN', 'dur:-1', 'key:']) {
      expect(asset.matchesFilter(query: query), isFalse, reason: query);
    }
  });

  test(
    'normalizes tags, updates the filtered catalog and round trips metadata',
    () {
      expect(MediaAssetTags.parse(' Jazz, jazz, , Estudio '), [
        'Jazz',
        'Estudio',
      ]);
      expect(() => MediaAssetTags.parse('x' * 33), throwsFormatException);
      final repo = InMemoryMediaVaultRepository(seedDefaultAssets: false)
        ..upsert(asset);
      final vm = MediaVaultViewModel(repository: repo, runInIsolate: false);
      vm.setSearchQuery('ambient bpm:120');
      expect(vm.filteredAssets, isEmpty);
      vm.updateAssetTags('a', ['Ambient', 'ambient']);
      expect(vm.filteredAssets.single.tags, ['Ambient']);
      final restored = MediaVaultCatalogCodec.decode(
        MediaVaultCatalogCodec.encode(repo.getAll()),
      );
      expect(restored.single.tags, ['Ambient']);
      expect(restored.single.matchesFilter(query: 'key:8A dur:90..91'), isTrue);
      vm.dispose();
    },
  );
}
