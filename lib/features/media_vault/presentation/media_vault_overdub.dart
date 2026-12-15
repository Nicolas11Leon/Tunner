part of 'media_vault_viewmodel.dart';

/// Transporte de tomas con retorno calibrado.
extension MediaVaultOverdubActions on MediaVaultViewModel {
  bool get overdubAvailable => _overdubService != null;
  bool get overdubBusy => _overdubBusy;
  bool get overdubTaking => _overdubTaking;
  bool get overdubCountingIn => _overdubCountingIn;
  int get overdubCountInBars => _timeline.countInBars;

  void setOverdubCountInBars(int bars) {
    if (bars < 0 || bars > 2 || _overdubBusy || _overdubTaking) return;
    if (bars == _timeline.countInBars) return;
    _timeline = _timeline.copyWith(countInBars: bars);
    notifyListeners();
  }

  Future<void> calibrateOverdub() async {
    final service = _overdubService;
    if (service == null ||
        _overdubBusy ||
        _overdubTaking ||
        _playback.isPlaying) {
      return;
    }
    _overdubBusy = true;
    _statusMessage = 'Midiendo retorno de audio…';
    notifyListeners();
    try {
      final profile = await service.calibrate();
      _statusMessage =
          'Retorno calibrado: ${profile.delayFrames} muestras (correlación ${profile.correlation.toStringAsFixed(2)}).';
    } catch (error) {
      _statusMessage = 'No se pudo calibrar: $error';
    } finally {
      _overdubBusy = false;
      notifyListeners();
    }
  }

  Future<void> startOverdub() async {
    final service = _overdubService;
    if (service == null ||
        _overdubBusy ||
        _overdubTaking ||
        _playback.isPlaying) {
      return;
    }
    final position = playheadMs;
    final remaining = (_timeline.totalDurationMs - position).clamp(0, 300000);
    final audible = _timeline.tracks.any(
      (t) => t.clips.isNotEmpty && _timeline.isTrackAudible(t),
    );
    if (!audible || remaining == 0) {
      _statusMessage = 'Coloca el cabezal dentro de un acompañamiento audible.';
      notifyListeners();
      return;
    }
    _overdubBusy = true;
    _statusMessage = 'Preparando acompañamiento y captura…';
    notifyListeners();
    final revision = _timelineRevision;
    try {
      if (await service.currentProfile() == null) {
        throw StateError('Calibra primero la ruta de audio.');
      }
      final assets = <String, MediaAssetEntity>{
        for (final a in _repository.getAll()) a.id: a,
      };
      final signature = MediaVaultFileBackedController.mixdownSignature(
        _timeline,
        assets,
      );
      if (!_mixdownCacheBySignature.containsKey(signature)) {
        await _renderAndCacheMixdown(signature, assets);
      }
      final cached = _mixdownCacheBySignature[signature];
      if (cached == null || _isDisposed || revision != _timelineRevision) {
        throw StateError('No se pudo preparar el acompañamiento actual.');
      }
      final wav = position == 0
          ? cached.wavBytes
          : (await MediaVaultWavSlicer.decodeAndSlice(
              cached.wavBytes,
              position,
            ))?.slicedWav;
      if (wav == null || _isDisposed) {
        throw StateError('No se pudo preparar la posición.');
      }
      final prepared = await VaultCountIn.prepareAsync(
        backing: wav,
        bpm: _timeline.masterBpm,
        numerator: _timeline.meterNumerator,
        denominator: _timeline.meterDenominator,
        bars: _timeline.countInBars,
      );
      if (_isDisposed || revision != _timelineRevision) return;
      await service.startTake(prepared.wav, countIn: prepared.duration);
      if (_isDisposed) {
        await service.cancel();
        return;
      }
      _overdubPosition = position;
      _overdubRevision = revision;
      _overdubTaking = true;
      void startPlayback() {
        if (_isDisposed || !_overdubTaking) return;
        _overdubCountingIn = false;
        _playback.start(
          durationMs: () => position + remaining,
          syncAudio: (_) async {},
          loop: false,
        );
        _overdubTimer = Timer(
          Duration(milliseconds: remaining),
          () => unawaited(stopOverdub()),
        );
        _statusMessage = 'Grabando toma con compensación de retorno.';
        notifyListeners();
      }

      if (prepared.duration > Duration.zero) {
        _overdubCountingIn = true;
        _statusMessage = 'Conteo previo. Cancela para descartar la toma.';
        _overdubTimer = Timer(prepared.duration, startPlayback);
      } else {
        startPlayback();
      }
    } catch (error) {
      _statusMessage = 'No se pudo grabar: $error';
    } finally {
      _overdubBusy = false;
      notifyListeners();
    }
  }

  Future<void> stopOverdub() async {
    final service = _overdubService;
    if (service == null || !_overdubTaking || _overdubBusy) return;
    _overdubBusy = true;
    _overdubTaking = false;
    _overdubTimer?.cancel();
    final wasCountingIn = _overdubCountingIn;
    _overdubCountingIn = false;
    _playback.stop();
    notifyListeners();
    try {
      if (wasCountingIn) {
        await service.cancel();
        _statusMessage = 'Conteo cancelado.';
        return;
      }
      final remaining = (_timeline.totalDurationMs - _overdubPosition).clamp(
        0,
        300000,
      );
      final wav = await service.stopTake(maxDurationMs: remaining);
      final id = 'take_${DateTime.now().microsecondsSinceEpoch}';
      final title = 'Toma $id';
      final storage = _fileSystemRepository;
      final result = storage is IStudioWorkspaceFileStreamRepository
          ? await _ioService.importAudioStream(
              fileName: '$title.wav',
              chunks: Stream<List<int>>.value(wav),
              storageRelativePath: 'media_vault/assets/$id.wav',
              storage: storage as IStudioWorkspaceFileStreamRepository,
            )
          : await _ioService.importBytes(fileName: '$title.wav', bytes: wav);
      if (!result.success || result.importedAssets.isEmpty) {
        throw StateError(result.message);
      }
      final asset = result.importedAssets.first.copyWith(
        kind: MediaAssetKind.practiceRecording,
      );
      _repository.upsert(asset);
      if (_timelineRevision == _overdubRevision) {
        _timeline = _timeline.copyWith(
          tracks: [
            ..._timeline.tracks,
            TimelineTrackEntity(
              trackId: id,
              name: title,
              kind: TimelineTrackKind.deckB,
              clips: [
                TimelineClipEntity(
                  clipId: 'clip_$id',
                  assetId: asset.id,
                  label: title,
                  assetKind: MediaAssetKind.practiceRecording,
                  startMs: _overdubPosition,
                  durationMs: asset.durationMs,
                ),
              ],
            ),
          ],
        );
        _invalidateMixdownCache();
        _statusMessage = 'Toma alineada y añadida a una pista nueva.';
      } else {
        _statusMessage =
            'La línea de tiempo cambió. La toma se guardó en la Bóveda sin colocar.';
      }
      await persistCatalogToDisk();
    } catch (error) {
      _statusMessage = 'No se pudo guardar la toma: $error';
    } finally {
      _overdubBusy = false;
      notifyListeners();
    }
  }
}
