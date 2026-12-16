part of 'media_vault_viewmodel.dart';

extension _MediaVaultCatalogRestoration on MediaVaultViewModel {
  Future<void> _restoreCatalogFromDisk() async {
    final repo = _fileSystemRepository;
    if (repo == null) return;
    try {
      Uint8List? catalogBytes;
      try {
        catalogBytes = await repo.readFile(
          MediaVaultViewModel.catalogStorageRelativePath,
        );
      } catch (_) {
        // A missing v2 catalog is expected when upgrading a workspace.
      }
      if (catalogBytes == null || catalogBytes.isEmpty) {
        // Older workspaces used v1; read it only when v2 is absent or empty.
        catalogBytes = await repo.readFile(
          MediaVaultViewModel.legacyCatalogStorageRelativePath,
        );
      }
      if (catalogBytes.isEmpty || _isDisposed) return;
      final bytes = catalogBytes;

      final extractMissingPeaks = _waveformCache == null;
      final restored = runInIsolate
          ? await Isolate.run(
              () => MediaVaultCatalogCodec.decode(
                bytes,
                extractMissingPeaks: extractMissingPeaks,
              ),
            )
          : MediaVaultCatalogCodec.decode(
              bytes,
              extractMissingPeaks: extractMissingPeaks,
            );

      final hydrated = await _waveformCache?.restore(restored) ?? restored;
      if (_isDisposed) return;

      if (hydrated.isNotEmpty && !_isDisposed) {
        _repository.upsertAll(hydrated);
        notifyListeners();
      }
    } catch (_) {
      // Catalogo aun no creado en disco; se conservan activos semilla.
    }
  }
}

/// Catalog metadata edits use the existing persistence path.
extension MediaVaultCatalogActions on MediaVaultViewModel {
  void updateAssetTags(String assetId, List<String> tags) {
    final asset = _repository.findById(assetId);
    if (asset == null) return;
    final normalized = MediaAssetTags.parse(tags.join(','));
    _repository.upsert(asset.copyWith(tags: normalized));
    unawaited(persistCatalogToDisk());
    notifyListeners();
  }
}
