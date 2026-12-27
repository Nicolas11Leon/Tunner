import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_channel.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/data/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/domain/dj_action.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DjDeckAudioService & MemoryDjDeckAudioPlayer Tests', () {
    test(
      'MemoryDjDeckAudioPlayer accurately manages deck playback and volume states',
      () async {
        final player = MemoryDjDeckAudioPlayer();

        expect(player.isDeckPlaying('A'), isFalse);
        expect(player.isDeckPlaying('B'), isFalse);

        await player.playDeck('A');
        expect(player.isDeckPlaying('A'), isTrue);
        expect(player.isDeckPlaying('B'), isFalse);

        await player.pauseDeck('A');
        expect(player.isDeckPlaying('A'), isFalse);

        await player.setDeckVolume('A', 0.75);
        expect(player.volumeA, closeTo(0.75, 0.001));

        await player.setDeckPlaybackRate('B', 1.08);
        expect(player.playbackRateB, closeTo(1.08, 0.001));

        await player.seekDeck('A', const Duration(milliseconds: 1500));
        expect(player.positionA.inMilliseconds, equals(1500));

        final testBytes = Uint8List.fromList([1, 2, 3, 4]);
        await player.loadDeckTrack(
          'A',
          wavBytes: testBytes,
          title: 'Test Track',
        );
        expect(player.loadedBytesA, equals(testBytes));
        expect(player.isDeckPlaying('A'), isFalse);

        player.dispose();
        expect(player.isPlayingA, isFalse);
        expect(player.isPlayingB, isFalse);
      },
    );

    test(
      'DjDeckAudioService executes cleanly in headless test environment',
      () async {
        final service = DjDeckAudioService(
          audioEngine: MemoryStudioAudioEngine(),
        );

        expect(service.isDeckPlaying('A'), isFalse);
        expect(service.isDeckPlaying('B'), isFalse);

        await service.loadDeckTrack('A', title: 'Studio Track A', bpm: 124.0);
        await service.playDeck('A');
        expect(service.isDeckPlaying('A'), isTrue);

        await service.pauseDeck('A');
        expect(service.isDeckPlaying('A'), isFalse);

        await service.setDeckVolume('A', 0.5);
        await service.setDeckPlaybackRate('A', 1.05);
        await service.seekDeck('A', const Duration(seconds: 2));

        service.dispose();
      },
    );

    test(
      'DjConsoleViewModel integrates with IDjDeckAudioPlayer for real audio dispatch',
      () async {
        final memoryPlayer = MemoryDjDeckAudioPlayer();
        final viewModel = DjConsoleViewModel(deckAudioPlayer: memoryPlayer);

        // Verify initialization loaded tracks
        expect(viewModel.deckAudioPlayer, equals(memoryPlayer));

        // Toggle play Deck A
        viewModel.togglePlay('A');
        expect(memoryPlayer.isPlayingA, isTrue);
        expect(viewModel.deckA.isPlaying, isTrue);

        viewModel.togglePlay('A');
        expect(memoryPlayer.isPlayingA, isFalse);
        expect(viewModel.deckA.isPlaying, isFalse);

        // Crossfader updates volume attenuation
        viewModel.setCrossfaderPosition(
          -1.0,
        ); // Full left (Deck A 100%, Deck B 0%)
        expect(memoryPlayer.volumeA, closeTo(1.0, 0.05));
        expect(memoryPlayer.volumeB, closeTo(0.0, 0.05));

        viewModel.setCrossfaderPosition(
          1.0,
        ); // Full right (Deck A 0%, Deck B 100%)
        expect(memoryPlayer.volumeA, closeTo(0.0, 0.05));
        expect(memoryPlayer.volumeB, closeTo(1.0, 0.05));

        // Cue trigger seeks deck and updates playback state
        viewModel.triggerCue('A');
        expect(
          memoryPlayer.positionA.inMilliseconds,
          equals(viewModel.deckA.cuePositionMs),
        );

        // Pitch adjustment alters playback rate
        viewModel.adjustPitch('A', 0.05); // +5% pitch bend
        expect(memoryPlayer.playbackRateA, greaterThan(1.0));

        viewModel.resetPitch('A');
        expect(memoryPlayer.playbackRateA, closeTo(1.0, 0.001));

        // Action dispatch deckBPlayPause
        viewModel.executeAction(DjAction.deckBPlayPause);
        expect(memoryPlayer.isPlayingB, isTrue);

        viewModel.executeAction(DjAction.deckBPlayPause);
        expect(memoryPlayer.isPlayingB, isFalse);

        viewModel.dispose();
      },
    );

    test(
      'DjDeckAudioService opens the output device only with permission',
      () async {
        for (final allowed in [false, true]) {
          final graph = _DeviceSpyGraph();
          addTearDown(graph.dispose);
          final service = DjDeckAudioService(
            graphEngine: graph,
            allowDuplexHardware: allowed,
          );
          addTearDown(service.dispose);

          await service.playDeck('A');
          await service.playDeck('B');

          expect(graph.deviceStarts, allowed ? 1 : 0, reason: '$allowed');
        }
      },
    );

    test(
      'DjDeckAudioService runs exclusively through graphEngine and does NOT trigger dual playback on fallback channel when graphEngine is active',
      () async {
        final mockEngine = SpyMemoryStudioAudioEngine();
        final fakeGraph = _FakeNativeEngineFfi();
        final service = DjDeckAudioService(
          audioEngine: mockEngine,
          graphEngine: fakeGraph,
        );
        addTearDown(service.dispose);

        expect(service.isDeckPlaying('A'), isFalse);

        await service.loadDeckTrack(
          'A',
          wavBytes: Uint8List.fromList([
            0x52,
            0x49,
            0x46,
            0x46,
            0x24,
            0x00,
            0x00,
            0x00,
            0x57,
            0x41,
            0x56,
            0x45,
            0x66,
            0x6D,
            0x74,
            0x20,
            0x10,
            0x00,
            0x00,
            0x00,
            0x01,
            0x00,
            0x01,
            0x00,
            0x44,
            0xAC,
            0x00,
            0x00,
            0x88,
            0x58,
            0x01,
            0x00,
            0x02,
            0x00,
            0x10,
            0x00,
            0x64,
            0x61,
            0x74,
            0x61,
            0x00,
            0x00,
            0x00,
            0x00,
          ]),
          title: 'Graph Track A',
        );

        expect(mockEngine.channelA.loadSourceCalled, isFalse);

        await service.playDeck('A');
        expect(service.isDeckPlaying('A'), isTrue);
        expect(mockEngine.channelA.playCalled, isFalse);

        await service.pauseDeck('A');
        expect(service.isDeckPlaying('A'), isFalse);
        expect(mockEngine.channelA.pauseCalled, isFalse);

        await service.seekDeck('A', const Duration(milliseconds: 500));
        expect(mockEngine.channelA.seekCalled, isFalse);

        await service.setDeckVolume('A', 0.8);
        expect(mockEngine.channelA.setVolumeCalled, isFalse);

        await service.setDeckPlaybackRate('A', 1.1);
        expect(mockEngine.channelA.setPlaybackRateCalled, isFalse);
      },
    );
  });
}

