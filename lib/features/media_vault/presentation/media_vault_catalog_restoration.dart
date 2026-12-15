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
