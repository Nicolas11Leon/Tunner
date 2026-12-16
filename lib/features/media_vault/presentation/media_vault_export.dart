part of 'media_vault_viewmodel.dart';

extension _MediaVaultExport on MediaVaultViewModel {
  Future<MediaExportResult> _exportTimeline(MediaExportFormat format) async {
    final assetsMap = <String, MediaAssetEntity>{
      for (final asset in _repository.getAll()) asset.id: asset,
    };
    if (format.isAudioMixdown &&
        MediaVaultFileBackedController.requiresFileBackedMixdownFallback(
          _timeline,
          assetsMap,
        )) {
      final result = MediaExportResult(
        bytes: Uint8List(0),
        fileName: 'mixdown.wav',
        success: false,
        message:
            'El mixdown aún no procesa activos file-backed sin materialización PCM.',
      );
      _lastExportResult = result;
      _statusMessage = result.message;
      notifyListeners();
      return result;
    }
    final service = _ioService;
    MediaExportResult result;
    if (format.isAudioMixdown && service is IProgressMediaIoService) {
      _exportProgress = 0;
      notifyListeners();
      try {
        result = await (service as IProgressMediaIoService)
            .exportTimelineWithProgress(
              project: _timeline,
              assetsById: assetsMap,
              format: format,
              onProgress: (value) {
                if (_isDisposed || _exportProgress == null) return;
                final next = value.clamp(_exportProgress!, 1.0);
                if ((next - _exportProgress!).abs() < 0.01 && next < 1) return;
                _exportProgress = next;
                notifyListeners();
              },
            );
      } finally {
        _exportProgress = null;
        if (!_isDisposed) notifyListeners();
      }
    } else {
      result = await service.exportTimeline(
        project: _timeline,
        assetsById: assetsMap,
        format: format,
      );
    }
    if (_isDisposed) return result;
    _lastExportResult = result;
    _statusMessage = result.message;
    notifyListeners();
    return result;
  }
}
