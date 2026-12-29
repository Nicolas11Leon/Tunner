import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_input_engine.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/audio_synthesizer/data/native_studio_audio_engine.dart';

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

const _microphoneChannel = MethodChannel('com.llfbandit.record/messages');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Lo que escribe el registrador global. Aquí tiene que quedar vacío.
  final globalOutput = <String>[];
  late _RecordingLogger loggerA;
  late _RecordingLogger loggerB;
  late StudioCompositionRoot rootA;
  late StudioCompositionRoot rootB;

  setUp(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // Hay micrófono, pero el sistema no da permiso para usarlo.
    messenger.setMockMethodCallHandler(
      _microphoneChannel,
      (call) async => switch (call.method) {
        'hasPermission' => false,
        'listInputDevices' => <Object?>[],
        _ => null,
      },
    );
    final previousDebugPrint = debugPrint;
    globalOutput.clear();
    debugPrint = (message, {wrapWidth}) => globalOutput.add('$message');

    final workspace = Directory.systemTemp.createTempSync('tunner_logger_');
    loggerA = _RecordingLogger();
    loggerB = _RecordingLogger();
    StudioCompositionRoot create(_RecordingLogger logger, String name) =>
        StudioCompositionRoot.create(
          logger: logger,
          workspaceRootOverride: Directory('${workspace.path}/$name')
            ..createSync(),
          autoStartNativeDuplex: false,
        );
    rootA = create(loggerA, 'a');
    rootB = create(loggerB, 'b');
    // Al crearse, el puente DSP avisa de que el entorno de pruebas no trae su
    // biblioteca. Lo que se mide es lo que llega después.
    loggerA.entries.clear();
    loggerB.entries.clear();

    addTearDown(() async {
      rootA.dispose();
      rootB.dispose();
      debugPrint = previousDebugPrint;
      messenger.setMockMethodCallHandler(_microphoneChannel, null);
      workspace.deleteSync(recursive: true);
    });
  });

  test(
    'A denied microphone is logged only by its own composition (#1531)',
    () async {
      expect(rootA.audioInputEngine, isA<StudioAudioInputEngine>());

      await expectLater(
        rootA.audioInputEngine.startCapture(),
        throwsA(isA<MicrophonePermissionDeniedException>()),
      );

      expect(loggerA.entries, [
        'StudioAudioInputEngine: Permiso de microfono denegado',
      ]);
      expect(loggerB.entries, isEmpty);
      expect(globalOutput, isEmpty);
    },
  );

  test(
    'An undecodable sound is logged only by its own composition (#1531)',
    () async {
      expect(rootB.audioEngine, isA<NativeStudioAudioEngine>());

      await rootB.audioEngine
          .getChannel('practice')
          .loadSource(bytes: Uint8List(64), title: 'dañado.mp3');

      expect(
        loggerB.entries,
        containsAll([
          startsWith('NativeStudioAudioChannel: [practice] Buffer no'),
          startsWith('FfmpegAudioTranscoderService: '),
        ]),
      );
      expect(loggerA.entries, isEmpty);
      expect(globalOutput, isEmpty);
    },
  );
}
