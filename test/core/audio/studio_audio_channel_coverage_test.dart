import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/studio_transport_status.dart';
import 'package:tunner/core/audio/domain/studio_audio_track_state.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_channel.dart';

class _ChannelPlayer extends Fake implements AudioPlayer {
  final position = StreamController<Duration>.broadcast();
  final duration = StreamController<Duration>.broadcast();
  final complete = StreamController<void>.broadcast();
  final calls = <String>[];
  final sources = <Source>[];
  PlayerState currentState = PlayerState.stopped;
  Object? playError;
  Object? sourceError;
  Object? volumeError;
  Object? resumeError;

  @override
  PlayerState get state => currentState;

  @override
  Stream<Duration> get onPositionChanged => position.stream;

  @override
  Stream<Duration> get onDurationChanged => duration.stream;

  @override
  Stream<void> get onPlayerComplete => complete.stream;

  void _throwIf(Object? error) {
    if (error != null) Error.throwWithStackTrace(error, StackTrace.current);
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    currentState = PlayerState.stopped;
  }

  @override
  Future<void> setReleaseMode(ReleaseMode releaseMode) async {
    calls.add('release:$releaseMode');
  }

  @override
  Future<void> setSource(Source source) async {
    calls.add('source');
    sources.add(source);
    _throwIf(sourceError);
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
    _throwIf(playError);
    currentState = PlayerState.playing;
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    _throwIf(resumeError);
    currentState = PlayerState.playing;
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    currentState = PlayerState.paused;
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek:${position.inMilliseconds}');
  }

  @override
  Future<void> setVolume(double volume) async {
    calls.add('volume:${volume.toStringAsFixed(4)}');
    _throwIf(volumeError);
  }

  @override
  Future<void> setPlaybackRate(double playbackRate) async {
    calls.add('rate:${playbackRate.toStringAsFixed(2)}');
  }

  @override
  Future<void> dispose() async {
    await position.close();
    await duration.close();
    await complete.close();
  }
}

