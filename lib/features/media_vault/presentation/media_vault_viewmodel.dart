import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../domain/i_media_vault_session_recovery.dart';
import '../domain/i_vault_overdub_service.dart';
import '../domain/in_memory_media_vault_repository.dart';
import '../domain/i_media_io_port.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import '../domain/media_vault_catalog_codec.dart';
import '../domain/i_media_vault_waveform_cache.dart';
import 'media_vault_playback_controller.dart';
import 'media_vault_file_backed_controller.dart';
import 'media_vault_wav_slicer.dart';

part 'media_vault_clip_editing.dart';
part 'media_vault_catalog_restoration.dart';
part 'media_vault_export.dart';
part 'media_vault_session_binding.dart';
part 'media_vault_overdub.dart';

/// Presentation ViewModel coordinating the Multimedia Vault catalog,
/// synchronized multi-track timeline, universal import/export, and
/// decoupled dispatch toward other Tunner tools.
class MediaVaultViewModel extends ChangeNotifier {
  static const String catalogStorageRelativePath =
      'media_vault/catalog_v2.json';
  static const String legacyCatalogStorageRelativePath =
      'media_vault/catalog_v1.json';

  final IVaultOverdubService? _overdubService;
  bool _overdubBusy = false;
  bool _overdubTaking = false;
  Timer? _overdubTimer;
  int _overdubPosition = 0;
  int _overdubRevision = 0;
  final IMediaVaultRepository _repository;
  final IMediaIoService _ioService;
  final IPlatformFileGateway? _fileGateway;
  final StudioFileSystemRepository? _fileSystemRepository;
  final IStudioAudioEngine? _audioEngine;
  final IAudioSynthesizerService? _audioSynthesizer;
  final IStudioLogger _logger;
  final bool runInIsolate;
  final IMediaVaultWaveformCache? _waveformCache;
  void Function(MediaAssetEntity asset, MediaSynergyTarget target)?
  onDispatchToTool;

  TimelineProjectEntity _timelineState;
  final IMediaVaultSessionRecovery? _sessionRecovery;
  int _timelineRevision = 0;
  TimelineProjectEntity get _timeline => _timelineState;
  set _timeline(TimelineProjectEntity value) {
    _timelineState = value;
    _timelineRevision++;
    _sessionRecovery?.schedule(value);
  }

  String _searchQuery = '';
  MediaAssetKind? _kindFilter;
  double _pixelsPerSecond = 80.0;
  double _trackHeight = 76.0;
  final MediaVaultPlaybackController _playback = MediaVaultPlaybackController();
  String? _previewingAssetId;
  bool _isDisposed = false;
  String _statusMessage = 'Boveda Multimedia lista (100% Offline).';
  MediaExportResult? _lastExportResult;
  double? _exportProgress;
  int _clipSequence = 0;
  final Map<
    String,
    ({Uint8List wavBytes, Float32List? samples, int sampleRate})
  >
  _mixdownCacheBySignature =
      <String, ({Uint8List wavBytes, Float32List? samples, int sampleRate})>{};
  Future<void>? _inFlightMixdownFuture;
  String? _inFlightMixdownSignature;

  MediaVaultViewModel({
    IVaultOverdubService? overdubService,
    IMediaVaultRepository? repository,
    IMediaIoService? ioService,
    IPlatformFileGateway? fileGateway,
    StudioFileSystemRepository? fileSystemRepository,
    IMediaVaultWaveformCache? waveformCache,
    IMediaVaultSessionRecovery? sessionRecovery,
    IStudioAudioEngine? audioEngine,
    IAudioSynthesizerService? audioSynthesizer,
    TimelineProjectEntity? initialTimeline,
    IStudioLogger logger = const NoOpStudioLogger(),
    this.onDispatchToTool,
    this.runInIsolate = true,
  }) : _overdubService = overdubService,
       _repository = repository ?? InMemoryMediaVaultRepository(),
       _ioService = ioService ?? const NoOpMediaIoService(),
       _fileGateway = fileGateway,
       _fileSystemRepository = fileSystemRepository,
       _waveformCache = waveformCache,
       _audioEngine = audioEngine,
       _logger = logger,
       _audioSynthesizer = audioSynthesizer,
       _sessionRecovery = sessionRecovery,
       _timelineState =
           initialTimeline ?? TimelineProjectEntity.defaultWorkspace() {
    if (_fileSystemRepository != null) {
      unawaited(_restoreCatalogFromDisk());
      if (initialTimeline == null) unawaited(_restoreSession());
    }
  }

