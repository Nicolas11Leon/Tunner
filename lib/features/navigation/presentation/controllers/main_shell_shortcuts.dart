import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../tuner_viewmodel.dart';
import '../studio_keyboard_intents.dart';
import '../../../ear_training/presentation/blind_ear_trainer_modal.dart';
import '../../../chord_analyzer/presentation/chord_analyzer_modal.dart';
import '../../../guided_lessons/presentation/task_quick_jump_modal.dart';
import '../../../song_library/presentation/studio_assets_modals.dart';
import 'main_shell_context.dart';
import 'main_shell_file_actions.dart';
import 'main_shell_snapshots.dart';

class MainShellShortcuts {
  final MainShellContext ctx;
  final MainShellFileActions fileActions;

  const MainShellShortcuts(this.ctx, this.fileActions);

  static final Map<ShortcutActivator, Intent>
  djShortcuts = Map<ShortcutActivator, Intent>.unmodifiable(<
    ShortcutActivator,
    Intent
  >{
    // En modo DJ Pro, aislamos el teclado para que todas las teclas de mezcla
    // se transmitan al motor DJ sin ser secuestradas por el transporte global.
    const SingleActivator(LogicalKeyboardKey.keyK, control: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.keyF, control: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.slash, shift: true):
        const OpenShortcutsGuideIntent(),
    const SingleActivator(LogicalKeyboardKey.f1):
        const OpenShortcutsGuideIntent(),
    const SingleActivator(LogicalKeyboardKey.f12): const ToggleTerminalIntent(),
    const SingleActivator(LogicalKeyboardKey.backquote, control: true):
        const ToggleTerminalIntent(),
    const SingleActivator(LogicalKeyboardKey.keyS, control: true):
        const SaveSessionIntent(),
    const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
        const SaveSessionIntent(),
    const SingleActivator(LogicalKeyboardKey.keyO, control: true):
        const OpenFileIntent(),
    const SingleActivator(LogicalKeyboardKey.keyO, meta: true):
        const OpenFileIntent(),
    const SingleActivator(LogicalKeyboardKey.keyB, control: true):
        const ToggleSidebarIntent(),
    const SingleActivator(LogicalKeyboardKey.keyB, meta: true):
        const ToggleSidebarIntent(),
    const SingleActivator(LogicalKeyboardKey.keyD, control: true, shift: true):
        const ToggleDualSplitIntent(),
    const SingleActivator(LogicalKeyboardKey.keyD, meta: true, shift: true):
        const ToggleDualSplitIntent(),
    const SingleActivator(LogicalKeyboardKey.digit1, alt: true):
        const SwitchTabIntent(0),
    const SingleActivator(LogicalKeyboardKey.digit2, alt: true):
        const SwitchTabIntent(1),
    const SingleActivator(LogicalKeyboardKey.digit3, alt: true):
        const SwitchTabIntent(2),
    const SingleActivator(LogicalKeyboardKey.digit4, alt: true):
        const SwitchTabIntent(3),
    const SingleActivator(LogicalKeyboardKey.digit5, alt: true):
        const SwitchTabIntent(4),
    const SingleActivator(LogicalKeyboardKey.digit6, alt: true):
        const SwitchTabIntent(5),
    const SingleActivator(LogicalKeyboardKey.f2): const SwitchTabIntent(1),
    const SingleActivator(LogicalKeyboardKey.f3): const SwitchTabIntent(2),
    const SingleActivator(LogicalKeyboardKey.f4): const SwitchTabIntent(3),
    const SingleActivator(LogicalKeyboardKey.f5): const SwitchTabIntent(4),
    const SingleActivator(LogicalKeyboardKey.f6): const SwitchTabIntent(5),
  });

