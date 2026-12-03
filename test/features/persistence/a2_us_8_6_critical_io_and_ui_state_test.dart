import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tunner/core/file_system/data/local_disk_studio_file_system_repository.dart';
import 'package:tunner/core/audio/infrastructure/ffmpeg_audio_transcoder_service.dart';
import 'package:tunner/features/audio_synthesizer/data/stem_export_persistence_service.dart';
import 'package:tunner/features/audio_synthesizer/domain/stem_export_entity.dart';
import 'package:tunner/features/persistence/data/atomic_json_file_persistence_service.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';
import 'package:tunner/features/vocal_autotune/data/local_vocal_take_file_gateway.dart';

import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/presentation/concert_pitch_selector_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_practice_recorder_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_audio_playback_service.dart';
import 'package:tunner/features/persistence/domain/i_local_persistence_service.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _FakeMetronomeService implements IMetronomeService {
  @override
  void Function(int)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

class _FakeRecorderService implements IPracticeRecorderService {
  @override
  Stream<double> get amplitudeStream => const Stream.empty();
  @override
  bool get isRecording => false;
  @override
  Future<void> startRecording({required String destinationPath}) async {}
  @override
  Future<void> pauseRecording() async {}
  @override
  Future<void> resumeRecording() async {}
  @override
  Future<String?> stopRecording() async => null;
  @override
  void dispose() {}
}

class _FakePlaybackService implements IAudioPlaybackService {
  @override
  Stream<Duration> get onPositionChanged => const Stream.empty();
  @override
  Stream<Duration> get onDurationChanged => const Stream.empty();
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();
  @override
  bool get isPlaying => false;
  @override
  Future<void> play(String filePath) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setPlaybackRate(double rate) async {}
  @override
  void dispose() {}
}

class _FakePersistenceService implements ILocalPersistenceService {
  AppUserSettingsEntity _settings = AppUserSettingsEntity.defaultSettings;

  @override
  Future<AppUserSettingsEntity> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppUserSettingsEntity settings) async {
    _settings = settings;
  }

  @override
  Future<void> clearSettings() async {
    _settings = AppUserSettingsEntity.defaultSettings;
  }
}

