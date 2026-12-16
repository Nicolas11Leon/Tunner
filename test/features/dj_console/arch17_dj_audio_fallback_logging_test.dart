import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';

class _CapturingLogger implements IStudioLogger {
  final records = <({String message, Object? error, StackTrace? stackTrace})>[];
  List<String> get warnings => records.map((record) => record.message).toList();

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {}

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    records.add((message: message, error: error, stackTrace: stackTrace));
  }
}

class _AvailableFakeGraph extends NativeAudioEngineFfi {
  _AvailableFakeGraph({this.failTrackLoad = false})
    : super(customLibraryPath: '/missing/tunner-test.so');

  final bool failTrackLoad;
  bool _failedTrackLoad = false;

  @override
  bool get isNativeAvailable => true;

  @override
  int setTrackRouteBus(int trackIndex, int busIndex) => 0;

  @override
  int setTrackLoop(int trackIndex, bool loopEnabled) => 0;

  @override
  int setTrackMute(int trackIndex, bool muted) => 0;

  @override
  int setBusReverb(
    int busIndex, {
    required bool active,
    double roomSize = 0.5,
    double damping = 0.5,
  }) => 0;

  @override
  int setBusReverbMix(
    int busIndex, {
    required double wet,
    double width = 1.0,
    bool bypassed = false,
  }) => 0;

  @override
  int loadTrackBuffer(
    int trackIndex,
    Float32List left, {
    Float32List? right,
    bool loop = false,
  }) {
    if (failTrackLoad && left.isNotEmpty && !_failedTrackLoad) {
      _failedTrackLoad = true;
      throw StateError('simulated graph load failure');
    }
    return 0;
  }
}

void main() {
  test('logs missing DJ audio path before muting the graph deck', () async {
    final logger = _CapturingLogger();
    final graph = _AvailableFakeGraph();
    final service = DjDeckAudioService(
      audioEngine: MemoryStudioAudioEngine(),
      graphEngine: graph,
      logger: logger,
    );
    addTearDown(service.dispose);
    addTearDown(graph.dispose);

    await service.loadDeckTrack(
      'A',
      filePath: '/missing/tunner-arch17-audio.wav',
      title: 'Missing audio',
    );

    expect(logger.warnings, hasLength(2));
    expect(logger.warnings.first, contains('/missing/tunner-arch17-audio.wav'));
    expect(logger.warnings.last, contains('quedará silenciado'));
  });

  test(
    'logs graph load error and stack trace before muting the deck',
    () async {
      final logger = _CapturingLogger();
      final graph = _AvailableFakeGraph(failTrackLoad: true);
      final service = DjDeckAudioService(
        audioEngine: MemoryStudioAudioEngine(),
        graphEngine: graph,
        logger: logger,
      );
      addTearDown(service.dispose);
      addTearDown(graph.dispose);

      await service.loadDeckTrack(
        'A',
        wavBytes: CanonicalWavCodec.encodeInterleaved(
          samples: Float32List.fromList(
            List<double>.generate(256, (index) => index.isEven ? 0.2 : -0.2),
          ),
          sampleRate: 44100,
          numChannels: 1,
        ),
        title: 'Graph failure',
      );

      final loadFailure = logger.records.singleWhere(
        (record) => record.message.contains('Falló la decodificación/carga'),
      );
      expect(loadFailure.error, isA<StateError>());
      expect(loadFailure.stackTrace, isNotNull);
      expect(logger.warnings.last, contains('quedará silenciado'));
    },
  );
}
