import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/domain/i_audio_transcoder_port.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_channel.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/audio_synthesizer/data/native_studio_audio_engine.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_studio_workstation_view.dart';

class _SpyAudioPlayer implements AudioPlayer {
  final List<String> calls = [];
  final List<Source> sources = [];
  PlayerState _state = PlayerState.stopped;
  Completer<void>? delaySetReleaseMode;

  _SpyAudioPlayer();

  @override
  PlayerState get state => _state;

  @override
  Stream<Duration> get onPositionChanged => const Stream.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream.empty();

  @override
  Stream<void> get onPlayerComplete => const Stream.empty();

  @override
  Future<void> stop() async {
    calls.add('stop');
    _state = PlayerState.stopped;
  }

  @override
  Future<void> setReleaseMode(ReleaseMode releaseMode) async {
    calls.add('setReleaseMode:$releaseMode');
    final gate = delaySetReleaseMode;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
  }

  @override
  Future<void> setSource(Source source) async {
    calls.add('setSource:${source.runtimeType}');
    sources.add(source);
  }

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    calls.add('play:${source.runtimeType}');
    sources.add(source);
    _state = PlayerState.playing;
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    _state = PlayerState.playing;
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _state = PlayerState.paused;
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek:${position.inMilliseconds}');
  }

  @override
  Future<void> setVolume(double volume) async {
    calls.add('setVolume:${volume.toStringAsFixed(2)}');
  }

  @override
  Future<void> setPlaybackRate(double playbackRate) async {
    calls.add('setPlaybackRate:${playbackRate.toStringAsFixed(2)}');
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _StubAudioEngine implements IStudioAudioEngine {
  final Map<String, StudioAudioChannel> _channels;
  _StubAudioEngine(this._channels);

  @override
  StudioAudioChannel getChannel(String channelId) => _channels[channelId]!;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DJ Console Disk Audio Playback Regression', () {
    test(
      'StudioAudioChannel does not call resume() prematurely while play() is starting',
      () async {
        final gate = Completer<void>();
        final spy = _SpyAudioPlayer();
        final channel = StudioAudioChannel(
          channelId: 'dj_deck_a',
          injectedPlayer: spy,
        );

        final mp3Bytes = Uint8List.fromList([
          0x49, 0x44, 0x33, // ID3 header
          0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        ]);

        await channel.loadSource(bytes: mp3Bytes, title: 'club_track.mp3');
        expect(spy.sources.first, isA<BytesSource>());
        expect((spy.sources.first as BytesSource).mimeType, 'audio/mpeg');

        // Simula DjVmMixerFxController.togglePlay(): play() + syncAudioVolumes() en paralelo.
        spy.delaySetReleaseMode = gate;
        final playFuture = channel.play();
        final volFuture = channel.setVolume(0.85);
        await Future<void>.delayed(Duration.zero);
        gate.complete();
        await Future.wait([playFuture, volFuture]);

        expect(spy.calls.contains('resume'), isFalse);
        expect(spy.calls, contains('play:BytesSource'));
        await channel.dispose();
      },
    );

    test(
      'DjConsoleViewModel + DjDeckAudioService plays loaded disk track on Deck A',
      () async {
        final playerA = _SpyAudioPlayer();
        final playerB = _SpyAudioPlayer();
        final channelA = StudioAudioChannel(
          channelId: 'dj_deck_a',
          injectedPlayer: playerA,
        );
        final channelB = StudioAudioChannel(
          channelId: 'dj_deck_b',
          injectedPlayer: playerB,
        );
        final engine = _StubAudioEngine({
          'dj_deck_a': channelA,
          'dj_deck_b': channelB,
        });
        final service = DjDeckAudioService(
          audioEngine: engine,
          playerA: playerA,
          playerB: playerB,
          enableNativeGraph: false,
        );
        final vm = DjConsoleViewModel(deckAudioPlayer: service);
        addTearDown(vm.dispose);

        await vm.loadDeckTrack(
          deckId: 'A',
          filePath: '/tmp/test_music.mp3',
          title: 'Test Disk',
          bpm: 126.0,
        );
        vm.togglePlay('A');
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(vm.deckA.isPlaying, isTrue);
        expect(playerA.calls, contains('play:DeviceFileSource'));
      },
    );

    testWidgets(
      'DjStudioWorkstationView reuses Provider<DjConsoleViewModel> instead of creating a silent orphan',
      (tester) async {
        DjDeckAudioService.runInIsolate = false;
        addTearDown(() => DjDeckAudioService.runInIsolate = true);
        final playerA = _SpyAudioPlayer();
        final playerB = _SpyAudioPlayer();
        final service = DjDeckAudioService(
          audioEngine: _StubAudioEngine({
            'dj_deck_a': StudioAudioChannel(
              channelId: 'dj_deck_a',
              injectedPlayer: playerA,
            ),
            'dj_deck_b': StudioAudioChannel(
              channelId: 'dj_deck_b',
              injectedPlayer: playerB,
            ),
          }),
          playerA: playerA,
          playerB: playerB,
          enableNativeGraph: false,
        );
        final rootVm = DjConsoleViewModel(deckAudioPlayer: service);
        addTearDown(rootVm.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<DjConsoleViewModel>.value(value: rootVm),
              Provider<IStudioPatchbayRoutingService>(
                create: (_) => StudioPatchbayRoutingService(),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DjStudioWorkstationView()),
            ),
          ),
        );
        await tester.pump();

        expect(rootVm.deckA.trackTitle, isNotEmpty);
        rootVm.togglePlay('A');
        await tester.pump(const Duration(milliseconds: 20));
        expect(playerA.calls.any((c) => c.startsWith('play:')), isTrue);
        rootVm.stopAll();
        await tester.pump();
      },
    );

    test(
      'NativeStudioAudioChannel transcodes compressed MP3 via IAudioTranscoderPort into native PCM',
      () async {
        final wavBytes = const CanonicalWavCodec().encodeMono16Bit(
          Float64List.fromList([0.25, -0.25, 0.5, -0.5]),
          sampleRate: 44100,
        );
        final fakeEngine = _FakeNativeEngineFfi();
        final fakeFallback = _SpyAudioPlayer();
        final channel = NativeStudioAudioChannel(
          channelId: 'dj_deck_a',
          nativeEngine: fakeEngine,
          trackIndex: 7,
          clipCategory: TunnerClipCategory.channel,
          audioTranscoder: _FixedWavTranscoder(wavBytes),
          fallbackChannelFactory: () => StudioAudioChannel(
            channelId: 'dj_deck_a',
            injectedPlayer: fakeFallback,
          ),
        );

        final mp3Bytes = Uint8List.fromList([0x49, 0x44, 0x33, 0x03, 0x00]);
        await channel.loadSource(bytes: mp3Bytes, title: 'house_set.mp3');
        await channel.play();

        expect(fakeEngine.playedClips, 1);
        expect(fakeFallback.calls, isEmpty);
        await channel.dispose();
      },
    );

    test(
      'NativeStudioAudioChannel falls back to StudioAudioChannel when compressed audio cannot be decoded in RAM',
      () async {
        final fakeEngine = _FakeNativeEngineFfi();
        final fakeFallback = _SpyAudioPlayer();
        final channel = NativeStudioAudioChannel(
          channelId: 'dj_deck_a',
          nativeEngine: fakeEngine,
          trackIndex: 7,
          clipCategory: TunnerClipCategory.channel,
          audioTranscoder: const NoOpAudioTranscoderPort(),
          fallbackChannelFactory: () => StudioAudioChannel(
            channelId: 'dj_deck_a',
            injectedPlayer: fakeFallback,
          ),
        );

        final mp3Bytes = Uint8List.fromList([0x49, 0x44, 0x33, 0x03, 0x00]);
        await channel.loadSource(bytes: mp3Bytes, title: 'club_fallback.mp3');
        await channel.play();
        await channel.setVolume(0.75);
        await channel.pause();

        expect(fakeEngine.playedClips, 0);
        expect(fakeFallback.calls, contains('play:BytesSource'));
        expect(fakeFallback.calls, contains('setVolume:0.75'));
        expect(fakeFallback.calls, contains('pause'));
        await channel.dispose();
      },
    );

    test(
      'NativeStudioAudioChannel falls back to StudioAudioChannel when miniaudio duplex is not running',
      () async {
        final wavBytes = const CanonicalWavCodec().encodeMono16Bit(
          Float64List.fromList([0.25, -0.25, 0.5, -0.5]),
          sampleRate: 44100,
        );
        final fakeEngine = _FakeNativeEngineFfi(duplexRunning: false);
        final fakeFallback = _SpyAudioPlayer();
        final channel = NativeStudioAudioChannel(
          channelId: 'dj_deck_a',
          nativeEngine: fakeEngine,
          trackIndex: 7,
          clipCategory: TunnerClipCategory.channel,
          isHardwareOutputUnavailable: () => !fakeEngine.isDuplexRunning,
          fallbackChannelFactory: () => StudioAudioChannel(
            channelId: 'dj_deck_a',
            injectedPlayer: fakeFallback,
          ),
        );

        await channel.loadSource(bytes: wavBytes, title: 'wav_track.wav');
        await channel.play();

        expect(fakeEngine.playedClips, 0);
        expect(fakeFallback.calls, contains('play:BytesSource'));
        await channel.dispose();
      },
    );
  });
}