  static final Map<ShortcutActivator, Intent>
  globalShortcuts = Map<ShortcutActivator, Intent>.unmodifiable(<
    ShortcutActivator,
    Intent
  >{
    // Transporte Universal (Ableton / Logic / Pro Tools)
    const SingleActivator(LogicalKeyboardKey.space): const TogglePlayIntent(),
    const SingleActivator(LogicalKeyboardKey.enter):
        const RewindToStartIntent(),
    const SingleActivator(LogicalKeyboardKey.numpadEnter):
        const RewindToStartIntent(),
    const SingleActivator(LogicalKeyboardKey.keyC):
        const ToggleCycleLoopIntent(),
    const SingleActivator(LogicalKeyboardKey.comma):
        const NudgeMeasureBackIntent(),
    const SingleActivator(LogicalKeyboardKey.period):
        const NudgeMeasureForwardIntent(),

    // Grabación y Tap Tempo
    const SingleActivator(LogicalKeyboardKey.keyR): const ToggleRecordIntent(),
    const SingleActivator(LogicalKeyboardKey.keyT): const TapTempoIntent(),
    const SingleActivator(LogicalKeyboardKey.keyB): const TapTempoIntent(),

    // Incremento y decremento fino de tempo
    const SingleActivator(LogicalKeyboardKey.bracketRight):
        const IncrementBpmIntent(1),
    const SingleActivator(LogicalKeyboardKey.bracketLeft):
        const DecrementBpmIntent(1),
    const SingleActivator(LogicalKeyboardKey.bracketRight, shift: true):
        const IncrementBpmIntent(5),
    const SingleActivator(LogicalKeyboardKey.bracketLeft, shift: true):
        const DecrementBpmIntent(5),

    // Herramientas directas (Single Key Select)
    const SingleActivator(LogicalKeyboardKey.keyA): const FocusTunerIntent(),
    const SingleActivator(LogicalKeyboardKey.keyM):
        const FocusMetronomeIntent(),
    const SingleActivator(LogicalKeyboardKey.keyS): const FocusScoreIntent(),
    const SingleActivator(LogicalKeyboardKey.keyL): const FocusLessonsIntent(),
    const SingleActivator(LogicalKeyboardKey.digit0): const PanicMuteIntent(),

    // Calibración de Hz
    const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
        const CalibrateReferencePitchIntent(1.0),
    const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true):
        const CalibrateReferencePitchIntent(-1.0),

    // Modales de sistema y búsqueda global (Cmd+K y Cmd+F)
    const SingleActivator(LogicalKeyboardKey.keyK, control: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.keyF, control: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
        const OpenCommandPaletteIntent(),
    const SingleActivator(LogicalKeyboardKey.keyI, control: true):
        const OpenInstrumentSelectorIntent(),
    const SingleActivator(LogicalKeyboardKey.keyI, meta: true):
        const OpenInstrumentSelectorIntent(),
    const SingleActivator(LogicalKeyboardKey.keyI, control: true, shift: true):
        const OpenMasterConsoleIntent(),
    const SingleActivator(LogicalKeyboardKey.keyI, meta: true, shift: true):
        const OpenMasterConsoleIntent(),
    const SingleActivator(LogicalKeyboardKey.slash, shift: true):
        const OpenShortcutsGuideIntent(),
    const SingleActivator(LogicalKeyboardKey.f1):
        const OpenShortcutsGuideIntent(),
    const SingleActivator(LogicalKeyboardKey.f12): const ToggleTerminalIntent(),
    const SingleActivator(LogicalKeyboardKey.backquote, control: true):
        const ToggleTerminalIntent(),
    const SingleActivator(LogicalKeyboardKey.keyE, shift: true):
        const OpenEarTrainerIntent(),
    const SingleActivator(LogicalKeyboardKey.keyC, shift: true):
        const OpenChordAnalyzerIntent(),
    const SingleActivator(LogicalKeyboardKey.keyJ): const JumpToTaskIntent(),
    const SingleActivator(LogicalKeyboardKey.keyJ, control: true):
        const JumpToTaskIntent(),
    const SingleActivator(LogicalKeyboardKey.keyJ, meta: true):
        const JumpToTaskIntent(),

    // Atajos de gestión de archivos y DAW
    const SingleActivator(LogicalKeyboardKey.keyS, control: true):
        const SaveSessionIntent(),
    const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
        const SaveSessionIntent(),
    const SingleActivator(LogicalKeyboardKey.keyO, control: true):
        const OpenFileIntent(),
    const SingleActivator(LogicalKeyboardKey.keyO, meta: true):
        const OpenFileIntent(),
    const SingleActivator(LogicalKeyboardKey.keyN, control: true):
        const NewProjectIntent(),
    const SingleActivator(LogicalKeyboardKey.keyN, meta: true):
        const NewProjectIntent(),
    const SingleActivator(LogicalKeyboardKey.keyB, control: true):
        const ToggleSidebarIntent(),
    const SingleActivator(LogicalKeyboardKey.keyB, meta: true):
        const ToggleSidebarIntent(),
    const SingleActivator(LogicalKeyboardKey.keyD, control: true, shift: true):
        const ToggleDualSplitIntent(),
    const SingleActivator(LogicalKeyboardKey.keyD, meta: true, shift: true):
        const ToggleDualSplitIntent(),

    // Pestañas directas
    const SingleActivator(LogicalKeyboardKey.digit1): const SwitchTabIntent(0),
    const SingleActivator(LogicalKeyboardKey.digit2): const SwitchTabIntent(1),
    const SingleActivator(LogicalKeyboardKey.digit3): const SwitchTabIntent(2),
    const SingleActivator(LogicalKeyboardKey.digit4): const SwitchTabIntent(3),
    const SingleActivator(LogicalKeyboardKey.digit5): const SwitchTabIntent(4),
    const SingleActivator(LogicalKeyboardKey.digit6): const SwitchTabIntent(5),

    // Pestañas Alt+1..6 y F2..F6
    const SingleActivator(LogicalKeyboardKey.digit1, alt: true):
        const SwitchTabIntent(0),
    const SingleActivator(LogicalKeyboardKey.digit2, alt: true):
        const SwitchTabIntent(1),
    const SingleActivator(LogicalKeyboardKey.digit3, alt: true):
        const SwitchTabIntent(2),
    const SingleActivator(LogicalKeyboardKey.digit4, alt: true):
        const SwitchTabIntent(3),
    const SingleActivator(LogicalKeyboardKey.digit5, alt: true):
        const SwitchTabIntent(4),
    const SingleActivator(LogicalKeyboardKey.digit6, alt: true):
        const SwitchTabIntent(5),
    const SingleActivator(LogicalKeyboardKey.f2): const SwitchTabIntent(1),
    const SingleActivator(LogicalKeyboardKey.f3): const SwitchTabIntent(2),
    const SingleActivator(LogicalKeyboardKey.f4): const SwitchTabIntent(3),
    const SingleActivator(LogicalKeyboardKey.f5): const SwitchTabIntent(4),
    const SingleActivator(LogicalKeyboardKey.f6): const SwitchTabIntent(5),
  });