class SpyMemoryStudioAudioChannel extends MemoryStudioAudioChannel {
  bool loadSourceCalled = false;
  bool playCalled = false;
  bool pauseCalled = false;
  bool seekCalled = false;
  bool setVolumeCalled = false;
  bool setPlaybackRateCalled = false;

  SpyMemoryStudioAudioChannel({required super.channelId});

  @override
  Future<void> loadSource({
    String? filePath,
    Uint8List? bytes,
    bool loop = false,
    String? title,
  }) async {
    loadSourceCalled = true;
    await super.loadSource(
      filePath: filePath,
      bytes: bytes,
      loop: loop,
      title: title,
    );
  }

  @override
  Future<void> play() async {
    playCalled = true;
    await super.play();
  }

  @override
  Future<void> pause() async {
    pauseCalled = true;
    await super.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalled = true;
    await super.seek(position);
  }

  @override
  Future<void> setVolume(double vol) async {
    setVolumeCalled = true;
    await super.setVolume(vol);
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    setPlaybackRateCalled = true;
    await super.setPlaybackRate(rate);
  }
}

class SpyMemoryStudioAudioEngine extends MemoryStudioAudioEngine {
  final channelA = SpyMemoryStudioAudioChannel(channelId: 'dj_deck_a');
  final channelB = SpyMemoryStudioAudioChannel(channelId: 'dj_deck_b');

  @override
  IStudioAudioChannel getChannel(String channelId) {
    final normalized = channelId.trim().toLowerCase();
    if (normalized.contains('a')) return channelA;
    return channelB;
  }
}

/// Grafo nativo real que cuenta las aperturas del dispositivo sin abrirlo.
class _DeviceSpyGraph extends NativeAudioEngineFfi {
  int deviceStarts = 0;

  @override
  bool get isDuplexRunning => deviceStarts > 0;

  @override
  int startPlayback() {
    deviceStarts++;
    return 0;
  }
}

class _FakeNativeEngineFfi implements NativeAudioEngineFfi {
  @override
  bool get isNativeAvailable => true;

  @override
  bool get isDuplexRunning => true;

  @override
  int setTrackRouteBus(int trackIndex, int busIndex) => 0;

  @override
  int setTrackLoop(int trackIndex, bool loop) => 0;

  @override
  int setTrackMute(int trackIndex, bool muted) => 0;

  @override
  int setBusReverb(
    int busIndex, {
    required bool active,
    double roomSize = 0.65,
    double damping = 0.35,
  }) => 0;

  @override
  int setBusReverbMix(
    int busIndex, {
    double wet = 1.0,
    double width = 1.0,
    bool bypassed = false,
  }) => 0;

  @override
  int loadTrackBuffer(
    int trackIndex,
    Float32List left, {
    Float32List? right,
    bool loop = false,
  }) => 0;

  @override
  int seekTrack(int trackIndex, int framePos) => 0;

  @override
  int setTrackGainDb(int trackIndex, double gainDb, {double rampMs = 5.0}) => 0;

  @override
  int setTrackTimePitch(
    int trackIndex, {
    required bool keyLock,
    required double tempoRatio,
    double pitchSemitones = 0.0,
  }) => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
