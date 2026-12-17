import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/practice_recorder/domain/multitrack_session_entity.dart';
import 'package:tunner/features/vocal_autotune/domain/autotune_config_entity.dart';
import 'package:tunner/features/vocal_autotune/presentation/vocal_autotune_modal.dart';
import 'package:tunner/features/workspaces/presentation/production_acoustic_lab_workspace_view.dart';
import 'package:tunner/features/workspaces/presentation/learning_practice_workspace_view.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _FakeMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Vocal AutoTune Presentation & UI Tests', () {
    late TunerViewModel viewModel;
    late _FakePitchService fakePitchService;
    late _FakeMetroService fakeMetroService;

    setUp(() {
      fakePitchService = _FakePitchService();
      fakeMetroService = _FakeMetroService();

      viewModel = TunerViewModel(
        pitchService: fakePitchService,
        metronomeService: fakeMetroService,
      );
    });

    tearDown(() {
      viewModel.dispose();
    });

    Widget createTestApp(Widget child) {
      return MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: child,
          ),
        ),
      );
    }

    testWidgets('Renders VocalAutoTuneModal elements correctly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('vocal_autotune_modal')), findsOneWidget);
      expect(find.text('Vocal AutoTune & Corrección Tonal'), findsOneWidget);
      expect(find.byKey(const Key('autotune_master_toggle')), findsOneWidget);
      expect(find.byKey(const Key('preset_natural_studio')), findsOneWidget);
      expect(find.byKey(const Key('preset_hard_tune')), findsOneWidget);
      expect(find.byKey(const Key('retune_speed_slider')), findsOneWidget);
      expect(find.byKey(const Key('correction_amount_slider')), findsOneWidget);
    });

    testWidgets('Tapping master switch toggles isAutoTuneActive', (
      tester,
    ) async {
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump(const Duration(milliseconds: 100));

      expect(viewModel.isAutoTuneActive, isFalse);

      await tester.tap(find.byKey(const Key('autotune_master_toggle')));
      await tester.pump(const Duration(milliseconds: 100));

      expect(viewModel.isAutoTuneActive, isTrue);
      expect(find.text('MONITOR DE AFINACIÓN VOCAL EN VIVO'), findsOneWidget);

      await tester.tap(find.byKey(const Key('autotune_master_toggle')));
      await tester.pump(const Duration(milliseconds: 100));

      expect(viewModel.isAutoTuneActive, isFalse);
    });

    testWidgets('Tapping Hard Tune preset activates 0 ms retune speed', (
      tester,
    ) async {
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const Key('preset_hard_tune')));
      await tester.pump(const Duration(milliseconds: 100));

      expect(viewModel.autoTuneConfig.isEnabled, isTrue);
      expect(viewModel.autoTuneConfig.retuneSpeedMs, equals(0.0));
      expect(viewModel.autoTuneConfig.correctionAmount, equals(1.0));
    });

    testWidgets('Natural and Pop presets preserve the selected scale', (
      tester,
    ) async {
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump();
      await tester.tap(find.byKey(const Key('autotune_root_chip_4')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('preset_natural_studio')));
      await tester.pump();

      expect(viewModel.autoTuneConfig.scaleRoot, 4);
      expect(viewModel.autoTuneConfig.retuneSpeedMs, 35.0);
      expect(viewModel.autoTuneConfig.correctionAmount, 0.85);

      await tester.tap(find.byKey(const Key('preset_smooth_pop')));
      await tester.pump();
      expect(viewModel.autoTuneConfig.scaleRoot, 4);
      expect(viewModel.autoTuneConfig.retuneSpeedMs, 15.0);
      expect(viewModel.autoTuneConfig.correctionAmount, 0.95);
    });

    testWidgets('Scale chip and DSP sliders update their configuration', (
      tester,
    ) async {
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump();

      final blues = find.byKey(const Key('scale_type_blues'));
      await tester.ensureVisible(blues);
      await tester.tap(blues);
      await tester.pump();
      expect(viewModel.autoTuneConfig.scaleType.name, 'blues');
      expect(find.text('Escala Blues'), findsWidgets);

      final speed = find.byKey(const Key('retune_speed_slider'));
      await tester.ensureVisible(speed);
      await tester.drag(speed, const Offset(100, 0));
      await tester.pump();
      expect(viewModel.autoTuneConfig.retuneSpeedMs, greaterThan(0));

      final correction = find.byKey(const Key('correction_amount_slider'));
      await tester.ensureVisible(correction);
      await tester.drag(correction, const Offset(-100, 0));
      await tester.pump();
      expect(viewModel.autoTuneConfig.correctionAmount, lessThan(1.0));

      final mix = find.byKey(const Key('lead_vocal_mix_slider'));
      await tester.ensureVisible(mix);
      await tester.drag(mix, const Offset(-100, 0));
      await tester.pump();
      expect(viewModel.autoTuneConfig.leadVocalMix, lessThan(1.0));
    });

    testWidgets('Close button dismisses the AutoTune modal route', (
      tester,
    ) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<TunerViewModel>.value(
          value: viewModel,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const Dialog(child: VocalAutoTuneModal()),
                  ),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vocal_autotune_modal')), findsOneWidget);

      await tester.tap(find.byKey(const Key('close_autotune_modal_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vocal_autotune_modal')), findsNothing);
    });

    testWidgets('A/B bypass restores the previous wet mix', (tester) async {
      viewModel.updateAutoTuneConfig(
        const AutoTuneConfigEntity(isEnabled: true, leadVocalMix: 0.42),
      );
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump();

      final bypass = find.byKey(const Key('btn_autotune_ab_bypass_toggle'));
      expect(find.text('A/B: ESCUCHANDO AUTOTUNE (WET)'), findsOneWidget);

      await tester.tap(bypass);
      await tester.pump();
      expect(viewModel.autoTuneConfig.leadVocalMix, 0.0);
      expect(find.text('A/B: ESCUCHANDO ORIGINAL (DRY)'), findsOneWidget);

      await tester.tap(bypass);
      await tester.pump();
      expect(viewModel.autoTuneConfig.leadVocalMix, 0.42);
      expect(find.text('A/B: ESCUCHANDO AUTOTUNE (WET)'), findsOneWidget);
    });

    testWidgets('A/B bypass uses full wet mix when the prior mix is zero', (
      tester,
    ) async {
      viewModel.updateAutoTuneConfig(
        const AutoTuneConfigEntity(isEnabled: true, leadVocalMix: 0.0),
      );
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump();

      final bypass = find.byKey(const Key('btn_autotune_ab_bypass_toggle'));
      await tester.tap(bypass);
      await tester.pump();
      await tester.tap(bypass);
      await tester.pump();

      expect(viewModel.autoTuneConfig.leadVocalMix, 1.0);
      expect(find.text('A/B: ESCUCHANDO AUTOTUNE (WET)'), findsOneWidget);
    });

    testWidgets('Selecting a preset while bypassed applies its wet config', (
      tester,
    ) async {
      viewModel.updateAutoTuneConfig(
        const AutoTuneConfigEntity(isEnabled: true, leadVocalMix: 0.35),
      );
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump();

      await tester.tap(find.byKey(const Key('btn_autotune_ab_bypass_toggle')));
      await tester.pump();
      final hardTune = find.byKey(const Key('preset_hard_tune'));
      await tester.ensureVisible(hardTune);
      await tester.tap(hardTune);
      await tester.pump();

      expect(viewModel.autoTuneConfig.retuneSpeedMs, 0.0);
      expect(viewModel.autoTuneConfig.leadVocalMix, greaterThan(0.0));
      expect(find.text('A/B: ESCUCHANDO AUTOTUNE (WET)'), findsOneWidget);
    });

    testWidgets('Wet slider exits bypass when a positive mix is selected', (
      tester,
    ) async {
      viewModel.updateAutoTuneConfig(
        const AutoTuneConfigEntity(isEnabled: true, leadVocalMix: 0.42),
      );
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump();
      final bypass = find.byKey(const Key('btn_autotune_ab_bypass_toggle'));
      await tester.tap(bypass);
      await tester.pump();

      final mixSlider = find.byKey(const Key('lead_vocal_mix_slider'));
      await tester.ensureVisible(mixSlider);
      await tester.drag(mixSlider, const Offset(90, 0));
      await tester.pump();

      expect(viewModel.autoTuneConfig.leadVocalMix, greaterThan(0.0));
      expect(find.text('A/B: ESCUCHANDO AUTOTUNE (WET)'), findsOneWidget);
    });

    testWidgets('Formant preservation switch updates the DSP configuration', (
      tester,
    ) async {
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump();
      final formantSwitch = find.byKey(
        const Key('formant_preservation_switch'),
      );
      await tester.ensureVisible(formantSwitch);

      expect(viewModel.autoTuneConfig.formantPreservation, isTrue);
      await tester.tap(formantSwitch);
      await tester.pump();

      expect(viewModel.autoTuneConfig.formantPreservation, isFalse);
    });

    testWidgets('Tapping scale root chip updates scaleRoot to Re (D)', (
      tester,
    ) async {
      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump(const Duration(milliseconds: 100));

      // Chip index 2 is Re (D)
      await tester.tap(find.byKey(const Key('autotune_root_chip_2')));
      await tester.pump(const Duration(milliseconds: 100));

      expect(viewModel.autoTuneConfig.scaleRoot, equals(2));
      expect(viewModel.autoTuneConfig.rootNoteDisplayName, contains('Re'));
    });

    testWidgets('Post-production: Afinar button creates an autotuned take', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Add a dummy take with pitch samples to the multitrack session
      final take = PracticeTakeEntity(
        id: 'take_vocal_lead_01',
        name: 'Toma Voz Principal',
        timestamp: DateTime.now(),
        duration: const Duration(seconds: 5),
        filePath: '/tmp/take1.wav',
        pitchTrack: const [
          TimedPitchSample(
            timeMs: 0,
            frequencyHz: 445.0,
            centsDeviation: 19.5,
            targetNoteName: 'La4',
          ),
        ],
      );

      viewModel.addPracticeTake(take);
      viewModel.updateAutoTuneConfig(
        const AutoTuneConfigEntity(isEnabled: true),
      );

      await tester.pumpWidget(createTestApp(const VocalAutoTuneModal()));
      await tester.pump(const Duration(milliseconds: 100));

      final initialTakeCount = viewModel.multiTrackSession.takes.length;

      // Tap on the Afinar button for this take
      final afinarBtn = find.byKey(Key('autotune_take_btn_${take.id}'));
      expect(afinarBtn, findsOneWidget);

      await tester.tap(afinarBtn);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        viewModel.multiTrackSession.takes.length,
        equals(initialTakeCount + 1),
      );
      final tunedTake = viewModel.multiTrackSession.takes.last;
      expect(tunedTake.name, contains('AutoTuned'));
    });

    testWidgets(
      'ProductionAcousticLabWorkspaceView contains lab_vocal_autotune_card and opens modal',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ChangeNotifierProvider<TunerViewModel>.value(
                value: viewModel,
                child: SingleChildScrollView(
                  child: ProductionAcousticLabWorkspaceView(
                    viewModel: viewModel,
                    palette: TunnerThemePalette.obsidianStudio,
                    onOpenMixerModal: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        final cardFinder = find.byKey(const Key('lab_vocal_autotune_card'));
        expect(cardFinder, findsOneWidget);

        await tester.tap(cardFinder);
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('vocal_autotune_modal')), findsOneWidget);
      },
    );

    testWidgets(
      'LearningPracticeWorkspaceView contains open_vocal_autotune_chip and opens modal',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ChangeNotifierProvider<TunerViewModel>.value(
                value: viewModel,
                child: SingleChildScrollView(
                  child: LearningPracticeWorkspaceView(
                    viewModel: viewModel,
                    palette: TunnerThemePalette.obsidianStudio,
                    onOpenInstrumentModal: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        final chipFinder = find.byKey(const Key('open_vocal_autotune_chip'));
        expect(chipFinder, findsOneWidget);

        await tester.tap(chipFinder);
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('vocal_autotune_modal')), findsOneWidget);
      },
    );
  });
}