Uint8List _wavBytes() => Uint8List.fromList(<int>[
  0x52,
  0x49,
  0x46,
  0x46,
  0,
  0,
  0,
  0,
  0x57,
  0x41,
  0x56,
  0x45,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StudioAudioChannel coverage', () {
    test(
      'transport stays deterministic when the platform plugin is disabled',
      () async {
        final channel = StudioAudioChannel(
          channelId: 'offline',
          disablePlatformPlugin: true,
        );
        final states = <StudioAudioTrackState>[];
        final sub = channel.stateStream.listen(states.add);

        await channel.loadSource(
          bytes: _wavBytes(),
          loop: true,
          title: 'take.wav',
        );
        expect(states.last.isLooping, isTrue);
        await channel.play();
        expect(channel.status, StudioTransportStatus.playing);
        await channel.pause();
        await channel.seek(const Duration(milliseconds: 900));
        await channel.setVolume(2.0);
        await channel.setPlaybackRate(3.0);

        expect(channel.isPaused, isTrue);
        expect(channel.currentPosition.inMilliseconds, 900);
        expect(channel.volume, 1.0);
        expect(channel.playbackRate, 2.0);
        await channel.stop();
        expect(channel.status, StudioTransportStatus.stopped);
        await sub.cancel();
        await channel.dispose();
        expect(channel.isDisposed, isTrue);
      },
    );

    test('recognizes audio signatures and extension fallbacks', () async {
      final examples = <({String title, Uint8List bytes, String? mime})>[
        (title: 'wave.bin', bytes: _wavBytes(), mime: 'audio/wav'),
        (
          title: 'tagged.bin',
          bytes: Uint8List.fromList(<int>[0x49, 0x44, 0x33]),
          mime: 'audio/mpeg',
        ),
        (
          title: 'sync.bin',
          bytes: Uint8List.fromList(<int>[0xff, 0xe3, 0, 0]),
          mime: 'audio/mpeg',
        ),
        (
          title: 'lossless.bin',
          bytes: Uint8List.fromList(<int>[0x66, 0x4c, 0x61, 0x43]),
          mime: 'audio/flac',
        ),
        (
          title: 'ogg.bin',
          bytes: Uint8List.fromList(<int>[0x4f, 0x67, 0x67, 0x53]),
          mime: 'audio/ogg',
        ),
        (
          title: 'track.M4A',
          bytes: Uint8List.fromList(<int>[1]),
          mime: 'audio/mp4',
        ),
        (
          title: 'track.aac',
          bytes: Uint8List.fromList(<int>[1]),
          mime: 'audio/mp4',
        ),
        (title: 'unknown.bin', bytes: Uint8List.fromList(<int>[1]), mime: null),
      ];

      for (final example in examples) {
        final player = _ChannelPlayer();
        final channel = StudioAudioChannel(
          channelId: example.title,
          injectedPlayer: player,
        );
        await channel.loadSource(bytes: example.bytes, title: example.title);
        final source = player.sources.single as BytesSource;
        expect(source.mimeType, example.mime, reason: example.title);
        await channel.dispose();
      }
    });

    test(
      'player events update transport and completion respects loop mode',
      () async {
        final player = _ChannelPlayer();
        final channel = StudioAudioChannel(
          channelId: 'events',
          injectedPlayer: player,
        );
        final states = <StudioAudioTrackState>[];
        final sub = channel.stateStream.listen(states.add);

        await channel.loadSource(
          bytes: _wavBytes(),
          title: 'loop.wav',
          loop: true,
        );
        player.position.add(const Duration(seconds: 3));
        player.duration.add(const Duration(seconds: 90));
        await Future<void>.delayed(Duration.zero);
        expect(channel.currentPosition, const Duration(seconds: 3));
        expect(states.last.durationMs, 90000);

        await channel.play();
        player.complete.add(null);
        await Future<void>.delayed(Duration.zero);
        expect(channel.status, StudioTransportStatus.playing);

        await channel.loadSource(bytes: _wavBytes(), title: 'one-shot.wav');
        await channel.play();
        player.position.add(const Duration(seconds: 5));
        player.complete.add(null);
        await Future<void>.delayed(Duration.zero);
        expect(channel.status, StudioTransportStatus.stopped);
        expect(channel.currentPosition, Duration.zero);

        await sub.cancel();
        await channel.dispose();
      },
    );

    test(
      'volume, pause, resume fallback, and rate obey bounded transport rules',
      () async {
        final player = _ChannelPlayer();
        final channel = StudioAudioChannel(
          channelId: 'fader',
          injectedPlayer: player,
        );
        await channel.loadSource(bytes: _wavBytes(), title: 'fader.wav');
        await channel.play();
        await channel.pause();
        await channel.setVolume(0.0);
        await channel.setVolume(0.8);
        expect(player.calls.where((call) => call == 'resume'), isEmpty);

        await channel.play();
        expect(player.calls.where((call) => call == 'resume'), hasLength(1));
        player.currentState = PlayerState.stopped;
        player.resumeError = StateError('resume unavailable');
        await channel.setVolume(0.7);
        expect(player.calls, contains('play:BytesSource'));

        await channel.setVolume(-1.0);
        await channel.setPlaybackRate(0.1);
        expect(channel.volume, 0.0);
        expect(channel.playbackRate, 0.5);
        await channel.dispose();
      },
    );

    test(
      'ordinary play errors become error status; unavailable source errors are contained',
      () async {
        final player = _ChannelPlayer()
          ..playError = Exception('decoder failure');
        final channel = StudioAudioChannel(
          channelId: 'errors',
          injectedPlayer: player,
        );
        await channel.loadSource(bytes: _wavBytes(), title: 'broken.wav');
        await channel.play();
        expect(channel.status, StudioTransportStatus.error);
        await channel.dispose();

        final unavailable = _ChannelPlayer()
          ..sourceError = MissingPluginException('source plugin unavailable');
        final safeChannel = StudioAudioChannel(
          channelId: 'missing-plugin',
          injectedPlayer: unavailable,
        );
        await expectLater(
          safeChannel.loadSource(filePath: '/tmp/missing.wav'),
          completes,
        );
        expect(safeChannel.status, StudioTransportStatus.stopped);
        await safeChannel.dispose();
      },
    );
  });
}
