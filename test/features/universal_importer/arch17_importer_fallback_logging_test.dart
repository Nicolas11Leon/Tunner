import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/transcription/domain/audio_to_score_transcription_engine.dart';
import 'package:tunner/features/universal_importer/data/universal_score_importer_service.dart';

class _CapturingLogger implements IStudioLogger {
  final warnings =
      <({String tag, String message, Object? error, StackTrace? stackTrace})>[];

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
    warnings.add((
      tag: tag,
      message: message,
      error: error,
      stackTrace: stackTrace,
    ));
  }
}

class _FailingTranscriptionEngine extends AudioToScoreTranscriptionEngine {
  const _FailingTranscriptionEngine();

  @override
  HierarchicalScore transcribeAudioFile({
    required Uint8List audioBytes,
    String title = 'Transcripción de Audio',
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    double a4Ref = 440.0,
    int? maxAnalysisFrames,
  }) => throw StateError('transcriber failure for observability test');
}

void main() {
  test('logs isolate failure before attempting synchronous fallback', () async {
    final logger = _CapturingLogger();
    final importer = UniversalScoreImporterService(
      audioTranscriber: const _FailingTranscriptionEngine(),
      logger: logger,
    );

    await expectLater(
      importer.parseScoreData(
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        fileName: 'fallo.wav',
      ),
      throwsA(isA<StateError>()),
    );

    expect(logger.warnings, hasLength(1));
    expect(logger.warnings.single.tag, 'UniversalScoreImporterService');
    expect(logger.warnings.single.message, contains('fallo.wav'));
    expect(logger.warnings.single.error, isNotNull);
    expect(logger.warnings.single.stackTrace, isNotNull);
  });
}
