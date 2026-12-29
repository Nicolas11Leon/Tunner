import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/tuner/data/dsp_worker_logger.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';

class _RecordingLogger implements IStudioLogger {
  final entries = <String>[];

  @override
  void warning(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) => entries.add('$tag: $message');

  @override
  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) => entries.add('$tag: $message');
}

/// Hilo DSP de prueba: avisa al arrancar y otra vez cuando le piden parar.
void _warningWorker(SendPort toMain) {
  final port = ReceivePort();
  final logger = DspWorkerLogger(toMain);
  logger.warning('Worker', 'al arrancar');
  toMain.send(port.sendPort);
  port.listen((message) {
    if (message is Map && message['reply'] is SendPort) {
      logger.warning('Worker', 'al parar');
      (message['reply'] as SendPort).send(true);
      port.close();
    }
  });
}

void main() {
  test('each tuner session logs the warnings of its DSP isolate', () async {
    // Lo que escribe el registrador global. Aquí tiene que quedar vacío.
    final globalOutput = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => globalOutput.add('$message');
    final workspace = Directory.systemTemp.createTempSync('tunner_worker_');
    addTearDown(() {
      debugPrint = previousDebugPrint;
      workspace.deleteSync(recursive: true);
    });

    // Un archivo que existe y no es una biblioteca: el puente nativo avisa
    // desde el segundo hilo.
    Future<_RecordingLogger> listen(String name) async {
      final library = File('${workspace.path}/$name.so')
        ..writeAsStringSync('no es una biblioteca');
      final logger = _RecordingLogger();
      final service = PitchDetectorService(
        inputEngine: MemoryStudioAudioInputEngine(),
        nativeLibraryPath: library.path,
        logger: logger,
      );
      addTearDown(service.dispose);
      await service.startRecording();
      return logger;
    }

    final (loggerA, loggerB) = await (listen('a'), listen('b')).wait;

    for (final (logger, own, other) in [
      (loggerA, 'a.so', 'b.so'),
      (loggerB, 'b.so', 'a.so'),
    ]) {
      expect(logger.entries, hasLength(1));
      expect(
        logger.entries.single,
        startsWith('NativeDspFfiBridge: Libreria nativa DSP no disponible'),
      );
      expect(logger.entries.single, contains(own));
      expect(logger.entries.single, isNot(contains(other)));
    }
    expect(globalOutput, isEmpty);
  });

  test('a warning that arrives after stopping is ignored', () async {
    final logger = _RecordingLogger();
    final service = PitchDetectorService(
      inputEngine: MemoryStudioAudioInputEngine(),
      workerEntryPointOverride: _warningWorker,
      // Hace que parar espere la respuesta del hilo: el puerto sigue abierto
      // cuando llega el segundo aviso.
      useNativeSpectrumWorker: true,
      logger: logger,
    );
    addTearDown(service.dispose);

    await service.startRecording();
    expect(logger.entries, ['Worker: al arrancar']);

    await service.stopRecording();
    await pumpEventQueue();
    expect(logger.entries, ['Worker: al arrancar']);
  });
}
