import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/headless_composition_root.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_channel.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_engine.dart';
import 'package:tunner/core/audio/domain/i_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/domain/studio_audio_track_state.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/file_system/data/local_disk_studio_file_system_repository.dart';
import 'package:tunner/core/file_system/data/posix_file_gateway.dart';
import 'package:tunner/core/logging/domain/i_studio_logger.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/practice_recorder/data/practice_recorder_service.dart';
import 'package:tunner/mcp/facade/tunner_headless_facade.dart';
import 'package:tunner/mcp/modules/vault_recorder/vault_recorder_context.dart';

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

/// Motor de salida cuyos canales fallan al usarlos.
class _BrokenEngine implements IStudioAudioEngine {
  @override
  IStudioAudioChannel getChannel(String channelId) => _BrokenChannel();

  @override
  Future<void> pauseAll() async {}

  @override
  Future<void> stopAll() async {}

  @override
  Future<void> dispose() async {}
}

class _BrokenChannel implements IStudioAudioChannel {
  @override
  Stream<StudioAudioTrackState> get stateStream => const Stream.empty();

  // La matriz de dispositivos ajusta el volumen al crearse.
  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('canal roto');
}

class _BrokenInputEngine extends MemoryStudioAudioInputEngine {
  @override
  Never listInputDevices() => throw StateError('sin dispositivos');
}

class _BrokenFile implements File {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const FileSystemException('disco roto');
}

