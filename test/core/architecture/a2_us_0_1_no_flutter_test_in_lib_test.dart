import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_channel.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_input_engine.dart';
import 'package:tunner/core/file_system/data/local_disk_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/domain/i_system_explorer_launcher.dart';
import 'package:tunner/features/audio_synthesizer/data/audio_synthesizer_service.dart';
import 'package:tunner/features/practice_recorder/data/audio_playback_service.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';

class _RecordingSystemExplorerLauncher implements ISystemExplorerLauncher {
  String? openedDirectoryPath;

  @override
  Future<bool> openDirectory(String directoryPath) async {
    openedDirectoryPath = directoryPath;
    return true;
  }
}

class _FakeAudioPlayer extends Fake implements AudioPlayer {
  @override
  Stream<Duration> get onPositionChanged => const Stream<Duration>.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream<Duration>.empty();

  @override
  Stream<void> get onPlayerComplete => const Stream<void>.empty();

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setReleaseMode(ReleaseMode releaseMode) async {}

  @override
  Future<void> setSource(Source source) async {}

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {}

  @override
  Future<void> setPlaybackRate(double playbackRate) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeAudioRecorder extends Fake implements AudioRecorder {
  @override
  Future<List<InputDevice>> listInputDevices() async => const <InputDevice>[];

  @override
  Future<bool> hasPermission({bool request = true}) async => false;

  @override
  Future<String?> stop() async => null;

  @override
  Future<void> dispose() async {}
}

void main() {
  group('A2-US-0.1: Zero FLUTTER_TEST branches in lib/ and clean DI ports', () {
    test(
      'lib/ contains zero occurrences of FLUTTER_TEST across all Dart files',
      () {
        final libDir = Directory('lib');
        expect(libDir.existsSync(), isTrue);

        final violations = <String>[];
        final dartFiles =
            libDir
                .listSync(recursive: true)
                .whereType<File>()
                .where((file) => file.path.endsWith('.dart'))
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));

        expect(dartFiles, isNotEmpty);

        for (final file in dartFiles) {
          final lines = file.readAsLinesSync();
          for (int i = 0; i < lines.length; i++) {
            if (lines[i].contains('FLUTTER_TEST')) {
              final normalized = file.path.replaceAll('\\', '/');
              violations.add('$normalized:${i + 1}: ${lines[i].trim()}');
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason:
              'Found forbidden FLUTTER_TEST references in production code:\n${violations.join('\n')}',
        );
      },
    );

    test(
      'Audio services accept injected ports/fakes and disablePlatformPlugin flag without FLUTTER_TEST',
      () async {
        final memoryAudioEngine = MemoryStudioAudioEngine();
        final memoryInputEngine = MemoryStudioAudioInputEngine();

        final synthInjected = AudioSynthesizerService(
          audioEngine: memoryAudioEngine,
        );
        await synthInjected.playMetronomeClick(isDownbeat: true);
        synthInjected.dispose();

        final synthFactory = AudioSynthesizerService(
          playerFactory: () => _FakeAudioPlayer(),
        );
        await synthFactory.playMetronomeClick(isDownbeat: true);
        synthFactory.dispose();

        final synthDisabled = AudioSynthesizerService(
          disablePlatformPlugin: true,
        );
        await synthDisabled.playMetronomeClick(isDownbeat: false);
        synthDisabled.dispose();

        final playbackInjected = AudioPlaybackService(
          audioEngine: memoryAudioEngine,
        );
        await playbackInjected.stop();
        playbackInjected.dispose();

        final playbackFactory = AudioPlaybackService(
          playerFactory: () => _FakeAudioPlayer(),
        );
        await playbackFactory.stop();
        playbackFactory.dispose();

        final playbackDisabled = AudioPlaybackService(
          disablePlatformPlugin: true,
        );
        await playbackDisabled.stop();
        playbackDisabled.dispose();

        final pitchInjected = PitchDetectorService(
          inputEngine: memoryInputEngine,
        );
        final injectedDevices = await pitchInjected.listInputDevices();
        expect(injectedDevices, isNotEmpty);
        await pitchInjected.dispose();

        final pitchFactory = PitchDetectorService(
          recorderFactory: () => _FakeAudioRecorder(),
        );
        expect(await pitchFactory.listInputDevices(), isNotEmpty);
        await pitchFactory.dispose();

        final pitchDisabled = PitchDetectorService(disablePlatformPlugin: true);
        final disabledDevices = await pitchDisabled.listInputDevices();
        expect(disabledDevices, isNotEmpty);
        await pitchDisabled.dispose();

        final fakePlayer = _FakeAudioPlayer();
        final channelInjected = StudioAudioChannel(
          channelId: 'injected_ch',
          injectedPlayer: fakePlayer,
        );
        await channelInjected.dispose();

        final channelFactory = StudioAudioChannel(
          channelId: 'factory_ch',
          playerFactory: () => _FakeAudioPlayer(),
        );
        await channelFactory.dispose();

        final channelDisabled = StudioAudioChannel(
          channelId: 'disabled_ch',
          disablePlatformPlugin: true,
        );
        await channelDisabled.loadSource(title: 'Silent');
        await channelDisabled.play();
        await channelDisabled.pause();
        await channelDisabled.stop();
        await channelDisabled.dispose();

        final fakeRecorder = _FakeAudioRecorder();
        final inputInjected = StudioAudioInputEngine(
          injectedRecorder: fakeRecorder,
        );
        expect(await inputInjected.listInputDevices(), isNotEmpty);
        inputInjected.dispose();

        final inputFactory = StudioAudioInputEngine(
          recorderFactory: () => _FakeAudioRecorder(),
        );
        expect(await inputFactory.listInputDevices(), isNotEmpty);
        inputFactory.dispose();

        final inputDisabled = StudioAudioInputEngine(
          disablePlatformPlugin: true,
        );
        expect(await inputDisabled.listInputDevices(), isNotEmpty);
        await inputDisabled.startCapture(sampleRate: 44100, bufferSize: 1024);
        await inputDisabled.stopCapture();
        inputDisabled.dispose();

        await memoryAudioEngine.dispose();
        memoryInputEngine.dispose();
      },
    );

    test(
      'Audio services degrade cleanly when platform plugin channel is unavailable in VM',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();

        final channelVm = StudioAudioChannel(channelId: 'vm_degrade_ch');
        await channelVm.loadSource(title: 'VM Degrade');
        await channelVm.play();
        await channelVm.setVolume(0.5);
        await channelVm.pause();
        await channelVm.stop();
        await channelVm.dispose();

        final inputVm = StudioAudioInputEngine();
        final devices = await inputVm.listInputDevices();
        expect(devices, isNotEmpty);
        await inputVm.startCapture(sampleRate: 48000, bufferSize: 1024);
        await inputVm.stopCapture();
        inputVm.dispose();

        final synthVm = AudioSynthesizerService();
        await synthVm.playMetronomeClick(isDownbeat: true);
        synthVm.dispose();

        final playbackVm = AudioPlaybackService();
        await playbackVm.stop();
        playbackVm.dispose();

        final pitchVm = PitchDetectorService();
        await pitchVm.listInputDevices();
        await pitchVm.dispose();
      },
    );

    test(
      'LocalDiskStudioFileSystemRepository and StudioCompositionRoot accept rootDirectoryProvider/workspaceRootOverride and systemExplorerLauncher',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_a2_us01_',
        );
        try {
          final launcher = _RecordingSystemExplorerLauncher();
          final repo = LocalDiskStudioFileSystemRepository(
            rootDirectoryProvider: () async => tempDir,
            systemExplorerLauncher: launcher,
          );

          final resolvedRoot = await repo.getRootPath();
          expect(resolvedRoot, equals(tempDir.path));

          final opened = await repo.openInSystemExplorer('/');
          expect(opened, isTrue);
          expect(launcher.openedDirectoryPath, isNotNull);

          final root = StudioCompositionRoot.create(
            workspaceRootOverride: tempDir,
            disablePlatformPlugins: true,
          );
          final rootRepo = root.fileSystemService.fileSystemRepository;
          expect(rootRepo, isA<LocalDiskStudioFileSystemRepository>());
          final diskRepo = rootRepo as LocalDiskStudioFileSystemRepository;
          expect(await diskRepo.getRootPath(), equals(tempDir.path));

          root.dispose();
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );
  });
}
