import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_channel.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';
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
  });
}