  IAudioSynthesizerService? get audioSynthesizer => _audioSynthesizer;
  ValueNotifier<int> get playheadMsNotifier => _playback.playheadNotifier;
  StudioFileSystemRepository? get fileSystemRepository => _fileSystemRepository;

  /// Abre el selector de archivos nativo de forma desacoplada e importa los bytes a la boveda.
  Future<bool> pickAndImportFile({IPlatformFileGateway? gateway}) async {
    try {
      final gw = gateway ?? _fileGateway;
      if (gw == null) return false;
      const allowedExtensions = <String>[
        'mp3',
        'wav',
        'flac',
        'ogg',
        'm4a',
        'aac',
        'opus',
        'mid',
        'midi',
        'musicxml',
        'xml',
        'mxl',
        'abc',
        'pdf',
        'json',
      ];
      PlatformPickedFile? file;
      if (gw is IPlatformFileStreamingPicker) {
        final picker = gw as IPlatformFileStreamingPicker;
        file = await picker.pickFileForStreaming(
          allowedExtensions: allowedExtensions,
        );
        if (file?.path != null && file!.path!.isNotEmpty) {
          final result =
              await MediaVaultFileBackedController.importAudioSelection(
                file: file,
                picker: picker,
                repository: _fileSystemRepository,
                ioService: _ioService,
              );
          if (result != null) {
            return _acceptImportResult(result);
          }
          if (gw is IStudioFileBytesReader) {
            final reader = gw as IStudioFileBytesReader;
            final bytes = await reader.readFileBytes(file.path!);
            if (bytes != null) {
              final result = await importExternalBytes(
                fileName: file.name,
                bytes: bytes,
              );
              return result.success;
            }
          }
        }
        return false;
      }
      file = await gw.pickFile(allowedExtensions: allowedExtensions);
      if (file == null || file.bytes == null) {
        return false;
      }
      final result = await importExternalBytes(
        fileName: file.name,
        bytes: file.bytes!,
      );
      return result.success;
    } catch (e) {
      _logger.warning(
        'MediaVaultViewModel',
        'Error en seleccion de archivo: $e',
      );
      return false;
    }
  }

  bool _acceptImportResult(MediaImportResult result) {
    if (result.success) {
      _repository.upsertAll(result.importedAssets);
      if (result.restoredTimeline != null) {
        _timeline = result.restoredTimeline!;
      }
      _invalidateMixdownCache();
      unawaited(persistCatalogToDisk());
    }
    _statusMessage = result.message;
    notifyListeners();
    return result.success;
  }

  /// Exporta el timeline y lo persiste en disco sin dependencias directas de I/O en la UI.
  Future<String?> exportTimelineToDisk(
    MediaExportFormat format, {
    IPlatformFileGateway? gateway,
    StudioFileSystemRepository? repository,
  }) async {
    final result = await exportTimeline(format);
    if (!result.success) return null;
    try {
      final repo = repository ?? _fileSystemRepository;
      if (repo == null) return null;
      final cleanFileName = result.fileName
          .replaceAll('\\', '/')
          .split('/')
          .where(
            (segment) =>
                segment.isNotEmpty && segment != '..' && segment != '.',
          )
          .join('_');
      final relativePath =
          'exports/${cleanFileName.isEmpty ? 'export.bin' : cleanFileName}';
      await repo.saveFile(relativePath: relativePath, bytes: result.bytes);
      return relativePath;
    } catch (e) {
      _logger.warning(
        'MediaVaultViewModel',
        'Error guardando exportacion en disco: $e',
      );
      return null;
    }
  }

  List<MediaAssetEntity> get allAssets => _repository.getAll();

  List<MediaAssetEntity> get filteredAssets => _repository
      .getAll()
      .where(
        (asset) =>
            asset.matchesFilter(query: _searchQuery, kindFilter: _kindFilter),
      )
      .toList(growable: false);

  TimelineProjectEntity get timeline => _timeline;
  String get searchQuery => _searchQuery;
  MediaAssetKind? get kindFilter => _kindFilter;
  double get pixelsPerSecond => _pixelsPerSecond;
  double get trackHeight => _trackHeight;
  int get playheadMs => _playback.playheadMs;
  bool get isPlaying => _playback.isPlaying;
  String? get previewingAssetId => _previewingAssetId;
  String get statusMessage => _statusMessage;
  MediaExportResult? get lastExportResult => _lastExportResult;
  double? get exportProgress => _exportProgress;

