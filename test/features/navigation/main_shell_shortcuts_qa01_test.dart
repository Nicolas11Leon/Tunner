import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_shortcuts.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/navigation/presentation/studio_keyboard_intents.dart';

class _ShortcutMetronome implements IMetronomeService {
  int starts = 0;
  int stops = 0;

  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {
    starts++;
  }

  @override
  Future<void> stop() async {
    stops++;
  }
}

void main() {
  test('global and DJ shortcut maps expose their intended key routes', () {
    final global = MainShellShortcuts.globalShortcuts;
    final dj = MainShellShortcuts.djShortcuts;

    expect(global, isNotEmpty);
    expect(dj, isNotEmpty);
    expect(global.values.whereType<TogglePlayIntent>(), hasLength(1));
    expect(global.values.whereType<OpenEarTrainerIntent>(), hasLength(1));
    expect(global.values.whereType<OpenChordAnalyzerIntent>(), hasLength(1));
    expect(
      global.values.whereType<SwitchTabIntent>(),
      hasLength(greaterThan(5)),
    );
    expect(dj.values.whereType<SwitchTabIntent>(), hasLength(11));
    expect(
      dj.keys.any(
        (key) => key == const SingleActivator(LogicalKeyboardKey.f12),
      ),
      isTrue,
    );
    expect(
      global.keys.any(
        (key) => key == const SingleActivator(LogicalKeyboardKey.space),
      ),
      isTrue,
    );
  });

  testWidgets(
    'global actions dispatch, guard focused text, and update shell state',
    (tester) async {
      final metronome = _ShortcutMetronome();
      final viewModel = TunerViewModel(metronomeService: metronome);
      addTearDown(viewModel.dispose);
      viewModel.createWorkspaceScore(
        title: 'Keyboard actions',
        bpm: 75,
        timeSignature: TimeSignature.commonTime44,
        initialMeasures: 4,
      );
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      late MainShellContext shell;
      late BuildContext actionContext;
      late Map<Type, Action<Intent>> actions;
      var masterConsoleOpened = false;
      await tester.pumpWidget(
        ChangeNotifierProvider<TunerViewModel>.value(
          value: viewModel,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                shell = MainShellContext(
                  getContext: () => context,
                  isMounted: () => true,
                  updateState: (callback) => callback(),
                )..currentIndex = 0;
                shell.onOpenMasterConsoleModal = () {
                  masterConsoleOpened = true;
                };
                actions = MainShellShortcuts(
                  shell,
                  MainShellFileActions(shell),
                ).buildGlobalActions();
                return Actions(
                  actions: actions,
                  child: Builder(
                    builder: (actionBuildContext) {
                      actionContext = actionBuildContext;
                      return Scaffold(body: TextField(focusNode: focusNode));
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );

      void invoke<T extends Intent>(T intent) =>
          Actions.invoke(actionContext, intent);

      final guarded = actions[IncrementBpmIntent]!;
      expect(guarded.isEnabled(const IncrementBpmIntent(5)), isTrue);
      final initialBpm = viewModel.bpm;
      invoke(const IncrementBpmIntent(5));
      expect(viewModel.bpm, initialBpm + 5);
      invoke(const DecrementBpmIntent(3));
      expect(viewModel.bpm, initialBpm + 2);

      invoke(const CalibrateReferencePitchIntent(1));
      expect(viewModel.referencePitch, 441);
      invoke(const ToggleCycleLoopIntent());
      expect(viewModel.isPracticeMode, isTrue);

      viewModel.selectMeasure(2);
      invoke(const NudgeMeasureBackIntent());
      expect(viewModel.currentMeasureIndex, 1);
      invoke(const RewindToStartIntent());
      expect(viewModel.currentMeasureIndex, 0);

      invoke(const SwitchTabIntent(4));
      expect(shell.currentIndex, 4);
      invoke(const FocusLessonsIntent());
      expect(shell.currentIndex, 2);
      invoke(const ToggleTerminalIntent());
      expect(shell.isTerminalOpen, isTrue);
      invoke(const ToggleTerminalIntent());
      expect(shell.isTerminalOpen, isFalse);
      invoke(const OpenMasterConsoleIntent());
      expect(masterConsoleOpened, isTrue);
      invoke(const ToggleSidebarIntent());
      invoke(const ToggleDualSplitIntent());

      focusNode.requestFocus();
      await tester.pump();
      expect(guarded.isEnabled(const IncrementBpmIntent(1)), isFalse);
      focusNode.unfocus();
      await tester.pump();
      expect(guarded.isEnabled(const IncrementBpmIntent(1)), isTrue);
    },
  );
}