class _FixedWavTranscoder implements IAudioTranscoderPort {
  final Uint8List wavBytes;
  _FixedWavTranscoder(this.wavBytes);

  @override
  bool isSupportedCompressedExtension(String extension) =>
      extension.toLowerCase() == 'mp3';

  @override
  Future<Uint8List?> transcodeToWav16BitPcm(
    Uint8List inputBytes, {
    required String fileExtension,
    int targetSampleRate = 44100,
    int channels = 1,
  }) async => wavBytes;
}

class _FakeNativeEngineFfi implements NativeAudioEngineFfi {
  final bool duplexRunning;
  int playedClips = 0;

  _FakeNativeEngineFfi({this.duplexRunning = true});

  @override
  bool get isNativeAvailable => true;

  @override
  bool get isDuplexRunning => duplexRunning;

  @override
  bool isClipSlotActive(int slotId) => false;

  @override
  int playPcmClip({
    required Float32List left,
    Float32List? right,
    required int sourceSampleRate,
    double gain = 0.8,
    bool loop = false,
    int category = TunnerClipCategory.sfxNote,
    int trackIndex = NativeAudioEngineFfi.trackPcmClips,
    double playbackRate = 1.0,
  }) {
    playedClips += 1;
    return 1;
  }

  @override
  int stopClipSlot(int slotId) => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
