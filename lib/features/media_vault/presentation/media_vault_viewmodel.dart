import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/file_system/domain/studio_file_system_repository.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../domain/in_memory_media_vault_repository.dart';
import '../domain/i_media_io_port.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';

/// Presentation ViewModel coordinating the Multimedia Vault catalog,
/// synchronized multi-track timeline, universal import/export, and
/// decoupled dispatch toward other Tunner tools.
class MediaVaultViewModel extends ChangeNotifier {
  static const String catalogStorageRelativePath =
      'media_vault/catalog_v1.json';

  final IMediaVaultRepository _repository;
  final IMediaIoService _ioService;
  final IPlatformFileGateway? _fileGateway;
  final StudioFileSystemRepository? _fileSystemRepository;
  final IStudioAudioEngine? _audioEngine;
  final IAudioSynthesizerService? _audioSynthesizer;
  final IStudioLogger _logger;
  final bool runInIsolate;
  void Function(MediaAssetEntity asset, MediaSynergyTarget target)?
  onDispatchToTool;

  TimelineProjectEntity _timeline;
  String _searchQuery = '';
  MediaAssetKind? _kindFilter;
  double _pixelsPerSecond = 80.0;
  final ValueNotifier<int> playheadMsNotifier = ValueNotifier<int>(0);
  bool _isPlaying = false;
  String? _previewingAssetId;
  Timer? _playTimer;
  bool _isDisposed = false;
  String _statusMessage = 'Boveda Multimedia lista (100% Offline).';
  MediaExportResult? _lastExportResult;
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
    IMediaVaultRepository? repository,
    IMediaIoService? ioService,
    IPlatformFileGateway? fileGateway,
    StudioFileSystemRepository? fileSystemRepository,
    IStudioAudioEngine? audioEngine,
    IAudioSynthesizerService? audioSynthesizer,
    TimelineProjectEntity? initialTimeline,
    IStudioLogger logger = const NoOpStudioLogger(),
    this.onDispatchToTool,
    this.runInIsolate = true,
  }) : _repository = repository ?? InMemoryMediaVaultRepository(),
       _ioService = ioService ?? const NoOpMediaIoService(),
       _fileGateway = fileGateway,
       _fileSystemRepository = fileSystemRepository,
       _audioEngine = audioEngine,
       _logger = logger,
       _audioSynthesizer = audioSynthesizer,
       _timeline = initialTimeline ?? TimelineProjectEntity.defaultWorkspace() {
    if (_fileSystemRepository != null) {
      unawaited(_restoreCatalogFromDisk());
    }
  }

  IAudioSynthesizerService? get audioSynthesizer => _audioSynthesizer;
  StudioFileSystemRepository? get fileSystemRepository => _fileSystemRepository;

  /// Abre el selector de archivos nativo de forma desacoplada e importa los bytes a la boveda.
  Future<bool> pickAndImportFile({IPlatformFileGateway? gateway}) async {
    try {
      final gw = gateway ?? _fileGateway;
      if (gw == null) return false;
      final file = await gw.pickFile(
        allowedExtensions: const <String>[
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
        ],
      );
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
  int get playheadMs => playheadMsNotifier.value;
  bool get isPlaying => _isPlaying;
  String? get previewingAssetId => _previewingAssetId;
  String get statusMessage => _statusMessage;
  MediaExportResult? get lastExportResult => _lastExportResult;

  void setSearchQuery(String value) {
    _searchQuery = value;
    notifyListeners();
  }

  void setKindFilter(MediaAssetKind? kind) {
    _kindFilter = kind;
    notifyListeners();
  }

  void setZoom(double pixelsPerSecond) {
    _pixelsPerSecond = pixelsPerSecond.clamp(30.0, 240.0);
    notifyListeners();
  }

  void setMasterBpm(double bpm) {
    _timeline = _timeline.copyWith(masterBpm: bpm.clamp(40.0, 240.0));
    notifyListeners();
  }

  void toggleSnapToBeatgrid() {
    _timeline = _timeline.copyWith(snapToBeatgrid: !_timeline.snapToBeatgrid);
    notifyListeners();
  }

  void togglePlayback() {
    if (_isPlaying) {
      _stopTimer();
      unawaited(_audioEngine?.stopAll());
    } else {
      _isPlaying = true;
      unawaited(_syncLiveAudioPlayback(fromMs: playheadMs));
      // 30 FPS playhead step (~33 ms); zero busy-waiting.
      _playTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
        final maxMs = _timeline.totalDurationMs > 0
            ? _timeline.totalDurationMs
            : 16000;
        final currentMs = playheadMs;
        final nextMs = (currentMs + 33) % maxMs;
        final looped = nextMs < currentMs;
        playheadMsNotifier.value = nextMs;
        if (looped && _isPlaying) {
          unawaited(_syncLiveAudioPlayback(fromMs: 0));
        }
      });
    }
    notifyListeners();
  }

  void stopPlayback() {
    _stopTimer();
    playheadMsNotifier.value = 0;
    unawaited(_audioEngine?.stopAll());
    notifyListeners();
  }

  /// Moves the timeline playhead immediately to [targetMs] (clamped to [0, 600000]).
  void seekPlayheadMs(int targetMs) {
    playheadMsNotifier.value = targetMs.clamp(0, 600000);
    if (_isPlaying) {
      unawaited(_restartLiveAudioAtPlayhead());
    }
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
        if (_audioSynthesizer != null) {
          unawaited(_previewAssetAudio(asset));
        }
      }
    }
    notifyListeners();
  }

  Future<void> _previewAssetAudio(MediaAssetEntity asset) async {
    if (_isDisposed || _audioSynthesizer == null) return;
    try {
      await _audioEngine?.stopAll();
      if (_isDisposed || _previewingAssetId != asset.id) return;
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
      _logger.warning(
        'MediaVaultViewModel',
        'Error en pre-escucha de activo ${asset.id}: $e',
      );
    }
  }

  void _stopTimer() {
    _playTimer?.cancel();
    _playTimer = null;
    _isPlaying = false;
  }

  Future<void> _restartLiveAudioAtPlayhead() async {
    await _audioEngine?.stopAll();
    if (_isPlaying && !_isDisposed) {
      await _syncLiveAudioPlayback(fromMs: playheadMs);
    }
  }

  void _invalidateMixdownCache() {
    _mixdownCacheBySignature.clear();
    _inFlightMixdownFuture = null;
    _inFlightMixdownSignature = null;
  }

  String _computeTimelineMixdownSignature(
    TimelineProjectEntity timeline,
    Map<String, MediaAssetEntity> assetsMap,
  ) {
    final sb = StringBuffer()
      ..write(timeline.projectId)
      ..write('|');
    for (final track in timeline.tracks) {
      final audible = timeline.isTrackAudible(track);
      sb
        ..write(track.trackId)
        ..write(':')
        ..write(audible ? '1' : '0')
        ..write(':')
        ..write(track.volume.toStringAsFixed(4))
        ..write('[');
      if (audible) {
        for (final clip in track.clips) {
          final asset = assetsMap[clip.assetId];
          sb
            ..write(clip.clipId)
            ..write('@')
            ..write(clip.assetId)
            ..write('@')
            ..write(clip.startMs)
            ..write('@')
            ..write(clip.durationMs)
            ..write('@')
            ..write(clip.trimStartMs)
            ..write('@')
            ..write(clip.trimEndMs ?? -1)
            ..write('@')
            ..write(clip.gain.toStringAsFixed(4))
            ..write('@')
            ..write(asset?.sampleRate ?? 0)
            ..write('@')
            ..write(asset?.pcmSamples?.length ?? 0)
            ..write(';');
        }
      }
      sb.write(']|');
    }
    return sb.toString();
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
    final currentSignature = _computeTimelineMixdownSignature(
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

  static Future<({Float32List samples, int sampleRate, Uint8List slicedWav})?>
  _decodeAndSliceWavInIsolate(Uint8List wavBytes, int fromMs) {
    return Isolate.run(() {
      const codec = CanonicalWavCodec();
      final decoded = codec.tryDecode(wavBytes);
      if (decoded == null || decoded.samples.isEmpty) {
        return null;
      }
      final startSample = math.min(
        decoded.samples.length - 1,
        ((fromMs / 1000.0) * decoded.sampleRate).round().clamp(
          0,
          decoded.samples.length - 1,
        ),
      );
      final f32Samples = Float32List.fromList(decoded.samples);
      final sliced = Float32List.sublistView(f32Samples, startSample);
      final slicedWav = codec.encodeMono16Bit(
        sliced,
        sampleRate: decoded.sampleRate,
      );
      return (
        samples: f32Samples,
        sampleRate: decoded.sampleRate,
        slicedWav: slicedWav,
      );
    });
  }

  static Future<Uint8List> _sliceWavInIsolate(
    Float32List samples,
    int sampleRate,
    int fromMs,
  ) {
    return Isolate.run(() {
      final startSample = math.min(
        samples.length - 1,
        ((fromMs / 1000.0) * sampleRate).round().clamp(0, samples.length - 1),
      );
      final sliced = Float32List.sublistView(samples, startSample);
      return const CanonicalWavCodec().encodeMono16Bit(
        sliced,
        sampleRate: sampleRate,
      );
    });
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
    final signature = _computeTimelineMixdownSignature(_timeline, assetsMap);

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
        !_isPlaying) {
      return;
    }

    var wavToPlay = cachedEntry.wavBytes;
    if (fromMs > 0) {
      final samples = cachedEntry.samples;
      final sampleRate = cachedEntry.sampleRate;
      if (samples == null) {
        final decodedSlice = await _decodeAndSliceWavInIsolate(
          cachedEntry.wavBytes,
          fromMs,
        );
        if (_isDisposed || !_isPlaying) {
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
        wavToPlay = await _sliceWavInIsolate(samples, sampleRate, fromMs);
      }
    }

    if (!_isDisposed &&
        _isPlaying &&
        _mixdownCacheBySignature.containsKey(signature)) {
      await _audioSynthesizer.playPcmWav(wavToPlay, volume: 0.85);
    }
  }

  Future<void> persistCatalogToDisk() async {
    final repo = _fileSystemRepository;
    if (repo == null) return;
    try {
      final assets = _repository
          .getAll()
          .map((a) => a.toMetadataJson(includeRawBytes: true))
          .toList(growable: false);

      Uint8List computePayload() {
        final payload = <String, dynamic>{'version': 1, 'assets': assets};
        return Uint8List.fromList(utf8.encode(jsonEncode(payload)));
      }

      final bytes = runInIsolate
          ? await Isolate.run(computePayload)
          : computePayload();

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

  Future<void> _restoreCatalogFromDisk() async {
    final repo = _fileSystemRepository;
    if (repo == null) return;
    try {
      final bytes = await repo.readFile(catalogStorageRelativePath);
      if (bytes.isEmpty || _isDisposed) return;

      List<Map<String, dynamic>> computeRestored() {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is! Map<String, dynamic>) return const [];
        final list = decoded['assets'];
        if (list is! List) return const [];
        const codec = CanonicalWavCodec();
        final results = <Map<String, dynamic>>[];
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            var entity = MediaAssetEntity.fromMetadataJson(item);
            if (entity.pcmSamples == null &&
                entity.rawBytes != null &&
                entity.extensionName.toLowerCase() == 'wav') {
              final wav = codec.tryDecode(entity.rawBytes!);
              if (wav != null) {
                entity = entity.copyWith(
                  pcmSamples: Float32List.fromList(wav.samples),
                  waveformPeaks: entity.waveformPeaks.isEmpty
                      ? codec.extractPeaks(wav.samples)
                      : entity.waveformPeaks,
                );
              }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return;
      final list = decoded['assets'];
      if (list is! List) return;
      const codec = CanonicalWavCodec();
      final restored = <MediaAssetEntity>[];
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          var entity = MediaAssetEntity.fromMetadataJson(item);
          if (entity.pcmSamples == null &&
              entity.rawBytes != null &&
              entity.extensionName.toLowerCase() == 'wav') {
            final wav = codec.tryDecode(entity.rawBytes!);
            if (wav != null) {
              entity = entity.copyWith(
                pcmSamples: Float32List.fromList(wav.samples),
                waveformPeaks: entity.waveformPeaks.isEmpty
                    ? codec.extractPeaks(wav.samples)
                    : entity.waveformPeaks,
              );
            }
            results.add(entity.toMetadataJson(includeRawBytes: true));
          }
        }
        return results;
      }

      final restoredJsonList = runInIsolate
          ? await Isolate.run(computeRestored)
          : computeRestored();

      if (_isDisposed) return;
      final restored = restoredJsonList
          .map((jsonMap) => MediaAssetEntity.fromMetadataJson(jsonMap))
          .toList(growable: false);

      if (restored.isNotEmpty && !_isDisposed) {
        _repository.upsertAll(restored);
        notifyListeners();
      }
    } catch (_) {
      // Catalogo aun no creado en disco; se conservan activos semilla.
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
    if (_isPlaying) {
      unawaited(_restartLiveAudioAtPlayhead());
    }
    notifyListeners();
  }

  void toggleTrackMute(String trackId) {
    _timeline = _timeline.toggleTrackMute(trackId);
    if (_isPlaying) {
      unawaited(_restartLiveAudioAtPlayhead());
    }
    notifyListeners();
  }

  void toggleTrackSolo(String trackId) {
    _timeline = _timeline.toggleTrackSolo(trackId);
    if (_isPlaying) {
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

  Future<MediaExportResult> exportTimeline(MediaExportFormat format) async {
    final assetsMap = <String, MediaAssetEntity>{
      for (final asset in _repository.getAll()) asset.id: asset,
    };
    final result = await _ioService.exportTimeline(
      project: _timeline,
      assetsById: assetsMap,
      format: format,
    );
    _lastExportResult = result;
    _statusMessage = result.message;
    notifyListeners();
    return result;
  }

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
    _previewingAssetId = null;
    _stopTimer();
    unawaited(_audioEngine?.stopAll());
    super.dispose();
  }
}