  Map<Type, Action<Intent>> buildGlobalActions() {
    return <Type, Action<Intent>>{
      TogglePlayIntent: GuardedShortcutAction<TogglePlayIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          ctx.context.read<TunerViewModel>().toggleMetronome();
          return null;
        },
      ),
      RewindToStartIntent: GuardedShortcutAction<RewindToStartIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          final vm = ctx.context.read<TunerViewModel>();
          vm.resetSongState();
          vm.selectMeasure(0);
          return null;
        },
      ),
      ToggleCycleLoopIntent: GuardedShortcutAction<ToggleCycleLoopIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          ctx.context.read<TunerViewModel>().togglePracticeMode();
          return null;
        },
      ),
      NudgeMeasureBackIntent: GuardedShortcutAction<NudgeMeasureBackIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          ctx.context.read<TunerViewModel>().previousMeasure();
          return null;
        },
      ),
      NudgeMeasureForwardIntent:
          GuardedShortcutAction<NudgeMeasureForwardIntent>(
            isEnabledCheck: () => !fileActions.isTextInputFocused(),
            onInvokeAction: (_) {
              ctx.context.read<TunerViewModel>().nextMeasure();
              return null;
            },
          ),
      ToggleRecordIntent: GuardedShortcutAction<ToggleRecordIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          final vm = ctx.context.read<TunerViewModel>();
          if (vm.isAudioRecording) {
            unawaited(vm.stopPracticeRecording());
          } else {
            unawaited(vm.startPracticeRecording());
          }
          return null;
        },
      ),
      TapTempoIntent: GuardedShortcutAction<TapTempoIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          ctx.context.read<TunerViewModel>().recordTapTempo();
          return null;
        },
      ),
      IncrementBpmIntent: GuardedShortcutAction<IncrementBpmIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (intent) {
          ctx.context.read<TunerViewModel>().incrementBpm(intent.step);
          return null;
        },
      ),
      DecrementBpmIntent: GuardedShortcutAction<DecrementBpmIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (intent) {
          ctx.context.read<TunerViewModel>().decrementBpm(intent.step);
          return null;
        },
      ),
      CalibrateReferencePitchIntent:
          CallbackAction<CalibrateReferencePitchIntent>(
            onInvoke: (intent) {
              final vm = ctx.context.read<TunerViewModel>();
              vm.setReferencePitch(vm.referencePitch + intent.deltaHz);
              return null;
            },
          ),
      PanicMuteIntent: GuardedShortcutAction<PanicMuteIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          final vm = ctx.context.read<TunerViewModel>();
          if (vm.isMetronomeActive) vm.toggleMetronome();
          if (vm.isRecording) {
            unawaited(vm.stopPracticeRecording());
          }
          return null;
        },
      ),
      FocusTunerIntent: GuardedShortcutAction<FocusTunerIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          fileActions.navigateToTab(1);
          return null;
        },
      ),
      FocusMetronomeIntent: GuardedShortcutAction<FocusMetronomeIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          ctx.context.read<TunerViewModel>().toggleMetronome();
          return null;
        },
      ),
      FocusScoreIntent: GuardedShortcutAction<FocusScoreIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          fileActions.navigateToTab(4);
          return null;
        },
      ),
      FocusLessonsIntent: GuardedShortcutAction<FocusLessonsIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          fileActions.navigateToTab(2);
          return null;
        },
      ),
      OpenInstrumentSelectorIntent:
          CallbackAction<OpenInstrumentSelectorIntent>(
            onInvoke: (_) {
              fileActions.openInstrumentSelector(
                ctx.context.read<TunerViewModel>(),
              );
              return null;
            },
          ),
      OpenMasterConsoleIntent: CallbackAction<OpenMasterConsoleIntent>(
        onInvoke: (_) {
          fileActions.openMasterConsole();
          return null;
        },
      ),
      OpenCommandPaletteIntent: CallbackAction<OpenCommandPaletteIntent>(
        onInvoke: (_) {
          fileActions.openCommandPalette(ctx.context.read<TunerViewModel>());
          return null;
        },
      ),
      OpenShortcutsGuideIntent: GuardedShortcutAction<OpenShortcutsGuideIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          fileActions.openShortcutsGuide(ctx.context.read<TunerViewModel>());
          return null;
        },
      ),
      ToggleTerminalIntent: CallbackAction<ToggleTerminalIntent>(
        onInvoke: (_) {
          ctx.updateState(() => ctx.isTerminalOpen = !ctx.isTerminalOpen);
          return null;
        },
      ),
      OpenEarTrainerIntent: GuardedShortcutAction<OpenEarTrainerIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) => BlindEarTrainerModal.show(
          ctx.context,
          ctx.context.read<TunerViewModel>(),
        ),
      ),
      OpenChordAnalyzerIntent: GuardedShortcutAction<OpenChordAnalyzerIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) => ChordAnalyzerModal.show(
          ctx.context,
          ctx.context.read<TunerViewModel>(),
        ),
      ),
      JumpToTaskIntent: GuardedShortcutAction<JumpToTaskIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          final vm = ctx.context.read<TunerViewModel>();
          unawaited(
            TaskQuickJumpModal.show(
              context: ctx.context,
              palette: vm.currentPalette,
              onTaskSelected: (task) {
                vm.startPedagogicalTask(task);
                fileActions.navigateToTab(2);
                ScaffoldMessenger.of(ctx.context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Tarea iniciada: ${task.code.formatted} - ${task.title}',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          );
          return null;
        },
      ),
      SwitchTabIntent: GuardedShortcutAction<SwitchTabIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (intent) {
          fileActions.navigateToTab(intent.tabIndex);
          return null;
        },
      ),
      SaveSessionIntent: GuardedShortcutAction<SaveSessionIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) async {
          final vm = ctx.context.read<TunerViewModel>();
          final messenger = ScaffoldMessenger.of(ctx.context);
          try {
            await vm.savePersistedState();
            messenger.showSnackBar(
              const SnackBar(
                content: Text(
                  'Sesión de trabajo guardada correctamente en almacenamiento local.',
                ),
                duration: Duration(seconds: 2),
              ),
            );
          } catch (e) {
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Error al guardar sesión en almacenamiento local: $e',
                ),
                duration: Duration(seconds: 3),
              ),
            );
          }
          return null;
        },
      ),
      OpenFileIntent: GuardedShortcutAction<OpenFileIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          unawaited(
            StudioAssetsModals.showImportScoreDialog(
              context: ctx.context,
              viewModel: ctx.context.read<TunerViewModel>(),
              onNavigateToTab: fileActions.navigateToTab,
            ),
          );
          return null;
        },
      ),
      NewProjectIntent: GuardedShortcutAction<NewProjectIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          unawaited(
            StudioAssetsModals.showNewScoreDialog(
              context: ctx.context,
              viewModel: ctx.context.read<TunerViewModel>(),
              onNavigateToTab: fileActions.navigateToTab,
            ),
          );
          return null;
        },
      ),
      ToggleSidebarIntent: GuardedShortcutAction<ToggleSidebarIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          ctx.desktopShellKey.currentState?.toggleSidebar();
          return null;
        },
      ),
      ToggleDualSplitIntent: GuardedShortcutAction<ToggleDualSplitIntent>(
        isEnabledCheck: () => !fileActions.isTextInputFocused(),
        onInvokeAction: (_) {
          ctx.desktopShellKey.currentState?.toggleDualSplit();
          return null;
        },
      ),
    };
  }
}
