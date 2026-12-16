import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_shortcuts.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_snapshots.dart';
import 'package:tunner/features/navigation/presentation/studio_keyboard_intents.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _GuardCoverageMetronome implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

void main() {
  testWidgets('every guarded global shortcut yields to focused text input', (
    tester,
  ) async {
    final viewModel = TunerViewModel(
      metronomeService: _GuardCoverageMetronome(),
    );
    addTearDown(viewModel.dispose);
    viewModel.createWorkspaceScore(
      title: 'Shortcut guard coverage',
      bpm: 80,
      timeSignature: TimeSignature.commonTime44,
      initialMeasures: 4,
    );

    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    late MainShellContext shell;
    late BuildContext actionContext;
    late Map<Type, Action<Intent>> actions;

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
              actions = MainShellShortcuts(
                shell,
                MainShellFileActions(shell),
              ).buildGlobalActions();
              return Actions(
                actions: actions,
                child: Builder(
                  builder: (innerContext) {
                    actionContext = innerContext;
                    return Scaffold(body: TextField(focusNode: focusNode));
                  },
                ),
              );
            },
          ),
        ),
      ),
    );

    final guardedIntents =
        <Intent>{
          ...MainShellShortcuts.globalShortcuts.values,
          ...MainShellShortcuts.djShortcuts.values,
        }.where((intent) {
          return actions[intent.runtimeType] is GuardedShortcutAction<Intent>;
        });
    expect(guardedIntents, isNotEmpty);
    for (final intent in guardedIntents) {
      expect(actions[intent.runtimeType]!.isEnabled(intent), isTrue);
    }

    focusNode.requestFocus();
    await tester.pump();
    for (final intent in guardedIntents) {
      expect(actions[intent.runtimeType]!.isEnabled(intent), isFalse);
    }

    focusNode.unfocus();
    await tester.pump();
    expect(
      actions[IncrementBpmIntent]!.isEnabled(const IncrementBpmIntent(1)),
      isTrue,
    );

    void invoke<T extends Intent>(T intent) =>
        Actions.invoke(actionContext, intent);

    viewModel.selectMeasure(0);
    invoke(const NudgeMeasureForwardIntent());
    expect(viewModel.currentMeasureIndex, 1);
    invoke(const FocusTunerIntent());
    expect(shell.currentIndex, 1);
    invoke(const FocusScoreIntent());
    expect(shell.currentIndex, 4);
    invoke(const FocusLessonsIntent());
    expect(shell.currentIndex, 2);
    invoke(const SwitchTabIntent(3));
    expect(shell.currentIndex, 3);
    invoke(const PanicMuteIntent());
    invoke(const ToggleTerminalIntent());
    expect(shell.isTerminalOpen, isTrue);
  });
}
