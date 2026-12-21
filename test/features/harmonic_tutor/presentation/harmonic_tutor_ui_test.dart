import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/harmonic_tutor/domain/harmonic_role_entity.dart';
import 'package:tunner/features/harmonic_tutor/domain/just_intonation_calculator.dart';
import 'package:tunner/features/harmonic_tutor/presentation/harmonic_beat_gauge.dart';
import 'package:tunner/features/harmonic_tutor/presentation/harmonic_tutor_modal.dart';
import 'package:tunner/features/harmonic_tutor/presentation/harmonic_tutor_view_model.dart';

Widget createTestApp(HarmonicTutorViewModel viewModel) {
  return MaterialApp(
    home: Scaffold(
      body: HarmonicTutorModal(
        viewModel: viewModel,
        palette: TunnerThemePalette.obsidianStudio,
      ),
    ),
  );
}

void main() {
  late HarmonicTutorViewModel viewModel;

  setUp(() {
    viewModel = HarmonicTutorViewModel();
  });

  tearDown(() {
    viewModel.dispose();
  });

  group('HarmonicTutorModal UI & Interaction Tests', () {
    testWidgets(
      'Renders all initial widgets, gauge, drone button and simulation tools',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(createTestApp(viewModel));
        await tester.pump();

        expect(
          find.text('Tutor de Entonación Armónica Adaptativa'),
          findsOneWidget,
        );
        expect(find.byType(HarmonicBeatGauge), findsOneWidget);
        expect(
          find.byKey(const Key('toggle_harmonic_drone_btn')),
          findsOneWidget,
        );
        expect(find.text('Activar Dron Guía'), findsOneWidget);
        expect(
          find.byKey(const Key('harmonic_tutor_mic_toggle_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('sim_3rd_just_btn')), findsNothing);
        expect(find.byKey(const Key('sim_3rd_tempered_btn')), findsNothing);
        expect(find.byKey(const Key('sim_5th_just_btn')), findsNothing);
      },
    );

    testWidgets(
      'Tapping toggle_harmonic_drone_btn activates and deactivates reference drone',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(createTestApp(viewModel));
        await tester.pump();

        expect(viewModel.session.isDroneActive, isFalse);

        final droneBtn = find.byKey(const Key('toggle_harmonic_drone_btn'));
        await tester.tap(droneBtn);
        await tester.pump();

        expect(viewModel.session.isDroneActive, isTrue);
        expect(find.text('Dron Guía Activo'), findsOneWidget);

        await tester.tap(droneBtn);
        await tester.pump();

        expect(viewModel.session.isDroneActive, isFalse);
        expect(find.text('Activar Dron Guía'), findsOneWidget);
      },
    );

    testWidgets(
      'Live pitch pure Major Third achieves Zero Beat Lock (Consonancia Pura)',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(createTestApp(viewModel));
        await tester.pump();

        viewModel.onPitchDetected(viewModel.session.rootFrequency * 1.25);
        await tester.pump();

        expect(viewModel.session.activeAnalysis?.role, HarmonicRole.majorThird);
        expect(
          viewModel.session.activeAnalysis?.status,
          HarmonicLockStatus.pureConsonance,
        );
        expect(find.text('Consonancia Pura (Lock)'), findsOneWidget);
        expect(find.text('M3'), findsOneWidget);
      },
    );

    testWidgets(
      'Live pitch 12-TET Major Third triggers acoustic roughness status',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(createTestApp(viewModel));
        await tester.pump();

        viewModel.onPitchDetected(viewModel.session.rootFrequency * 1.259921);
        await tester.pump();

        expect(viewModel.session.activeAnalysis?.role, HarmonicRole.majorThird);
        expect(
          viewModel.session.activeAnalysis?.status,
          HarmonicLockStatus.roughness,
        );
        expect(find.text('Fricción Armónica'), findsOneWidget);
        expect(
          viewModel.session.activeAnalysis!.beatFrequencyHz,
          greaterThan(8.0),
        );
      },
    );

    testWidgets(
      'Selecting Re (D4) updates root note and frequency accurately',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(createTestApp(viewModel));
        await tester.pump();

        final reChip = find.text('Re (D4)');
        await tester.tap(reChip);
        await tester.pump();

        expect(viewModel.session.rootNoteName, 'Re (D4)');
        expect(viewModel.session.rootFrequency, closeTo(293.66, 0.01));
      },
    );

    testWidgets(
      'UX-104: Idle/silence state shows neutral prompt instead of fake Consonancia Pura (Lock)',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        var micActive = true;
        final micNotifier = ValueNotifier<bool>(true);
        addTearDown(micNotifier.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HarmonicTutorModal(
                viewModel: viewModel,
                palette: TunnerThemePalette.obsidianStudio,
                isMicrophoneActive: () => micActive,
                microphoneListenable: micNotifier,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(viewModel.session.activeAnalysis, isNull);
        expect(find.text('Consonancia Pura (Lock)'), findsNothing);
        expect(find.textContaining('Consonancia Pura'), findsNothing);
        expect(find.textContaining('261.63 Hz'), findsNothing);
        expect(find.text('Esperando tu nota...'), findsOneWidget);
        expect(find.text('Sin señal detectada'), findsOneWidget);
        expect(
          find.text('Microfono activo: escuchando señal...'),
          findsOneWidget,
        );
        final idleGauge = tester.widget<HarmonicBeatGauge>(
          find.byType(HarmonicBeatGauge),
        );
        expect(idleGauge.status, isNull);
        expect(tester.hasRunningAnimations, isFalse);

        // Real pitched audio arrives (pure Major Third over C4 = 327.0375 Hz)
        viewModel.onPitchDetected(viewModel.session.rootFrequency * 1.25);
        await tester.pump();

        expect(find.text('Consonancia Pura (Lock)'), findsOneWidget);
        expect(find.text('Esperando tu nota...'), findsNothing);
        expect(find.text('Microfono activo: 327.04 Hz'), findsOneWidget);
        final lockedGauge = tester.widget<HarmonicBeatGauge>(
          find.byType(HarmonicBeatGauge),
        );
        expect(lockedGauge.status, HarmonicLockStatus.pureConsonance);

        // Signal drops back to silence -> returns to neutral idle state
        viewModel.onPitchDetected(0.0);
        await tester.pump();

        expect(viewModel.session.activeAnalysis, isNull);
        expect(find.text('Consonancia Pura (Lock)'), findsNothing);
        expect(find.text('Esperando tu nota...'), findsOneWidget);
        expect(find.text('Sin señal detectada'), findsOneWidget);
        expect(
          find.text('Microfono activo: escuchando señal...'),
          findsOneWidget,
        );
      },
    );
  });
}
