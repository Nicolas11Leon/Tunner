import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/persistence/data/json_local_persistence_service.dart';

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

void main() {
  test(
    'logs document path failure and keeps the temporary directory fallback',
    () async {
      final logger = _CapturingLogger();
      final service = JsonLocalPersistenceService(
        documentsPathProvider: () async =>
            throw const FileSystemException('simulated provider failure'),
        fileName:
            'arch17-no-settings-${DateTime.now().microsecondsSinceEpoch}.json',
        logger: logger,
      );

      final settings = await service.loadSettings();

      expect(settings.referencePitch, 440.0);
      expect(logger.warnings, hasLength(1));
      expect(logger.warnings.single.tag, 'JsonLocalPersistenceService');
      expect(logger.warnings.single.error, isA<FileSystemException>());
      expect(logger.warnings.single.stackTrace, isNotNull);
    },
  );
}