void main() {
  group('A2-US-8.6: Critical I/O and UI State Assertion Tests', () {
    test(
      'TEST-02: AtomicJsonFilePersistenceService round-trip and corruption quarantine',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_io_atomic_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final service = AtomicJsonFilePersistenceService(
          directory: tempDir,
          fileName: 'settings.json',
        );

        // 1. Initial load returns default
        var settings = await service.loadSettings();
        expect(settings.referencePitch, 440.0);

        // 2. Save settings and reload (round-trip)
        final modified = AppUserSettingsEntity.defaultSettings.copyWith(
          referencePitch: 443.5,
        );
        await service.saveSettings(modified);

        final reloaded = await service.loadSettings();
        expect(reloaded.referencePitch, 443.5);

        // 3. Corrupt file content -> triggers quarantine and returns defaults
        final file = File('${tempDir.path}/settings.json');
        await file.writeAsString('{ invalid json syntax ...');

        final rescued = await service.loadSettings();
        expect(rescued.referencePitch, 440.0);

        // Verify quarantine file exists
        final entities = tempDir.listSync();
        final corruptFiles = entities.where(
          (e) => e.path.contains('.corrupt-'),
        );
        expect(corruptFiles.isNotEmpty, isTrue);
      },
    );

    test(
      'TEST-02: LocalDiskStudioFileSystemRepository disk CRUD and folder operations',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('tunner_io_fs_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final repo = LocalDiskStudioFileSystemRepository(
          customRootPath: tempDir.path,
        );

        // Load root (seeds default structure)
        final root = await repo.loadRootWorkspace();
        expect(root.isFolder, isTrue);
        expect(root.name, 'PROYECTO TUNNER');

        // Create folder & save file
        await repo.createFolder('/CustomTakes');
        final testBytes = Uint8List.fromList([10, 20, 30, 40, 50]);
        await repo.saveFile(
          relativePath: '/CustomTakes/take_01.wav',
          bytes: testBytes,
        );

        final readBytes = await repo.readFile('/CustomTakes/take_01.wav');
        expect(readBytes, equals(testBytes));

        // Move file
        await repo.createFolder('/ArchivedTakes');
        await repo.movePath(
          oldRelativePath: '/CustomTakes/take_01.wav',
          newRelativePath: '/ArchivedTakes/take_01_archived.wav',
        );

        final movedBytes = await repo.readFile(
          '/ArchivedTakes/take_01_archived.wav',
        );
        expect(movedBytes, equals(testBytes));

        // Delete file
        await repo.deletePath('/ArchivedTakes/take_01_archived.wav');
        expect(
          () => repo.readFile('/ArchivedTakes/take_01_archived.wav'),
          throwsException,
        );
      },
    );

    test(
      'TEST-02: StemExportPersistenceService and LocalVocalTakeFileGateway save/read',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_io_stems_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final stemService = StemExportPersistenceService(
          documentsPathProvider: () async => tempDir.path,
        );

        final bundle = ExportBundleResult(
          createdAt: DateTime.now(),
          files: [
            ExportedStemFile(
              fileName: 'vocal.wav',
              bytes: Uint8List.fromList([1, 2, 3]),
              mimeType: 'audio/wav',
              duration: const Duration(seconds: 1),
              description: 'Vocal',
            ),
            ExportedStemFile(
              fileName: 'synth.wav',
              bytes: Uint8List.fromList([4, 5, 6]),
              mimeType: 'audio/wav',
              duration: const Duration(seconds: 1),
              description: 'Synth',
            ),
          ],
        );

        final savedPaths = await stemService.saveExportBundle(
          bundle,
          customSubfolder: 'session_a',
        );
        expect(savedPaths.length, 2);
        expect(File(savedPaths.first).existsSync(), isTrue);

        // LocalVocalTakeFileGateway
        final gateway = const LocalVocalTakeFileGateway();
        final originalPath = savedPaths.first;
        final autoTunedPath = await gateway.saveAutoTunedWavBytes(
          originalFilePath: originalPath,
          takeId: 'take_01',
          bytes: Uint8List.fromList([9, 9, 9]),
        );

        expect(autoTunedPath, isNotNull);
        expect(File(autoTunedPath!).existsSync(), isTrue);

        final readTake = await gateway.readTakeBytes(autoTunedPath);
        expect(readTake, equals(Uint8List.fromList([9, 9, 9])));
      },
    );

    test(
      'TEST-02: FfmpegAudioTranscoderService handles empty input and missing binary gracefully',
      () async {
        const transcoder = FfmpegAudioTranscoderService(
          ffmpegExecutable: 'non_existent_ffmpeg_bin_12345',
        );

        final resEmpty = await transcoder.transcodeToWav16BitPcm(
          Uint8List(0),
          fileExtension: '.mp3',
        );
        expect(resEmpty, isNull);

        final resMissing = await transcoder.transcodeToWav16BitPcm(
          Uint8List.fromList([1, 2, 3, 4]),
          fileExtension: '.mp3',
        );
        expect(resMissing, isNull);
      },
    );

    testWidgets(
      'TEST-03: ConcertPitchSelectorModal UI state assertions and calibration updates',
      (tester) async {
        final viewModel = TunerViewModel(
          pitchService: _FakePitchService(),
          metronomeService: _FakeMetronomeService(),
          recorderService: _FakeRecorderService(),
          playbackService: _FakePlaybackService(),
          persistenceService: _FakePersistenceService(),
        );
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: const MaterialApp(
              home: Scaffold(body: ConcertPitchSelectorModal()),
            ),
          ),
        );
        await tester.pump();

        // Verify initial UI state value
        expect(find.text('Calibración de Concierto A4'), findsOneWidget);
        expect(find.text('440.0'), findsOneWidget);
        expect(viewModel.referencePitch, 440.0);

        // Tap preset 442.0 Hz
        await tester.tap(find.text('442 Hz'));
        await tester.pump();

        // Assert state updated in ViewModel and UI
        expect(viewModel.referencePitch, 442.0);
        expect(find.text('442.0'), findsOneWidget);
      },
    );
  });
}
