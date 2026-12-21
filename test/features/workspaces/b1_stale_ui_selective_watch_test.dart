import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/design_system/studio_design_system.dart';
import 'package:tunner/features/audio_synthesizer/data/audio_synthesizer_service.dart';
import 'package:tunner/features/navigation/presentation/home_dashboard_screen.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_screen.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/workspaces/domain/workspace_type.dart';
import 'package:tunner/features/workspaces/presentation/learning_practice_workspace_view.dart';
import 'package:tunner/features/workspaces/presentation/production_acoustic_lab_workspace_view.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

/// Regresión B1 (PR #399): las vistas leen estado propio del ViewModel y deben
/// reconstruirse cuando ese estado cambia (antes quedaban obsoletas).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TunerViewModel vm;

  setUp(() {
    vm = TunerViewModel(
      pitchService: _FakePitchService(),
      audioSynthesizerService: AudioSynthesizerService(
        audioEngine: MemoryStudioAudioEngine(),
      ),
      seedDefaults: true,
    );
  });

  tearDown(() => vm.dispose());

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
  }

  Widget host(Widget child) => MaterialApp(
    home: ChangeNotifierProvider<TunerViewModel>.value(
      value: vm,
      child: Scaffold(body: child),
    ),
  );

  Widget learning() => host(
    LearningPracticeWorkspaceView(
      viewModel: vm,
      palette: TunnerThemePalette.obsidianStudio,
      onOpenInstrumentModal: () {},
    ),
  );

  Widget production() => host(
    SingleChildScrollView(
      child: ProductionAcousticLabWorkspaceView(
        viewModel: vm,
        palette: TunnerThemePalette.obsidianStudio,
        onOpenMixerModal: () {},
      ),
    ),
  );

  group('Aprender (LearningPracticeWorkspaceView)', () {
    testWidgets('muta bpm y el texto visible cambia', (tester) async {
      tallView(tester);
      await tester.pumpWidget(learning());
      await tester.pump(const Duration(milliseconds: 50));

      final before = vm.bpm;
      expect(find.text('$before BPM'), findsOneWidget);
      vm.incrementBpm();
      await tester.pump();
      expect(find.text('${before + 1} BPM'), findsOneWidget);
      expect(find.text('$before BPM'), findsNothing);
    });

    testWidgets('muta isPracticeMode y el chip muestra Evaluando', (
      tester,
    ) async {
      tallView(tester);
      await tester.pumpWidget(learning());
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('Evaluando'), findsNothing);
      vm.togglePracticeMode();
      await tester.pump();
      expect(find.textContaining('Evaluando'), findsOneWidget);
    });

    testWidgets('dentro de TunerScreen (workspace Aprender) bpm se actualiza', (
      tester,
    ) async {
      tallView(tester);
      vm.setDisplayMode(AppDisplayMode.conservatoryPro);
      vm.setWorkspace(WorkspaceType.learning);
      await tester.pumpWidget(host(const TunerScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      final before = vm.bpm;
      expect(find.text('$before BPM'), findsOneWidget);
      vm.incrementBpm();
      await tester.pump();
      expect(find.text('${before + 1} BPM'), findsOneWidget);
    });
  });

  group('Producción (ProductionAcousticLabWorkspaceView)', () {
    testWidgets('muta referencePitch y el texto en Hz cambia', (tester) async {
      tallView(tester);
      await tester.pumpWidget(production());
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('440.0 Hz'), findsOneWidget);
      vm.setReferencePitch(442.0);
      await tester.pump();
      expect(find.text('442.0 Hz'), findsOneWidget);
      expect(find.text('440.0 Hz'), findsNothing);
    });

    testWidgets('muta isAutoTuneActive y el indicador pasa de OFF a ACTIVO', (
      tester,
    ) async {
      tallView(tester);
      await tester.pumpWidget(production());
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('OFF'), findsOneWidget);
      expect(find.text('ACTIVO'), findsNothing);
      vm.toggleAutoTune();
      await tester.pump();
      expect(find.text('ACTIVO'), findsOneWidget);
    });
  });

  group('Dashboard (HomeDashboardScreen)', () {
    testWidgets('muta referencePitch y las etiquetas A4 cambian', (
      tester,
    ) async {
      tallView(tester);
      await tester.pumpWidget(
        host(HomeDashboardScreen(onNavigateToTab: (_) {})),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('A4: 440 HZ'), findsOneWidget);
      expect(find.text('A4=440HZ'), findsOneWidget);
      vm.setReferencePitch(442.0);
      await tester.pump();
      expect(find.text('A4: 442 HZ'), findsOneWidget);
      expect(find.text('A4=442HZ'), findsOneWidget);
    });
  });
}