/// Cabecera de un ZIP seguida de nada: un `.mxl` que no se puede abrir.
final _damagedMxl = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0, 0, 0, 0]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Lo que escribe el registrador global. Aquí tiene que quedar vacío.
  final globalOutput = <String>[];
  late Directory workspace;
  late _RecordingLogger loggerA;
  late _RecordingLogger loggerB;

  setUp(() {
    workspace = Directory.systemTemp.createTempSync('tunner_session_');
    loggerA = _RecordingLogger();
    loggerB = _RecordingLogger();
    final previousDebugPrint = debugPrint;
    globalOutput.clear();
    debugPrint = (message, {wrapWidth}) => globalOutput.add('$message');

    // La consola DJ pide al sistema la carpeta de documentos.
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      pathProvider,
      (call) async => workspace.path,
    );
    addTearDown(() {
      debugPrint = previousDebugPrint;
      messenger.setMockMethodCallHandler(pathProvider, null);
      workspace.deleteSync(recursive: true);
    });
  });

  Directory folder(String name) =>
      Directory('${workspace.path}/$name')..createSync();

  /// Dos sesiones abiertas a la vez. Los fallos se provocan solo en la primera.
  Future<(StudioCompositionRoot, StudioCompositionRoot)> openTwo({
    IStudioAudioEngine? audioEngine,
    Future<Directory> Function()? rootDirectoryProvider,
    bool useNativeAudioEngine = true,
  }) async {
    StudioCompositionRoot create(
      _RecordingLogger logger,
      String name, {
      IStudioAudioInputEngine? audioInputEngine,
    }) {
      final root = StudioCompositionRoot.create(
        logger: logger,
        platformFileGateway: PosixFileGateway(rootDirectory: folder(name)),
        audioEngine: audioEngine,
        audioInputEngine: audioInputEngine ?? MemoryStudioAudioInputEngine(),
        rootDirectoryProvider: rootDirectoryProvider,
        useNativeAudioEngine: useNativeAudioEngine,
        autoStartNativeDuplex: false,
      );
      addTearDown(root.dispose);
      return root;
    }

    final roots = (
      create(loggerA, 'a', audioInputEngine: _BrokenInputEngine()),
      create(loggerB, 'b'),
    );
    await pumpEventQueue();
    return roots;
  }

  /// Descarta lo anotado al arrancar, provoca el fallo y comprueba quién lo
  /// recibe.
  Future<void> expectOnlyA(
    Future<Object?> Function() provoke,
    List<String> expected,
  ) async {
    await pumpEventQueue();
    loggerA.entries.clear();
    loggerB.entries.clear();
    await provoke();
    await pumpEventQueue();
    // Algunos servicios leen el disco sin que nadie pueda esperarlos. Diez
    // segundos dan margen a un equipo ocupado; si el aviso llega, sale antes.
    bool arrived() => expected.every(
      (prefix) => loggerA.entries.any((entry) => entry.startsWith(prefix)),
    );
    for (var i = 0; i < 1000 && !arrived(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(
      loggerA.entries,
      containsAll([for (final prefix in expected) startsWith(prefix)]),
    );
    // La segunda puede anotar tarde algún aviso suyo del arranque. Lo que no
    // puede recibir son los de la primera.
    expect(
      loggerB.entries.where((entry) => expected.any(entry.startsWith)),
      isEmpty,
    );
    expect(globalOutput, isEmpty);
  }

  test('synthesizer and tuner warnings stay in their session', () async {
    final (rootA, _) = await openTwo(audioEngine: _BrokenEngine());
    final viewModel = rootA.createTunerViewModel();
    addTearDown(viewModel.dispose);

    await expectOnlyA(
      () => rootA.audioSynthesizerService.playNoteTone(
        frequency: 440,
        duration: const Duration(milliseconds: 10),
      ),
      ['AudioSynthesizerService: Error reproduciendo nota musical'],
    );
    await expectOnlyA(viewModel.refreshAudioDevices, [
      'PitchDetectorService: Error enumerando dispositivos de entrada',
    ]);
  });

  test(
    'recorder, settings and importer warnings stay in their session',
    () async {
      final (rootA, _) = await openTwo(audioEngine: _BrokenEngine());
      final viewModel = rootA.createTunerViewModel();
      addTearDown(viewModel.dispose);
      await pumpEventQueue();
      final settings = File('${workspace.path}/a/tunner_settings.json');
      // Ninguna acción del modelo de vista lee solo la toma: la de exportar
      // calcula y guarda además el paquete entero.
      // ignore: invalid_use_of_protected_member
      final recorder = viewModel.vmCtx.recorderService;

      await expectOnlyA(
        () => IOOverrides.runZoned(
          () => (recorder as PracticeRecorderService).readRecordedWavBytes(
            'toma.wav',
          ),
          createFile: (path) => _BrokenFile(),
        ),
        ['PracticeRecorderService: Error leyendo bytes WAV'],
      );
      await expectOnlyA(() {
        settings.writeAsStringSync('{dañado');
        return viewModel.loadPersistedState();
      }, ['AtomicJsonFilePersistenceService: JSON corrupto']);
      await expectOnlyA(
        () async {
          // Un directorio donde se espera el archivo de ajustes.
          if (settings.existsSync()) settings.deleteSync();
          Directory(settings.path).createSync();
          await expectLater(
            viewModel.savePersistedState(),
            throwsA(isA<Object>()),
          );
          return null;
        },
        [
          'AtomicJsonFilePersistenceService: Error critico',
          'PracticeRecorderController: Error persistiendo',
        ],
      );
      await expectOnlyA(
        () => viewModel.importScoreFromBytes(_damagedMxl, 'partitura.mxl'),
        ['UniversalScoreImporterService: Fallo parser .mxl'],
      );
    },
  );

  test('media vault warnings stay in their session', () async {
    final (rootA, _) = await openTwo(audioEngine: _BrokenEngine());
    final viewModel = rootA.createMediaVaultViewModel();
    addTearDown(viewModel.dispose);

    await expectOnlyA(
      () => viewModel.importExternalBytes(
        fileName: 'partitura.mxl',
        bytes: _damagedMxl,
      ),
      ['UniversalScoreImporterService: ', 'UniversalMediaIoService: '],
    );
  });

  test('DJ console warnings stay in their session', () async {
    final (rootA, _) = await openTwo(audioEngine: _BrokenEngine());

    // La consola lee el mapa de teclas al crearse.
    late DjConsoleViewModel viewModel;
    await expectOnlyA(() async {
      File('${workspace.path}/tunner_dj_keymap.json').writeAsStringSync('{');
      viewModel = rootA.createDjConsoleViewModel();
      addTearDown(viewModel.dispose);
      return null;
    }, ['HeadlessDjKeymapPersistenceService: Error decodificando']);
    await expectOnlyA(() {
      File(
        '${workspace.path}/tunner_dj_blueprints.json',
      ).writeAsStringSync('{');
      return viewModel.blueprintStorageService.loadAllBlueprints();
    }, ['HeadlessDjConsoleBlueprintStorageService: ']);
  });

  test('DJ console settings warnings stay in their session', () async {
    final (rootA, _) = await openTwo(audioEngine: _BrokenEngine());

    // La consola lee la sensibilidad del plato al crearse.
    await expectOnlyA(() async {
      File(
        '${workspace.path}/a/tunner_settings.json',
      ).writeAsStringSync('{dañado');
      final viewModel = rootA.createDjConsoleViewModel();
      addTearDown(viewModel.dispose);
      return null;
    }, ['AtomicJsonFilePersistenceService: JSON corrupto']);
  });

  test('workspace repository warnings stay in their session', () async {
    var broken = false;
    final (rootA, _) = await openTwo(
      audioEngine: _BrokenEngine(),
      rootDirectoryProvider: () async =>
          broken ? throw StateError('sin carpeta') : folder('raiz'),
    );
    final repository =
        rootA.fileSystemService.fileSystemRepository
            as LocalDiskStudioFileSystemRepository;

    await expectOnlyA(() {
      broken = true;
      return repository.getRootPath();
    }, ['LocalDiskStudioFileSystemRepository: Fallback']);
  });

  test('fallback output engine warnings stay in their session', () async {
    final (rootA, _) = await openTwo(useNativeAudioEngine: false);

    await expectOnlyA(
      () => rootA.audioEngine
          .getChannel('practice')
          .loadSource(bytes: Uint8List(64), title: 'toma.wav'),
      ['StudioAudioChannel: [practice]'],
    );
  });

  test('headless sessions keep the DSP bridge and vault warnings', () async {
    HeadlessCompositionRoot create(_RecordingLogger logger, String name) {
      final root = HeadlessCompositionRoot(
        workspaceDirectory: folder(name),
        logger: logger,
      );
      addTearDown(root.dispose);
      return root;
    }

    // En las pruebas no está la biblioteca junto al ejecutable: cada puente
    // avisa una vez al crearse.
    create(loggerA, 'a');
    create(loggerB, 'b');
    for (final logger in [loggerA, loggerB]) {
      expect(
        logger.entries.where((e) => e.startsWith('NativeDspFfiBridge: ')),
        hasLength(1),
      );
    }
    expect(globalOutput, isEmpty);

    final facadeA = TunnerHeadlessFacade.create(
      workspaceDirectory: folder('mcp_a'),
      logger: loggerA,
    );
    addTearDown(facadeA.dispose);
    final facadeB = TunnerHeadlessFacade.create(
      workspaceDirectory: folder('mcp_b'),
      logger: loggerB,
    );
    addTearDown(facadeB.dispose);
    final context = VaultRecorderMcpContext(facadeA);
    VaultRecorderMcpContext(facadeB);

    await expectOnlyA(
      () => context.mediaIoService.importBytes(
        fileName: 'partitura.mxl',
        bytes: _damagedMxl,
      ),
      ['UniversalScoreImporterService: ', 'UniversalMediaIoService: '],
    );
  });
}