  /// Pauses UI-only playhead emissions without interrupting timeline playback.
  void setUiTelemetryVisible(bool visible) =>
      _playback.setUiTelemetryVisible(visible);

  void setSearchQuery(String value) {
    _searchQuery = value;
    notifyListeners();
  }

  void setKindFilter(MediaAssetKind? kind) {
    _kindFilter = kind;
    notifyListeners();
  }

  /// Changes only the visual height; clip times remain unchanged.
  void setTrackHeight(double height) {
    if (!height.isFinite) return;
    final next = height.clamp(56.0, 160.0);
    if (_trackHeight == next) return;
    _trackHeight = next;
    notifyListeners();
  }

  void setZoom(double pixelsPerSecond) {
    if (!pixelsPerSecond.isFinite) return;
    _pixelsPerSecond = pixelsPerSecond.clamp(30.0, 240.0);
    notifyListeners();
  }

  void setMasterBpm(double bpm) {
    _timeline = _timeline.copyWith(masterBpm: bpm.clamp(40.0, 240.0));
    notifyListeners();
  }

  void setTimelineGridMode(TimelineGridMode mode) {
    _timeline = _timeline.copyWith(gridMode: mode);
    notifyListeners();
  }

  void setTimelineMeter(int numerator, int denominator) {
    if (numerator < 1 ||
        numerator > 32 ||
        denominator < 1 ||
        denominator > 32 ||
        (denominator & (denominator - 1)) != 0) {
      return;
    }
    _timeline = _timeline.copyWith(
      meterNumerator: numerator,
      meterDenominator: denominator,
    );
    notifyListeners();
  }

  void toggleSnapToBeatgrid() {
    _timeline = _timeline.copyWith(snapToBeatgrid: !_timeline.snapToBeatgrid);
    notifyListeners();
  }

  void togglePlayback() {
    if (_overdubBusy || _overdubTaking) return;
    if (_playback.isPlaying) {
      _playback.stop();
      unawaited(_audioEngine?.stopAll());
    } else {
      _playback.start(
        durationMs: () => _timeline.totalDurationMs,
        syncAudio: (fromMs) => _syncLiveAudioPlayback(fromMs: fromMs),
      );
    }
    notifyListeners();
  }

  void stopPlayback() {
    if (_overdubBusy || _overdubTaking) return;
    _playback.stop();
    _playback.reset();
    unawaited(_audioEngine?.stopAll());
    notifyListeners();
  }

  /// Moves the timeline playhead immediately to [targetMs] (clamped to [0, 600000]).
  void seekPlayheadMs(int targetMs) {
    if (_overdubBusy || _overdubTaking) return;
    _playback.seek(targetMs, restartAudio: _restartLiveAudioAtPlayhead);
    notifyListeners();
  }

  /// Toggles inline audio preview for the vault asset identified by [assetId].
  void togglePreviewAsset(String assetId) {
    if (_previewingAssetId == assetId) {
      _previewingAssetId = null;
      unawaited(_audioEngine?.stopAll());
      _statusMessage = 'Pre-escucha detenida.';
    } else {
      _previewingAssetId = assetId;
      final asset = _repository.getAll().cast<MediaAssetEntity?>().firstWhere(
        (a) => a?.id == assetId,
        orElse: () => null,
      );
      if (asset != null) {
        _statusMessage = 'Pre-escuchando "${asset.title}".';
        if (_audioEngine != null || _audioSynthesizer != null) {
          unawaited(_previewAssetAudio(asset));
        }
      }
    }
    notifyListeners();
  }

  Future<void> _previewAssetAudio(MediaAssetEntity asset) async {
    if (_isDisposed) return;
    try {
      await _audioEngine?.stopAll();
      if (_isDisposed || _previewingAssetId != asset.id) return;
      if (asset.storageRelativePath != null) {
        await MediaVaultFileBackedController.playPreview(
          asset: asset,
          repository: _fileSystemRepository,
          audioEngine: _audioEngine,
          canPlay: () => !_isDisposed && _previewingAssetId == asset.id,
        );
        return;
      }
      if (_audioSynthesizer == null) return;
      Uint8List? wavBytes;
      if (asset.rawBytes != null &&
          asset.extensionName.toLowerCase() == 'wav') {
        wavBytes = asset.rawBytes;
      } else if (asset.pcmSamples != null && asset.pcmSamples!.isNotEmpty) {
        const codec = CanonicalWavCodec();
        wavBytes = codec.encodeMono16Bit(
          asset.pcmSamples!,
          sampleRate: asset.sampleRate > 0 ? asset.sampleRate : 44100,
        );
      }
      if (wavBytes != null &&
          wavBytes.isNotEmpty &&
          !_isDisposed &&
          _previewingAssetId == asset.id) {
        await _audioSynthesizer.playPcmWav(wavBytes, volume: 0.85);
      }
    } catch (e) {
      _statusMessage = 'No se pudo pre-escuchar "${asset.title}": $e';
      notifyListeners();
      _logger.warning(
        'MediaVaultViewModel',
        'Error en pre-escucha de activo ${asset.id}: $e',
      );
    }
  }

