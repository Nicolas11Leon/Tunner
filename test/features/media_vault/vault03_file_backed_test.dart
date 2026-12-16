import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_channel.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/audio/domain/i_studio_file_streaming_audio_channel.dart';
import 'package:tunner/core/audio/domain/studio_audio_track_state.dart';
import 'package:tunner/core/audio/domain/studio_transport_status.dart';
import 'package:tunner/core/file_system/data/memory_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/local_disk_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_repository.dart';
import 'package:tunner/features/media_vault/domain/i_media_io_port.dart';
import 'package:tunner/features/media_vault/domain/in_memory_media_vault_repository.dart';
import 'package:tunner/features/media_vault/domain/media_asset_entity.dart';
import 'package:tunner/features/media_vault/domain/media_synergy_target.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/data/universal_media_io_service.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/native_studio_audio_engine.dart';

void main() {
  test(
    'local workspace copies stream atomically and confines target path',
    () async {
      final root = await Directory.systemTemp.createTemp('tunner-vault03-');
      addTearDown(() => root.delete(recursive: true));
      final storage = LocalDiskStudioFileSystemRepository(
        customRootPath: root.path,
      );

      await storage.saveStream(
        relativePath: 'media_vault/assets/track.wav',
        chunks: Stream<List<int>>.fromIterable(<List<int>>[
          <int>[1, 2],
          <int>[3, 4],
        ]),
      );
      final path = await storage.resolveExistingFilePath(
        'media_vault/assets/track.wav',
      );

      expect(await File(path).readAsBytes(), <int>[1, 2, 3, 4]);
      expect(
        () => storage.resolveExistingFilePath('../escape.wav'),
        throwsArgumentError,
      );
      final outside = File('${root.path}_outside.wav')
        ..writeAsBytesSync(<int>[8]);
      addTearDown(() => outside.delete());
      await Link(
        '${root.path}/media_vault/assets/escape.wav',
      ).create(outside.path);
      expect(
        () => storage.resolveExistingFilePath('media_vault/assets/escape.wav'),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test('failed stream copy leaves no partial file', () async {
    final root = await Directory.systemTemp.createTemp('vault03-partial-');
    addTearDown(() => root.delete(recursive: true));
    final storage = LocalDiskStudioFileSystemRepository(
      customRootPath: root.path,
    );

    await expectLater(
      storage.saveStream(
        relativePath: 'media_vault/assets/interrupted.wav',
        chunks: Stream<List<int>>.error(StateError('source interrupted')),
      ),
      throwsStateError,
    );

    final files = await Directory(
      '${root.path}/media_vault/assets',
    ).list().toList();
    expect(files, isEmpty);
  });

  test(
    'removeFile purges imported file instead of moving it to trash',
    () async {
      final root = await Directory.systemTemp.createTemp('vault03-remove-');
      addTearDown(() => root.delete(recursive: true));
      final storage = LocalDiskStudioFileSystemRepository(
        customRootPath: root.path,
      );
      const relativePath = 'media_vault/assets/discard.wav';
      await storage.saveStream(
        relativePath: relativePath,
        chunks: Stream<List<int>>.value(<int>[1, 2, 3]),
      );

      final filePath = await storage.resolveExistingFilePath(relativePath);
      await storage.removeFile(relativePath);

      expect(await File(filePath).exists(), isFalse);
      expect(await Directory('${root.path}/.trash').exists(), isFalse);
      await expectLater(
        storage.resolveExistingFilePath(relativePath),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test('file-backed metadata round-trips without storing audio bytes', () {
    final asset = MediaAssetEntity(
      id: 'asset_1',
      title: 'Long audio',
      fileName: 'long.wav',
      extensionName: 'wav',
      kind: MediaAssetKind.audioTrack,
      durationMs: 420000,
      createdAt: DateTime.utc(2026),
      storageRelativePath: 'media_vault/assets/asset_1.wav',
      waveformPeaks: const <double>[0.1, 0.8],
    );

    final json = asset.toMetadataJson(includeRawBytes: true);
    final restored = MediaAssetEntity.fromMetadataJson(json);

    expect(json, contains('storageRelativePath'));
    expect(json, isNot(contains('rawBytesBase64')));
    expect(restored.storageRelativePath, asset.storageRelativePath);
    expect(restored.waveformPeaks, asset.waveformPeaks);
    expect(restored.rawBytes, isNull);
    expect(restored.pcmSamples, isNull);
  });

  test('restores legacy v1 catalog when the v2 file is absent', () async {
    final storage = MemoryStudioFileSystemRepository();
    final wav = CanonicalWavCodec.encodeMono(
      List<double>.filled(16, 0.2),
      sampleRate: 48000,
    );
    final legacyAsset = MediaAssetEntity(
      id: 'legacy_asset',
      title: 'Legacy take',
      fileName: 'legacy.wav',
      extensionName: 'wav',
      kind: MediaAssetKind.audioTrack,
      durationMs: 1,
      rawBytes: wav,
      createdAt: DateTime.utc(2026),
    );
    await storage.saveFile(
      relativePath: MediaVaultViewModel.legacyCatalogStorageRelativePath,
      bytes: Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'version': 1,
            'assets': <Map<String, dynamic>>[
              legacyAsset.toMetadataJson(includeRawBytes: true),
            ],
          }),
        ),
      ),
    );
    final vm = MediaVaultViewModel(
      repository: InMemoryMediaVaultRepository(),
      fileSystemRepository: storage,
      runInIsolate: false,
    );
    await Future<void>.delayed(Duration.zero);

    final restored = vm.allAssets.singleWhere(
      (asset) => asset.id == legacyAsset.id,
    );
    expect(restored.rawBytes, wav);
    expect(restored.pcmSamples, isNotNull);
    expect(restored.storageRelativePath, isNull);
    vm.dispose();
  });

  test('native file import stores no full PCM or source bytes', () async {
    final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
    addTearDown(engine.dispose);
    if (!engine.isNativeAvailable || !engine.hasMiniaudio) {
      markTestSkipped('El asset nativo con miniaudio no está disponible.');
    }
    final directory = await Directory.systemTemp.createTemp('vault03-import-');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/source.wav');
    await source.writeAsBytes(
      CanonicalWavCodec.encodeMono(
        List<double>.filled(48000, 0.1),
        sampleRate: 48000,
      ),
    );
    final storage = LocalDiskStudioFileSystemRepository(
      customRootPath: '${directory.path}/workspace',
    );

    final result = await const UniversalMediaIoService().importAudioStream(
      fileName: 'Long take.wav',
      chunks: source.openRead(),
      storageRelativePath: 'media_vault/assets/asset_long.wav',
      storage: storage,
    );

    expect(result.success, isTrue, reason: result.message);
    final asset = result.importedAssets.single;
    expect(asset.durationMs, closeTo(1000, 20));
    expect(asset.waveformPeaks, hasLength(96));
    expect(asset.storageRelativePath, 'media_vault/assets/asset_long.wav');
    expect(asset.rawBytes, isNull);
    expect(asset.pcmSamples, isNull);
    expect(
      await File(
        await storage.resolveExistingFilePath(asset.storageRelativePath!),
      ).length(),
      greaterThan(44),
    );
  });

  test('file picker imports audio through bounded stream capability', () async {
    final storage = MemoryStudioFileSystemRepository();
    final io = _RecordingMediaIoService();
    final picker = _FakeStreamingPicker();
    final vm = MediaVaultViewModel(
      ioService: io,
      fileGateway: picker,
      fileSystemRepository: storage,
    );

    expect(await vm.pickAndImportFile(), isTrue);
    expect(io.streamImportCalls, 1);
    expect(picker.readCalls, 1);
    expect(
      vm.allAssets
          .firstWhere((asset) => asset.id == io.asset.id)
          .storageRelativePath,
      io.asset.storageRelativePath,
    );
    expect(io.asset.rawBytes, isNull);
    expect(io.asset.pcmSamples, isNull);
    await vm.persistCatalogToDisk();
    vm.dispose();

    final restored = MediaVaultViewModel(
      repository: InMemoryMediaVaultRepository(),
      fileSystemRepository: storage,
      runInIsolate: false,
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      restored.allAssets
          .firstWhere((asset) => asset.id == io.asset.id)
          .storageRelativePath,
      io.asset.storageRelativePath,
    );
    restored.dispose();
  });

  test('preview resolves workspace path and uses the audio channel', () async {
    final storage = MemoryStudioFileSystemRepository();
    await storage.saveStream(
      relativePath: 'media_vault/assets/asset_2.wav',
      chunks: Stream<List<int>>.value(<int>[1, 2, 3]),
    );
    final asset = _fileBackedAsset(
      id: 'asset_2',
      path: 'media_vault/assets/asset_2.wav',
    );
    final repository = InMemoryMediaVaultRepository()..upsert(asset);
    final engine = _RecordingAudioEngine();
    final vm = MediaVaultViewModel(
      repository: repository,
      fileSystemRepository: storage,
      audioEngine: engine,
    );

    vm.togglePreviewAsset(asset.id);
    await Future<void>.delayed(Duration.zero);

    expect(engine.channel.loadedPath, '/media_vault/assets/asset_2.wav');
    expect(engine.channel.streamLoadCalls, 1);
    expect(engine.channel.playCalls, 1);
    vm.dispose();
  });

  test(
    'missing file-backed asset reports an error and does not crash',
    () async {
      final asset = _fileBackedAsset(
        id: 'asset_missing',
        path: 'media_vault/assets/missing.wav',
      );
      final repository = InMemoryMediaVaultRepository()..upsert(asset);
      final vm = MediaVaultViewModel(
        repository: repository,
        fileSystemRepository: MemoryStudioFileSystemRepository(),
        audioEngine: _RecordingAudioEngine(),
      );

      vm.togglePreviewAsset(asset.id);
      await Future<void>.delayed(Duration.zero);

      expect(vm.statusMessage, contains('No se pudo pre-escuchar'));
      vm.dispose();
    },
  );

  test(
    'mixdown refuses implicit full PCM materialization for a file asset',
    () async {
      final asset = _fileBackedAsset(
        id: 'asset_mixdown',
        path: 'media_vault/assets/mixdown.wav',
      );
      final repository = InMemoryMediaVaultRepository()..upsert(asset);
      final vm = MediaVaultViewModel(repository: repository);
      vm.dropAssetOnTrack(
        asset: asset,
        trackId: vm.timeline.tracks.first.trackId,
        dropMs: 0,
      );

      final result = await vm.exportTimeline(MediaExportFormat.wavMixdown);

      expect(result.success, isFalse);
      expect(result.message, contains('no procesa activos file-backed'));
      vm.dispose();
    },
  );

  test(
    'native preview channel controls DSP-13A file stream lifecycle',
    () async {
      final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
      addTearDown(engine.dispose);
      if (!engine.isNativeAvailable || !engine.hasMiniaudio) {
        markTestSkipped('El asset nativo con miniaudio no está disponible.');
      }
      final directory = await Directory.systemTemp.createTemp(
        'vault03-native-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/preview.wav');
      await file.writeAsBytes(
        CanonicalWavCodec.encodeMono(
          Float32List.fromList(List<double>.filled(4800, 0.1)),
          sampleRate: 48000,
        ),
      );
      final studioEngine = NativeStudioAudioEngine(
        nativeEngine: engine,
        autoStartDuplex: false,
      );
      addTearDown(studioEngine.dispose);
      final channel = studioEngine.getChannel('media-vault-preview');
      expect(channel, isA<IStudioFileStreamingAudioChannel>());
      final streamChannel = channel as IStudioFileStreamingAudioChannel;

      await streamChannel.loadFileStreamSource(
        filePath: file.path,
        title: 'Preview',
        duration: const Duration(milliseconds: 100),
      );
      expect(engine.fileStreamState(15), NativeFileStreamState.running);
      await channel.play();
      engine.renderBlock(leftOut: Float32List(128), rightOut: Float32List(128));
      await channel.seek(const Duration(milliseconds: 40));
      expect(channel.currentPosition, const Duration(milliseconds: 40));
      await channel.pause();
      expect(channel.status, StudioTransportStatus.paused);
      await channel.stop();
      expect(engine.fileStreamState(15), NativeFileStreamState.stopped);
      await channel.play();
      expect(engine.fileStreamState(15), NativeFileStreamState.running);
    },
  );
}

MediaAssetEntity _fileBackedAsset({required String id, required String path}) =>
    MediaAssetEntity(
      id: id,
      title: 'Track',
      fileName: 'track.wav',
      extensionName: 'wav',
      kind: MediaAssetKind.audioTrack,
      durationMs: 12000,
      createdAt: DateTime.utc(2026),
      storageRelativePath: path,
    );

class _FakeStreamingPicker
    implements IPlatformFileGateway, IPlatformFileStreamingPicker {
  int readCalls = 0;

  @override
  Future<PlatformPickedFile?> pickFileForStreaming({
    List<String>? allowedExtensions,
  }) async =>
      const PlatformPickedFile(name: 'track.wav', path: '/source/track.wav');

  @override
  Stream<List<int>> openFileRead(String filePath) {
    readCalls++;
    return Stream<List<int>>.fromIterable(<List<int>>[
      <int>[1, 2],
      <int>[3, 4],
    ]);
  }

  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async => throw UnimplementedError();

  @override
  Future<String> getDocumentsDirectoryPath() async => '';

  @override
  Future<String> getTemporaryDirectoryPath() async => '';

  @override
  Future<String> saveExportedBytes(String fileName, Uint8List bytes) async =>
      '';
}

class _RecordingMediaIoService implements IMediaIoService {
  int streamImportCalls = 0;
  late MediaAssetEntity asset;

  @override
  Future<MediaImportResult> importAudioStream({
    required String fileName,
    required Stream<List<int>> chunks,
    required String storageRelativePath,
    required IStudioWorkspaceFileStreamRepository storage,
  }) async {
    streamImportCalls++;
    await storage.saveStream(relativePath: storageRelativePath, chunks: chunks);
    final id = storageRelativePath.split('/').last.split('.').first;
    asset = _fileBackedAsset(id: id, path: storageRelativePath);
    return MediaImportResult(
      success: true,
      importedAssets: <MediaAssetEntity>[asset],
      message: 'ok',
    );
  }

  @override
  Future<MediaImportResult> importBytes({
    required String fileName,
    required Uint8List bytes,
  }) async => const MediaImportResult(
    success: false,
    message: 'unexpected bytes import',
  );

  @override
  Future<MediaExportResult> exportTimeline({
    required TimelineProjectEntity project,
    required Map<String, MediaAssetEntity> assetsById,
    required MediaExportFormat format,
  }) async => MediaExportResult(
    bytes: Uint8List(0),
    fileName: 'out.wav',
    success: false,
    message: 'unsupported',
  );
}

class _RecordingAudioEngine implements IStudioAudioEngine {
  final _RecordingAudioChannel channel = _RecordingAudioChannel();

  @override
  IStudioAudioChannel getChannel(String channelId) => channel;

  @override
  Future<void> dispose() async {}

  @override
  Future<void> pauseAll() async {}

  @override
  Future<void> stopAll() async {}
}

class _RecordingAudioChannel
    implements IStudioAudioChannel, IStudioFileStreamingAudioChannel {
  String? loadedPath;
  int playCalls = 0;
  int streamLoadCalls = 0;

  @override
  String get channelId => 'media-vault-preview';
  @override
  StudioTransportStatus get status => StudioTransportStatus.stopped;
  @override
  bool get isPlaying => false;
  @override
  bool get isPaused => false;
  @override
  Duration get currentPosition => Duration.zero;
  @override
  double get volume => 0.85;
  @override
  double get playbackRate => 1;
  @override
  bool get isDisposed => false;
  @override
  Stream<StudioAudioTrackState> get stateStream => const Stream.empty();

  @override
  Future<void> loadSource({
    String? filePath,
    Uint8List? bytes,
    bool loop = false,
    String? title,
  }) async {
    loadedPath = filePath;
  }

  @override
  Future<void> loadFileStreamSource({
    required String filePath,
    bool loop = false,
    String? title,
    Duration? duration,
  }) async {
    streamLoadCalls++;
    loadedPath = filePath;
  }

  @override
  Future<void> play() async {
    playCalls++;
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setPlaybackRate(double rate) async {}
  @override
  Future<void> dispose() async {}
}
