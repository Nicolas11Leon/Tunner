import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/audio_synthesizer_service.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/navigation/presentation/pro_command_palette_modal.dart';
import 'package:tunner/features/navigation/presentation/studio_command_catalog_builder.dart';
import 'package:tunner/features/metronome/presentation/tap_tempo_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _PitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _CommandViewModel extends TunerViewModel {
  _CommandViewModel({required super.audioSynthesizerService})
    : super(pitchService: _PitchService(), seedDefaults: true);

  bool failSave = false;

  @override
  Future<void> savePersistedState() {
    if (failSave) return Future<void>.error(StateError('disk unavailable'));
    return super.savePersistedState();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CommandViewModel viewModel;
  late ModularRackViewModel rackViewModel;
  late MediaVaultViewModel mediaVaultViewModel;
  late List<CommandItem> commands;
  late final MemoryStudioAudioEngine audioEngine = MemoryStudioAudioEngine();
  final messengerKey = GlobalKey<ScaffoldMessengerState>();
  final callbackCounts = <String, int>{};
  final navigatedTabs = <int>[];

  CommandItem command(String id) =>
      commands.firstWhere((item) => item.id == id);

  setUp(() {
    callbackCounts.clear();
    navigatedTabs.clear();
    viewModel = _CommandViewModel(
      audioSynthesizerService: AudioSynthesizerService(
        audioEngine: audioEngine,
      ),
    );
    rackViewModel = ModularRackViewModel();
    mediaVaultViewModel = MediaVaultViewModel();
  });

  tearDown(() {
    mediaVaultViewModel.dispose();
    rackViewModel.dispose();
    viewModel.dispose();
  });

  Future<void> mountCatalog(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              void count(String callback) {
                callbackCounts.update(
                  callback,
                  (value) => value + 1,
                  ifAbsent: () => 1,
                );
              }

              commands = StudioCommandCatalogBuilder.build(
                context: context,
                viewModel: viewModel,
                modularRackViewModel: rackViewModel,
                mediaVaultViewModel: mediaVaultViewModel,
                onNavigateToTab: navigatedTabs.add,
                onOpenInstrumentSelector: () => count('instrument'),
                onToggleSidebar: () => count('sidebar'),
                onToggleDualSplit: () => count('split'),
                onToggleTerminal: () => count('terminal'),
                onOpenShortcutsGuide: () => count('shortcuts'),
                onOpenMasterConsole: () => count('master_console'),
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('dispatches transport, practice, tempo and navigation commands', (
    tester,
  ) async {
    await mountCatalog(tester);

    final originalBpm = viewModel.bpm;
    command('bpm_plus').onSelect();
    expect(viewModel.bpm, originalBpm + 1);
    command('bpm_minus').onSelect();
    expect(viewModel.bpm, originalBpm);

    command('toggle_loop').onSelect();
    expect(viewModel.isPracticeMode, isTrue);
    command('toggle_loop').onSelect();
    expect(viewModel.isPracticeMode, isFalse);

    command('nudge_next').onSelect();
    expect(viewModel.currentMeasureIndex, 1);
    command('nudge_prev').onSelect();
    expect(viewModel.currentMeasureIndex, 0);
    command('rewind_start').onSelect();
    expect(viewModel.currentMeasureIndex, 0);

    for (final id in [
      'tab_home',
      'tab_tuner',
      'tab_learning',
      'tab_studio',
      'tab_library',
      'tab_dj',
    ]) {
      command(id).onSelect();
    }
    expect(navigatedTabs, [0, 1, 2, 3, 4, 5]);

    command('select_instrument').onSelect();
    command('toggle_sidebar').onSelect();
    command('toggle_dual_split').onSelect();
    command('toggle_terminal').onSelect();
    command('open_shortcuts').onSelect();
    command('open_matrix').onSelect();
    expect(callbackCounts, {
      'instrument': 1,
      'sidebar': 1,
      'split': 1,
      'terminal': 1,
      'shortcuts': 1,
      'master_console': 1,
    });
  });

  testWidgets('records both recording states and the panic mute action', (
    tester,
  ) async {
    await mountCatalog(tester);

    expect(viewModel.isAudioRecording, isFalse);
    command('toggle_record').onSelect();
    await tester.pump();
    expect(viewModel.isAudioRecording, isTrue);

    command('toggle_record').onSelect();
    await tester.pump();
    expect(viewModel.isAudioRecording, isFalse);

    command('toggle_metro').onSelect();
    await tester.pump();
    command('panic_mute').onSelect();
    await tester.pump();
    expect(viewModel.isMetronomeActive, isFalse);
  });

  testWidgets('shows success and failure feedback for session save', (
    tester,
  ) async {
    await mountCatalog(tester);

    command('save_session').onSelect();
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Espacio de trabajo guardado correctamente en almacenamiento local.',
      ),
      findsOneWidget,
    );
    messengerKey.currentState!.hideCurrentSnackBar();
    await tester.pumpAndSettle();

    viewModel.failSave = true;
    command('save_session').onSelect();
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Error al guardar espacio de trabajo: Bad state: disk unavailable',
      ),
      findsOneWidget,
    );
  });

  testWidgets('opens and dismisses the Tap Tempo action', (tester) async {
    await mountCatalog(tester);

    command('tap_tempo').onSelect();
    await tester.pumpAndSettle();
    expect(find.byType(TapTempoModal), findsOneWidget);

    Navigator.of(tester.element(find.byType(TapTempoModal))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(TapTempoModal), findsNothing);
  });
}