  Future<void> _restartLiveAudioAtPlayhead() async {
    await _audioEngine?.stopAll();
    if (_playback.isPlaying && !_isDisposed) {
      await _syncLiveAudioPlayback(fromMs: playheadMs);
    }
  }

  void _invalidateMixdownCache() {
    _mixdownCacheBySignature.clear();
    _inFlightMixdownFuture = null;
    _inFlightMixdownSignature = null;
  }

  Future<void> _renderAndCacheMixdown(
    String signature,
    Map<String, MediaAssetEntity> assetsMap,
  ) async {
    final result = await _ioService.exportTimeline(
      project: _timeline,
      assetsById: assetsMap,
      format: MediaExportFormat.wavMixdown,
    );
    if (!result.success || result.bytes.isEmpty || _isDisposed) {
      return;
    }
    final currentAssetsMap = <String, MediaAssetEntity>{
      for (final asset in _repository.getAll()) asset.id: asset,
    };
    final currentSignature = MediaVaultFileBackedController.mixdownSignature(
      _timeline,
      currentAssetsMap,
    );
    if (currentSignature != signature) {
      return;
    }
    if (_mixdownCacheBySignature.length >= 4) {
      _mixdownCacheBySignature.remove(_mixdownCacheBySignature.keys.first);
    }
    _mixdownCacheBySignature[signature] = (
      wavBytes: result.bytes,
      samples: null,
      sampleRate: 44100,
    );
  }

  Future<void> _syncLiveAudioPlayback({int fromMs = 0}) async {
    if (_isDisposed || _audioSynthesizer == null) return;
    final hasAudibleTrack = _timeline.tracks.any(
      (t) => t.clips.isNotEmpty && _timeline.isTrackAudible(t),
    );
    if (!hasAudibleTrack) {
      await _audioEngine?.stopAll();
      return;
    }

    final assetsMap = <String, MediaAssetEntity>{
      for (final asset in _repository.getAll()) asset.id: asset,
    };
    final signature = MediaVaultFileBackedController.mixdownSignature(
      _timeline,
      assetsMap,
    );

    if (!_mixdownCacheBySignature.containsKey(signature)) {
      if (_inFlightMixdownSignature == signature &&
          _inFlightMixdownFuture != null) {
        await _inFlightMixdownFuture;
      } else {
        _inFlightMixdownSignature = signature;
        final future = _renderAndCacheMixdown(signature, assetsMap);
        _inFlightMixdownFuture = future;
        try {
          await future;
        } finally {
          if (_inFlightMixdownFuture == future) {
            _inFlightMixdownFuture = null;
            _inFlightMixdownSignature = null;
          }
        }
      }
    }

    final cachedEntry = _mixdownCacheBySignature[signature];
    if (cachedEntry == null ||
        cachedEntry.wavBytes.isEmpty ||
        _isDisposed ||
        !_playback.isPlaying) {
      return;
    }

    var wavToPlay = cachedEntry.wavBytes;
    if (fromMs > 0) {
      final samples = cachedEntry.samples;
      final sampleRate = cachedEntry.sampleRate;
      if (samples == null) {
        final decodedSlice = await MediaVaultWavSlicer.decodeAndSlice(
          cachedEntry.wavBytes,
          fromMs,
        );
        if (_isDisposed || !_playback.isPlaying) {
          return;
        }
        if (decodedSlice != null) {
          if (_mixdownCacheBySignature.containsKey(signature)) {
            _mixdownCacheBySignature[signature] = (
              wavBytes: cachedEntry.wavBytes,
              samples: decodedSlice.samples,
              sampleRate: decodedSlice.sampleRate,
            );
          }
          wavToPlay = decodedSlice.slicedWav;
        }
      } else if (samples.isNotEmpty) {
        wavToPlay = await MediaVaultWavSlicer.slice(
          samples,
          sampleRate,
          fromMs,
        );
      }
    }

    if (!_isDisposed &&
        _playback.isPlaying &&
        _mixdownCacheBySignature.containsKey(signature)) {
      await _audioSynthesizer.playPcmWav(wavToPlay, volume: 0.85);
    }
  }

