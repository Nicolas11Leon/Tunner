import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/instrument/data/instrument_transposition_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';
import 'package:tunner/features/practice_evaluator/data/practice_evaluator_service.dart';
import 'package:tunner/features/practice_recorder/domain/practice_recording_entity.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recording_player_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

import '../../helpers/icon_accessibility.dart';
import 'mock_recorder_services.dart';

class _StubPitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _StubMetronomeService implements IMetronomeService {
  @override
  void Function(int p1)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

class _ThrowingPlaybackService extends MockAudioPlaybackService {
  @override
  Future<void> play(String filePath) async {
    throw const FileSystemException(
      'Archivo no encontrado',
      '/missing/take.wav',
    );
  }
}

TunerViewModel _createViewModel({
  required MockAudioPlaybackService playbackService,
  PracticeRecordingEntity? initialRecording,
}) {
  final settings = initialRecording == null
      ? AppUserSettingsEntity.defaultSettings
      : AppUserSettingsEntity.defaultSettings.copyWith(
          recordingHistory: [initialRecording],
        );

  return TunerViewModel(
    pitchService: _StubPitchService(),
    metronomeService: _StubMetronomeService(),
    evaluatorService: const PracticeEvaluatorService(),
    transpositionService: const InstrumentTranspositionService(),
    recorderService: MockPracticeRecorderService(),
    playbackService: playbackService,
    persistenceService: MemoryPersistenceService(settings),
    seedDefaults: false,
  );
}

Widget _buildPlayerHost(TunerViewModel viewModel) {
  return ChangeNotifierProvider<TunerViewModel>.value(
    value: viewModel,
    child: const MaterialApp(
      home: Scaffold(body: PracticeRecordingPlayerModal()),
    ),
  );
}

StudioIconId _playPauseIconId(WidgetTester tester) {
  final icon = tester.widget<StudioIcon>(
    find.descendant(
      of: find.byKey(const Key('play_pause_take_button')),
      matching: find.byType(StudioIcon),
    ),
  );
  return icon.id;
}

Container _speedPillContainer(WidgetTester tester, String label) {
  return tester.widget<Container>(
    find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
  );
}

Text _speedPillText(WidgetTester tester, String label) {
  return tester.widget<Text>(find.text(label));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UX-039 Reactive PracticeRecordingPlayerModal', () {
    testWidgets(
      'immediately updates play/pause icon, elapsed time, waveform progress, and speed pills',
      (tester) async {
        final mockPlayback = MockAudioPlaybackService();
        final recording = PracticeRecordingEntity(
          id: 'rec_ux_039',
          filePath: '/tmp/ux_039_take.wav',
          recordedAt: DateTime(2026, 12, 20, 10, 30),
          duration: const Duration(seconds: 20),
          songTitle: 'Escala Mayor',
          bpm: 96,
          waveformPeaks: const [0.2, 0.5, 0.9, 0.6, 0.3],
        );

        final viewModel = _createViewModel(
          playbackService: mockPlayback,
          initialRecording: recording,
        );
        addTearDown(viewModel.dispose);
        await tester.runAsync(() => viewModel.isInitialized);

        await tester.pumpWidget(_buildPlayerHost(viewModel));
        await tester.pump();

        final palette = viewModel.currentPalette;

        // Estado inicial
        expect(_playPauseIconId(tester), StudioIconId.transportPlay);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('playback_elapsed_time')))
              .data,
          '00:00',
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('playback_total_duration')))
              .data,
          '00:20',
        );
        expect(
          (_speedPillContainer(tester, '1.0x').decoration as BoxDecoration)
              .color,
          palette.primaryAccent,
        );
        expect(
          _speedPillText(tester, '1.0x').style?.fontWeight,
          FontWeight.bold,
        );
        expect(
          (_speedPillContainer(tester, '0.75x').decoration as BoxDecoration)
              .color,
          palette.cardBackground,
        );
        expect(find.byKey(const Key('playback_error_banner')), findsNothing);

        final initialPainter = tester
            .widget<CustomPaint>(
              find.byKey(const Key('playback_waveform_paint')),
            )
            .painter!;

        // 1. Iniciar reproducción -> icono cambia inmediatamente a Pausa
        await tester.tap(find.byKey(const Key('play_pause_take_button')));
        await tester.pump();

        expect(viewModel.isPlayingAudio, isTrue);
        expect(_playPauseIconId(tester), StudioIconId.transportPause);

        // 2. Emitir progreso de reproducción -> tiempo y CustomPainter se repintan
        mockPlayback.emitPosition(const Duration(seconds: 7));
        await tester.pump();
        await tester.pump();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('playback_elapsed_time')))
              .data,
          '00:07',
        );
        final midPainter = tester
            .widget<CustomPaint>(
              find.byKey(const Key('playback_waveform_paint')),
            )
            .painter!;
        expect(identical(initialPainter, midPainter), isFalse);
        expect(midPainter.shouldRepaint(initialPainter), isTrue);

        // 3. Emitir nuevo progreso -> vuelve a repintar forma de onda y reloj
        mockPlayback.emitPosition(const Duration(seconds: 15));
        await tester.pump();
        await tester.pump();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('playback_elapsed_time')))
              .data,
          '00:15',
        );
        final latePainter = tester
            .widget<CustomPaint>(
              find.byKey(const Key('playback_waveform_paint')),
            )
            .painter!;
        expect(identical(midPainter, latePainter), isFalse);
        expect(latePainter.shouldRepaint(midPainter), isTrue);

        // 4. Cambiar velocidad a 0.75x y 1.25x -> píldoras se actualizan inmediatamente
        await tester.tap(find.text('0.75x'));
        await tester.pump();

        expect(viewModel.playbackSpeed, 0.75);
        expect(
          (_speedPillContainer(tester, '0.75x').decoration as BoxDecoration)
              .color,
          palette.primaryAccent,
        );
        expect(
          _speedPillText(tester, '0.75x').style?.fontWeight,
          FontWeight.bold,
        );
        expect(
          (_speedPillContainer(tester, '1.0x').decoration as BoxDecoration)
              .color,
          palette.cardBackground,
        );
        expect(
          _speedPillText(tester, '1.0x').style?.fontWeight,
          FontWeight.w500,
        );

        await tester.tap(find.text('1.25x'));
        await tester.pump();

        expect(viewModel.playbackSpeed, 1.25);
        expect(
          (_speedPillContainer(tester, '1.25x').decoration as BoxDecoration)
              .color,
          palette.primaryAccent,
        );
        expect(
          _speedPillText(tester, '1.25x').style?.fontWeight,
          FontWeight.bold,
        );
        expect(
          (_speedPillContainer(tester, '0.75x').decoration as BoxDecoration)
              .color,
          palette.cardBackground,
        );

        // 5. Pausar y completar -> icono regresa inmediatamente a Play y tiempo a 00:00
        await tester.tap(find.byKey(const Key('play_pause_take_button')));
        await tester.pump();
        expect(viewModel.isPlayingAudio, isFalse);
        expect(_playPauseIconId(tester), StudioIconId.transportPlay);

        await tester.tap(find.byKey(const Key('play_pause_take_button')));
        await tester.pump();
        expect(_playPauseIconId(tester), StudioIconId.transportPause);

        mockPlayback.emitComplete();
        await tester.pump();
        await tester.pump();

        expect(viewModel.isPlayingAudio, isFalse);
        expect(_playPauseIconId(tester), StudioIconId.transportPlay);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('playback_elapsed_time')))
              .data,
          '00:00',
        );
      },
    );

    testWidgets(
      'updates total duration reactively from playbackDuration when recording duration is zero',
      (tester) async {
        final mockPlayback = MockAudioPlaybackService()
          ..currentDuration = const Duration(seconds: 42);
        final recording = PracticeRecordingEntity(
          id: 'rec_dynamic_dur',
          filePath: '/tmp/dynamic_dur.wav',
          recordedAt: DateTime(2026, 12, 20, 10, 45),
          duration: Duration.zero,
          songTitle: 'Toma Sin Metadato',
          bpm: 100,
        );

        final viewModel = _createViewModel(
          playbackService: mockPlayback,
          initialRecording: recording,
        );
        addTearDown(viewModel.dispose);
        await tester.runAsync(() => viewModel.isInitialized);

        await tester.pumpWidget(_buildPlayerHost(viewModel));
        await tester.pump();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('playback_total_duration')))
              .data,
          '00:00',
        );

        await tester.tap(find.byKey(const Key('play_pause_take_button')));
        await tester.pump();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('playback_total_duration')))
              .data,
          '00:42',
        );
      },
    );

    testWidgets(
      'surfaces visible playback error when playback throws or file path is missing',
      (tester) async {
        final throwingPlayback = _ThrowingPlaybackService();
        final missingTake = PracticeRecordingEntity(
          id: 'rec_missing_file',
          filePath: '/missing/take.wav',
          recordedAt: DateTime(2026, 12, 20, 11, 0),
          duration: const Duration(seconds: 10),
          songTitle: 'Toma Perdida',
          bpm: 120,
        );

        final viewModel = _createViewModel(
          playbackService: throwingPlayback,
          initialRecording: missingTake,
        );
        addTearDown(viewModel.dispose);
        await tester.runAsync(() => viewModel.isInitialized);

        await tester.pumpWidget(_buildPlayerHost(viewModel));
        await tester.pump();

        await tester.tap(find.byKey(const Key('play_pause_take_button')));
        await tester.pump();

        expect(viewModel.isPlayingAudio, isFalse);
        expect(_playPauseIconId(tester), StudioIconId.transportPlay);
        expect(find.byKey(const Key('playback_error_banner')), findsOneWidget);
        expect(find.textContaining('Archivo no encontrado'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('dismiss_playback_error_button')),
        );
        await tester.pump();
        expect(find.byKey(const Key('playback_error_banner')), findsNothing);

        // Ahora probar ruta vacía sin servicio que lance excepción
        final emptyPathViewModel = _createViewModel(
          playbackService: MockAudioPlaybackService(),
          initialRecording: missingTake.copyWith(filePath: '   '),
        );
        addTearDown(emptyPathViewModel.dispose);
        await tester.runAsync(() => emptyPathViewModel.isInitialized);

        await tester.pumpWidget(_buildPlayerHost(emptyPathViewModel));
        await tester.pump();

        await tester.tap(find.byKey(const Key('play_pause_take_button')));
        await tester.pump();

        expect(emptyPathViewModel.isPlayingAudio, isFalse);
        expect(find.byKey(const Key('playback_error_banner')), findsOneWidget);
        expect(
          find.textContaining('No existe un archivo de audio válido'),
          findsOneWidget,
        );
      },
    );

    for (final palette in const [
      TunnerThemePalette.obsidianStudio,
      TunnerThemePalette.nordicFrost,
    ]) {
      testWidgets(
        'playback error icons are readable, named and reachable by keyboard in ${palette.id} (#1530)',
        (tester) async {
          final semantics = tester.ensureSemantics();
          final viewModel = _createViewModel(
            playbackService: _ThrowingPlaybackService(),
            initialRecording: PracticeRecordingEntity(
              id: 'rec_missing_file',
              filePath: '/missing/take.wav',
              recordedAt: DateTime(2026, 12, 20, 11, 0),
              duration: const Duration(seconds: 10),
              songTitle: 'Toma Perdida',
              bpm: 120,
            ),
          );
          addTearDown(viewModel.dispose);
          await tester.runAsync(() => viewModel.isInitialized);
          viewModel.setPalette(palette);
          await tester.pumpWidget(_buildPlayerHost(viewModel));
          await tester.pump();
          await tester.tap(find.byKey(const Key('play_pause_take_button')));
          await tester.pump();
          await loadRealIcons(tester);

          final banner = find.byKey(const Key('playback_error_banner'));
          final dismiss = find.byKey(
            const Key('dismiss_playback_error_button'),
          );
          final icons = find.descendant(
            of: banner,
            matching: find.byType(StudioIcon),
          );
          expect(tester.widgetList<StudioIcon>(icons).map((icon) => icon.id), [
            StudioIconId.uiError,
            StudioIconId.uiClose,
          ]);
          for (final icon in [icons.first, icons.last]) {
            expect(
              await paintedIconContrast(tester, icon),
              greaterThanOrEqualTo(minimumIconContrast),
            );
          }
          expect(
            tester.getSemantics(dismiss),
            isSemantics(
              tooltip: 'Cerrar aviso',
              isButton: true,
              isEnabled: true,
              isFocusable: true,
              hasTapAction: true,
            ),
          );
          expect(unnamedImages(tester), isEmpty);

          Focus.of(tester.element(icons.last)).requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(banner, findsNothing);
          semantics.dispose();
        },
      );
    }
  });
}
