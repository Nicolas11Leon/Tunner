// ignore_for_file: deprecated_member_use_from_same_package
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/file_system/domain/i_studio_workspace_file_system.dart';
import 'package:tunner/core/file_system/domain/studio_file_system_node.dart';
import 'package:tunner/core/file_system/domain/studio_file_type.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';
import 'package:tunner/core/packaging/domain/tunner_project_package_entity.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/navigation/presentation/main_app_shell.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';
import 'package:tunner/features/persistence/domain/i_local_persistence_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_audio_playback_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_practice_recorder_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _FakeMetronomeService implements IMetronomeService {
  @override
  void Function(int)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

class _FakeRecorderService implements IPracticeRecorderService {
  @override
  Stream<double> get amplitudeStream => const Stream.empty();
  @override
  bool get isRecording => false;
  @override
  Future<void> startRecording({required String destinationPath}) async {}
  @override
  Future<void> pauseRecording() async {}
  @override
  Future<void> resumeRecording() async {}
  @override
  Future<String?> stopRecording() async => null;
  @override
  void dispose() {}
}

class _FakePlaybackService implements IAudioPlaybackService {
  @override
  Stream<Duration> get onPositionChanged => const Stream.empty();
  @override
  Stream<Duration> get onDurationChanged => const Stream.empty();
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();
  @override
  bool get isPlaying => false;
  @override
  Future<void> play(String filePath) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setPlaybackRate(double rate) async {}
  @override
  void dispose() {}
}

class _FakePersistenceService implements ILocalPersistenceService {
  @override
  Future<AppUserSettingsEntity> loadSettings() async =>
      AppUserSettingsEntity.defaultSettings;
  @override
  Future<void> saveSettings(AppUserSettingsEntity settings) async {}
  @override
  Future<void> clearSettings() async {}
}

/// ViewModel espia: registra que ruta de importacion usa el shell y permite
/// retener la importacion asincrona hasta que la prueba la libere.
class _SpyTunerViewModel extends TunerViewModel {
  _SpyTunerViewModel()
    : super(
        pitchService: _FakePitchService(),
        metronomeService: _FakeMetronomeService(),
        recorderService: _FakeRecorderService(),
        playbackService: _FakePlaybackService(),
        persistenceService: _FakePersistenceService(),
      );

  int syncImportCalls = 0;
  int asyncImportCalls = 0;
  // Se crea de forma perezosa dentro de la zona FakeAsync del testWidgets.
  Completer<void>? _gate;
  Completer<void> get gate => _gate ??= Completer<void>();

  @override
  TunnerProjectPackageEntity importProjectFromTunnerBytes(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) {
    syncImportCalls++;
    throw StateError('El shell no debe usar la ruta sincrona bloqueante.');
  }

  @override
  Future<TunnerProjectPackageEntity> importProjectFromTunnerBytesAsync(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) async {
    asyncImportCalls++;
    await gate.future;
    return TunnerProjectPackageEntity(
      manifest: TunnerProjectManifestEntity(
        id: 'spy',
        title: 'Spy',
        author: 'QA',
        createdAt: DateTime.utc(2026, 11, 30),
        modifiedAt: DateTime.utc(2026, 11, 30),
        bpm: 120,
      ),
    );
  }
}

StudioFileEntity _projectFile() => StudioFileEntity(
  id: 'proj_1',
  name: 'concierto.tunner',
  relativePath: '/Proyectos/concierto.tunner',
  modifiedAtMicros: 1,
  extension: '.tunner',
  fileType: StudioFileType.project,
  sizeBytes: 4,
  payload: Uint8List.fromList(<int>[1, 2, 3, 4]),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _SpyTunerViewModel vm;
  late NoOpStudioWorkspaceFileSystem fs;

  setUp(() {
    vm = _SpyTunerViewModel();
    fs = NoOpStudioWorkspaceFileSystem();
  });

  tearDown(() {
    vm.dispose();
  });

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<TunerViewModel>.value(
        value: vm,
        child: MaterialApp(home: MainAppShell(fileSystemService: fs)),
      ),
    );
    await tester.pump();
  }

  group('B4: MainAppShell importa .tunner por la ruta asincrona', () {
    testWidgets(
      'usa importProjectFromTunnerBytesAsync con indicador de progreso y '
      'confirma al terminar sin tocar la ruta sincrona',
      (tester) async {
        await pumpShell(tester);
        expect(fs.onOpenFile, isNotNull);

        fs.onOpenFile!(_projectFile());
        await tester.pump();
        await tester.pump();

        expect(vm.asyncImportCalls, 1);
        expect(vm.syncImportCalls, 0);
        expect(
          find.byKey(const Key('project_import_progress_snackbar')),
          findsOneWidget,
        );
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        expect(find.textContaining('Importando proyecto'), findsOneWidget);

        vm.gate.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));

        expect(vm.syncImportCalls, 0);
        expect(
          find.textContaining('Proyecto Tunner restaurado'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'un paquete invalido muestra el error y no reporta exito falso',
      (tester) async {
        await pumpShell(tester);

        fs.onOpenFile!(_projectFile());
        await tester.pump();
        await tester.pump();
        vm.gate.completeError(StateError('paquete corrupto'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));

        expect(vm.syncImportCalls, 0);
        expect(find.textContaining('No se pudo importar'), findsOneWidget);
        expect(find.textContaining('Proyecto Tunner restaurado'), findsNothing);
      },
    );
  });
}