  Future<void> persistCatalogToDisk() async {
    final repo = _fileSystemRepository;
    if (repo == null) return;
    try {
      final assets = _repository.getAll();
      final bytes = runInIsolate
          ? await Isolate.run(() => MediaVaultCatalogCodec.encode(assets))
          : MediaVaultCatalogCodec.encode(assets);

      await repo.saveFile(
        relativePath: catalogStorageRelativePath,
        bytes: bytes,
      );
    } catch (e) {
      _logger.warning(
        'MediaVaultViewModel',
        'Error persistiendo catalogo en disco: $e',
      );
    }
  }

  void registerAsset(MediaAssetEntity asset) {
    _repository.upsert(asset);
    _invalidateMixdownCache();
    _statusMessage = 'Activo "${asset.title}" guardado en la Boveda.';
    unawaited(persistCatalogToDisk());
    notifyListeners();
  }

  void removeAsset(String assetId) {
    if (_previewingAssetId == assetId) {
      _previewingAssetId = null;
      unawaited(_audioEngine?.stopAll());
    }
    _repository.remove(assetId);
    _invalidateMixdownCache();
    unawaited(persistCatalogToDisk());
    notifyListeners();
  }

  void dropAssetOnTrack({
    required MediaAssetEntity asset,
    required String trackId,
    int? dropMs,
  }) {
    _clipSequence++;
    final targetMs = dropMs ?? playheadMs;
    _timeline = _timeline.placeAssetOnTrack(
      asset: asset,
      trackId: trackId,
      rawStartMs: targetMs,
      clipId: 'clip_${_clipSequence}_${asset.id}',
    );
    _invalidateMixdownCache();
    _statusMessage = 'Clip "${asset.title}" anadido a la linea de tiempo.';
    notifyListeners();
  }

  void moveClip({
    required String trackId,
    required String clipId,
    required int newStartMs,
  }) {
    _timeline = _timeline.moveClip(
      trackId: trackId,
      clipId: clipId,
      rawStartMs: newStartMs,
    );
    _invalidateMixdownCache();
    notifyListeners();
  }

  void removeClip({required String trackId, required String clipId}) {
    _timeline = _timeline.removeClip(trackId: trackId, clipId: clipId);
    _invalidateMixdownCache();
    notifyListeners();
  }

  void trimClip({
    required String trackId,
    required String clipId,
    required int trimStartMs,
    int? trimEndMs,
  }) {
    _timeline = _timeline.trimClip(
      trackId: trackId,
      clipId: clipId,
      trimStartMs: trimStartMs,
      trimEndMs: trimEndMs,
    );
    _invalidateMixdownCache();
    if (_playback.isPlaying) {
      unawaited(_restartLiveAudioAtPlayhead());
    }
    notifyListeners();
  }

  void toggleTrackMute(String trackId) {
    _timeline = _timeline.toggleTrackMute(trackId);
    if (_playback.isPlaying) {
      unawaited(_restartLiveAudioAtPlayhead());
    }
    notifyListeners();
  }

  void toggleTrackSolo(String trackId) {
    _timeline = _timeline.toggleTrackSolo(trackId);
    if (_playback.isPlaying) {
      unawaited(_restartLiveAudioAtPlayhead());
    }
    notifyListeners();
  }

  Future<MediaImportResult> importExternalBytes({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final result = await _ioService.importBytes(
      fileName: fileName,
      bytes: bytes,
    );
    if (result.success) {
      _repository.upsertAll(result.importedAssets);
      if (result.restoredTimeline != null) {
        _timeline = result.restoredTimeline!;
      }
      _invalidateMixdownCache();
      unawaited(persistCatalogToDisk());
    }
    _statusMessage = result.message;
    notifyListeners();
    return result;
  }

  Future<MediaExportResult> exportTimeline(MediaExportFormat format) =>
      _exportTimeline(format);

  void dispatchAssetToTool(MediaAssetEntity asset, MediaSynergyTarget target) {
    onDispatchToTool?.call(asset, target);
    _statusMessage = '"${asset.title}" sincronizado con ${target.displayName}.';
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _overdubTimer?.cancel();
    unawaited(_overdubService?.cancel());
    unawaited(_sessionRecovery?.close());
    _previewingAssetId = null;
    _playback.stop();
    unawaited(_audioEngine?.stopAll());
    super.dispose();
  }
}
