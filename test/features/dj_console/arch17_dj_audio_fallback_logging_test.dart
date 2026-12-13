import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';

class _CapturingLogger implements IStudioLogger {
  final warnings = <String>[];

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
    warnings.add(message);
  }
}

class _AvailableFakeGraph extends NativeAudioEngineFfi {
  _AvailableFakeGraph() : super(customLibraryPath: '/missing/tunner-test.so');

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
  }) => 0;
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
}
