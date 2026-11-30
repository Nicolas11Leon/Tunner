import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/app/terminal_feature_adapters.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/terminal/presentation/tunner_os_terminal_drawer.dart';
import 'package:tunner/features/audio_synthesizer/data/audio_synthesizer_service.dart';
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
  Stream<double> get amplitudeStream => const Stream<double>.empty();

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
  Stream<Duration> get onPositionChanged => const Stream<Duration>.empty();

  @override
  Stream<Duration> get onDurationChanged => const Stream<Duration>.empty();

  @override
  Stream<void> get onPlayerComplete => const Stream<void>.empty();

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
  AppUserSettingsEntity? savedSettings;

  @override
  Future<AppUserSettingsEntity> loadSettings() async =>
      savedSettings ?? AppUserSettingsEntity.defaultSettings;

  @override
  Future<void> saveSettings(AppUserSettingsEntity settings) async {
    savedSettings = settings;
  }

  @override
  Future<void> clearSettings() async {
    savedSettings = null;
  }
}

TunerViewModel _buildTestViewModel(_FakePitchService pitchService) {
  return TunerViewModel(
    pitchService: pitchService,
    metronomeService: _FakeMetronomeService(),
    recorderService: _FakeRecorderService(),
    playbackService: _FakePlaybackService(),
    persistenceService: _FakePersistenceService(),
    audioSynthesizerService: AudioSynthesizerService(
      audioEngine: MemoryStudioAudioEngine(),
    ),
    seedDefaults: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-1.2 MainAppShell selective rebuilds, static shortcuts & bind', () {
    testWidgets(
      'MainAppShell executes <= 1 build during 1s of continuous synthetic audio and reuses static Shortcuts and instance Actions',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final pitchService = _FakePitchService();
        final viewModel = _buildTestViewModel(pitchService);
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: const MaterialApp(home: MainAppShell()),
          ),
        );
        await tester.pump();

        final Shortcuts shortcutsBefore = tester.widget<Shortcuts>(
          find
              .descendant(
                of: find.byType(MainAppShell),
                matching: find.byType(Shortcuts),
              )
              .first,
        );
        final Actions actionsBefore = tester.widget<Actions>(
          find
              .descendant(
                of: find.byType(MainAppShell),
                matching: find.byType(Actions),
              )
              .first,
        );

        int shellRebuildCount = 0;
        final RebuildDirtyWidgetCallback? previousRebuildHook =
            debugOnRebuildDirtyWidget;
        debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
          previousRebuildHook?.call(element, builtOnce);
          if (element.widget is MainAppShell) {
            shellRebuildCount++;
          }
        };
        addTearDown(() {
          debugOnRebuildDirtyWidget = previousRebuildHook;
        });

        // Simular 1 segundo de frames sinteticos de audio (~43 hops en ~62 frames de 16 ms).
        final List<double> syntheticWindow = List<double>.filled(128, 0.25);
        int emittedHops = 0;
        for (int frame = 0; frame < 62; frame++) {
          if (emittedHops < 43 && (frame * 43) ~/ 62 >= emittedHops) {
            final double f0 = 440.0 + (emittedHops % 7) * 1.25;
            final double rms = 0.18 + (emittedHops % 6) * 0.09;
            final double clarity = 0.85 + (emittedHops % 4) * 0.03;
            pitchService.onRmsLevelChanged?.call(rms);
            pitchService.onClarityDetected?.call(clarity);
            pitchService.onAudioWindowCaptured?.call(syntheticWindow);
            pitchService.onPitchDetected?.call(f0);
            emittedHops++;
          }
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(emittedHops, equals(43));

        // Cambios discretos no estructurales para el shell tampoco deben reconstruirlo.
        viewModel.togglePracticeMode();
        await tester.pump();
        viewModel.toggleSmartWait();
        await tester.pump();
        await viewModel.toggleDrone();
        await tester.pump();

        expect(
          shellRebuildCount,
          lessThanOrEqualTo(1),
          reason:
              'MainAppShell no debe reconstruirse por frames de audio ni cambios locales de pestana/inspector.',
        );

        // Forzar un cambio estructural que si corresponde al shell (BPM) y verificar
        // cero realocaciones de los mapas de Shortcuts y Actions.
        viewModel.updateBpm(134);
        await tester.pump();

        final Shortcuts shortcutsAfter = tester.widget<Shortcuts>(
          find
              .descendant(
                of: find.byType(MainAppShell),
                matching: find.byType(Shortcuts),
              )
              .first,
        );
        final Actions actionsAfter = tester.widget<Actions>(
          find
              .descendant(
                of: find.byType(MainAppShell),
                matching: find.byType(Actions),
              )
              .first,
        );

        expect(
          identical(shortcutsAfter.shortcuts, shortcutsBefore.shortcuts),
          isTrue,
          reason:
              'El mapa de Shortcuts debe ser static final y reutilizarse sin realocaciones.',
        );
        expect(
          identical(actionsAfter.actions, actionsBefore.actions),
          isTrue,
          reason:
              'El mapa de Actions debe ser late final de instancia y reutilizarse entre builds.',
        );

        // Permitir que el temporizador de silencio de 350ms del ViewModel expire limpiamente.
        await tester.pump(const Duration(milliseconds: 400));
      },
    );

    testWidgets(
      'didChangeDependencies binds terminal adapters and rack once per TunerViewModel instance across MediaQuery changes',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final pitchService1 = _FakePitchService();
        final vm1 = _buildTestViewModel(pitchService1);
        final pitchService2 = _FakePitchService();
        final vm2 = _buildTestViewModel(pitchService2);
        addTearDown(() {
          vm1.dispose();
          vm2.dispose();
        });

        TunerViewModel activeVm = vm1;
        Size viewportSize = const Size(1440, 900);
        late StateSetter hostSetState;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              hostSetState = setState;
              return ChangeNotifierProvider<TunerViewModel>.value(
                value: activeVm,
                child: MaterialApp(
                  builder: (BuildContext context, Widget? child) {
                    return MediaQuery(
                      data: MediaQueryData(size: viewportSize),
                      child: child!,
                    );
                  },
                  home: const MainAppShell(),
                ),
              );
            },
          ),
        );
        await tester.pump();

        // Abrir el drawer de terminal para inspeccionar el TunnerOsKernel vinculado.
        await tester.sendKeyEvent(LogicalKeyboardKey.f12);
        await tester.pump();

        final Finder drawerFinder = find.byType(TunnerOsTerminalDrawer);
        expect(drawerFinder, findsOneWidget);
        final drawer = tester.widget<TunnerOsTerminalDrawer>(drawerFinder);
        final kernel = drawer.kernel;

        final initialProjectPort = kernel.projectPort;
        final initialScorePort = kernel.scorePlaybackCoordinator;
        final initialFreqReader = kernel.onReadCapturedFrequencies;
        expect(initialProjectPort, isNotNull);
        expect(initialScorePort, isNotNull);
        expect(initialFreqReader, isNotNull);

        // Cambiar MediaQuery y notificar vm1 manteniendo la misma instancia vm1.
        hostSetState(() {
          viewportSize = const Size(1280, 760);
        });
        await tester.pump();
        vm1.updateBpm(130);
        await tester.pump();
        hostSetState(() {
          viewportSize = const Size(1024, 720);
        });
        await tester.pump();

        expect(
          identical(kernel.projectPort, initialProjectPort),
          isTrue,
          reason:
              'didChangeDependencies no debe re-vincular adaptadores si TunerViewModel es identical.',
        );
        expect(
          identical(kernel.scorePlaybackCoordinator, initialScorePort),
          isTrue,
        );
        expect(
          identical(kernel.onReadCapturedFrequencies, initialFreqReader),
          isTrue,
        );

        // Cambiar la instancia de TunerViewModel si debe re-vincular al nuevo VM.
        hostSetState(() {
          activeVm = vm2;
        });
        await tester.pump();

        expect(
          identical(kernel.projectPort, initialProjectPort),
          isFalse,
          reason:
              'Al cambiar la instancia de TunerViewModel si debe re-vincular los adaptadores.',
        );
        expect(
          (kernel.projectPort as TunerProjectTerminalAdapter).viewModel,
          same(vm2),
        );
      },
    );

    testWidgets(
      'Vocal terminal adapter reads real bounded ring buffer from telemetryBus and never fabricates List.filled(10) or 0.85',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final pitchService = _FakePitchService();
        final viewModel = _buildTestViewModel(pitchService);
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: const MaterialApp(home: MainAppShell()),
          ),
        );
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.f12);
        await tester.pump();

        final kernel = tester
            .widget<TunnerOsTerminalDrawer>(find.byType(TunnerOsTerminalDrawer))
            .kernel;

        // 1. En silencio inicial sin muestras reales, debe retornar listas vacias.
        expect(kernel.onReadCapturedFrequencies?.call(), isEmpty);
        expect(kernel.onReadCapturedAmplitudes?.call(), isEmpty);

        // 2. Una muestra real capturada desde telemetryBus no se multiplica a 10 ni usa 0.85.
        pitchService.onRmsLevelChanged?.call(0.31);
        pitchService.onPitchDetected?.call(440.0);
        await tester.pump(const Duration(milliseconds: 16));

        final List<double> singleFreqs =
            kernel.onReadCapturedFrequencies?.call() ?? <double>[];
        final List<double> singleAmps =
            kernel.onReadCapturedAmplitudes?.call() ?? <double>[];
        expect(singleFreqs.length, equals(1));
        expect(singleAmps.length, equals(1));
        expect(singleFreqs.single, closeTo(440.0, 0.001));
        expect(singleAmps.single, closeTo(0.31, 0.001));
        expect(singleAmps.single, isNot(closeTo(0.85, 0.001)));

        // 3. Superar capacidad del ring buffer (40 muestras) mantiene cota <= 32 y valores reales.
        for (int i = 0; i < 40; i++) {
          final double rms = 0.12 + (i % 8) * 0.06;
          final double f0 = 261.63 + i * 1.5;
          pitchService.onRmsLevelChanged?.call(rms);
          pitchService.onPitchDetected?.call(f0);
          await tester.pump(const Duration(milliseconds: 16));
        }

        final List<double> ringFreqs =
            kernel.onReadCapturedFrequencies?.call() ?? <double>[];
        final List<double> ringAmps =
            kernel.onReadCapturedAmplitudes?.call() ?? <double>[];

        expect(ringFreqs.length, equals(32));
        expect(ringAmps.length, equals(32));
        expect(ringFreqs.first, closeTo(261.63 + 8 * 1.5, 0.001));
        expect(ringFreqs.last, closeTo(261.63 + 39 * 1.5, 0.001));
        expect(ringAmps.last, closeTo(0.12 + (39 % 8) * 0.06, 0.001));
        expect(
          ringAmps.every((double a) => (a - 0.85).abs() < 0.0001),
          isFalse,
        );

        // Expirar temporizador de silencio de 350ms y verificar que no se inyecta 0.0 al ring buffer.
        await tester.pump(const Duration(milliseconds: 400));
        expect(kernel.onReadCapturedFrequencies?.call().length, equals(32));
        expect(
          kernel.onReadCapturedFrequencies?.call().every((double f) => f > 0.0),
          isTrue,
        );
      },
    );
  });
}
