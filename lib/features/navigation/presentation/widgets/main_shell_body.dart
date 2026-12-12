import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../tuner_viewmodel.dart';
import '../home_dashboard_screen.dart';
import '../../../tuner_screen.dart';
import '../../../workspaces/presentation/learning_practice_workspace_view.dart';
import '../../../modular_rack/presentation/modular_studio_rack_view.dart';
import '../../../workspaces/presentation/composition_notation_workspace_view.dart';
import '../quick_action_dock_widget.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../../core/drag_drop/presentation/spring_loaded_tab_target.dart';
import '../../../acoustic_lab/presentation/harmonic_spectrogram_modal.dart';
import '../../../song_library/presentation/studio_assets_modals.dart';
import '../../../dj_console/presentation/dj_studio_workstation_view.dart';
import '../modals/studio_automations_modal.dart';
import '../modals/studio_customizations_modal.dart';
import '../modals/studio_settings_modal.dart';
import '../../../../core/file_system/presentation/studio_vscode_explorer_widget.dart';
import '../../../../core/terminal/domain/tunner_os_command_entity.dart';
import '../../../../core/terminal/presentation/tunner_os_terminal_drawer.dart';
import '../../../tuner/presentation/stem_mixer_modal.dart';
import '../controllers/main_shell_context.dart';
import '../controllers/main_shell_file_actions.dart';
import '../controllers/main_shell_shortcuts.dart';
import '../controllers/main_shell_snapshots.dart';
import 'main_shell_inspector.dart';
import 'main_shell_navigation_tree.dart';
import 'lazy_indexed_stack.dart';

class MainShellBody {
  final MainShellContext ctx;
  final MainShellFileActions fileActions;
  final MainShellInspector inspector;
  final MainShellNavigationTree navTree;

  const MainShellBody(this.ctx, this.fileActions, this.inspector, this.navTree);

  StudioDragSessionController? _tryReadDragSessionController(
    BuildContext context,
  ) {
    try {
      return context.read<StudioDragSessionController>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  Widget buildShellBody(BuildContext context) {
    final TunerViewModel viewModel = context.read<TunerViewModel>();
    final StudioDragSessionController? dragSessionController =
        _tryReadDragSessionController(context);
    final TunnerThemePalette palette = context
        .select<TunerViewModel, TunnerThemePalette>(
          (TunerViewModel vm) => vm.currentPalette,
        );
    final double referencePitch = context.select<TunerViewModel, double>(
      (TunerViewModel vm) => vm.referencePitch,
    );
    final int bpm = context.select<TunerViewModel, int>(
      (TunerViewModel vm) => vm.bpm,
    );
    final bool isAudioRecording = context.select<TunerViewModel, bool>(
      (TunerViewModel vm) => vm.isAudioRecording,
    );
    final bool isRecording = context.select<TunerViewModel, bool>(
      (TunerViewModel vm) => vm.isRecording,
    );
    // Suscripcion discreta para mantener sincronizada la sugerencia /metro sin watch completo.
    context.select<TunerViewModel, bool>(
      (TunerViewModel vm) => vm.isMetronomeActive,
    );
    final InstrumentSnapshot activeInstrument = context
        .select<TunerViewModel, InstrumentSnapshot>(
          (TunerViewModel vm) =>
              InstrumentSnapshot.fromProfile(vm.activeInstrument),
        );
    final NavigationSectionListsSnapshot navLists = context
        .select<TunerViewModel, NavigationSectionListsSnapshot>(
          (TunerViewModel vm) =>
              NavigationSectionListsSnapshot.fromViewModel(vm),
        );

    final bool isDjActive = ctx.currentIndex == 5;
    final Map<ShortcutActivator, Intent> activeShortcuts = isDjActive
        ? MainShellShortcuts.djShortcuts
        : MainShellShortcuts.globalShortcuts;

    return Shortcuts(
      shortcuts: activeShortcuts,
      child: Actions(
        actions: ctx.globalActions,
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 900;
              final tokens = StudioThemeScope.of(context);

              final viewportContent = LazyIndexedStack(
                index: ctx.currentIndex,
                children: [
                  TickerMode(
                    enabled: 0 == ctx.currentIndex,
                    child: HomeDashboardScreen(
                      onNavigateToTab: fileActions.navigateToTab,
                      onOpenTerminal: () => ctx.updateState(
                        () => ctx.isTerminalOpen = !ctx.isTerminalOpen,
                      ),
                      onOpenUniversalCommandPalette: () =>
                          fileActions.openCommandPalette(viewModel),
                      onLoadDjTemplate: (deckId, songKey) {
                        ctx.djConsoleViewModel.loadCuratedSong(deckId, songKey);
                        ctx.djConsoleViewModel.syncDeckToBpm(deckId, 126.0);
                      },
                    ),
                  ),
                  TickerMode(
                    enabled: 1 == ctx.currentIndex,
                    child: const TunerScreen(),
                  ),
                  TickerMode(
                    enabled: 2 == ctx.currentIndex,
                    child: Selector<TunerViewModel, LearningTabSnapshot>(
                      selector: (_, TunerViewModel vm) =>
                          LearningTabSnapshot.fromViewModel(vm),
                      builder:
                          (BuildContext context, LearningTabSnapshot tab, _) {
                            return LearningPracticeWorkspaceView(
                              viewModel: viewModel,
                              palette: tab.palette,
                              onOpenInstrumentModal: () =>
                                  fileActions.openInstrumentSelector(viewModel),
                            );
                          },
                    ),
                  ),
                  TickerMode(
                    enabled: 3 == ctx.currentIndex,
                    child:
                        (ctx.currentIndex == 3 ||
                            ctx.modularRackViewModelOrNull != null)
                        ? ModularStudioRackView(
                            viewModel: ctx.modularRackViewModel,
                          )
                        : const SizedBox.shrink(),
                  ),
                  TickerMode(
                    enabled: 4 == ctx.currentIndex,
                    child: Selector<TunerViewModel, TunnerThemePalette>(
                      selector: (_, TunerViewModel vm) => vm.currentPalette,
                      builder:
                          (
                            BuildContext context,
                            TunnerThemePalette tabPalette,
                            _,
                          ) {
                            return CompositionNotationWorkspaceView(
                              viewModel: viewModel,
                              palette: tabPalette,
                              onOpenLibraryModal: () =>
                                  StudioAssetsModals.showImportScoreDialog(
                                    context: context,
                                    viewModel: viewModel,
                                    onNavigateToTab: fileActions.navigateToTab,
                                  ),
                              onOpenMixerModal: () =>
                                  StemMixerModal.show(context, viewModel),
                            );
                          },
                    ),
                  ),
                  TickerMode(
                    enabled: 5 == ctx.currentIndex,
                    child:
                        (ctx.currentIndex == 5 ||
                            ctx.djConsoleViewModelOrNull != null)
                        ? DjStudioWorkstationView(
                            viewModel: ctx.djConsoleViewModel,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              );

              if (isDesktop) {
                return Stack(
                  children: [
                    StudioDesktopAppShell(
                      key: ctx.desktopShellKey,
                      currentBreadcrumb: fileActions.buildCurrentBreadcrumb(),
                      a4Hz: referencePitch,
                      tempoBpm: bpm.toDouble(),
                      activeInstrumentName: activeInstrument.name,
                      activeTabId: StudioWorkspaceTabSpec
                          .canonicalTabs[ctx.currentIndex.clamp(
                            0,
                            StudioWorkspaceTabSpec.canonicalTabs.length - 1,
                          )]
                          .windowMenuTitle,
                      rightInspectorContent: inspector
                          .buildContextualRightInspectorContent(
                            context,
                            viewModel,
                            tokens,
                          ),
                      isAudioEngineActive: ctx
                          .getAudioMatrix()
                          .activeInputDevice
                          .id
                          .isNotEmpty,
                      bufferLatencyLabel: () {
                        final m = ctx.getAudioMatrix();
                        final latencyMs = (m.bufferSize / m.sampleRate * 1000.0)
                            .toStringAsFixed(1);
                        return 'BUFFER: ${m.bufferSize} • LATENCIA: $latencyMs ms (${(m.sampleRate / 1000).toStringAsFixed(1)} kHz)';
                      }(),
                      navigationSections: navTree.buildNavigationSections(
                        viewModel: viewModel,
                        palette: palette,
                        referencePitch: referencePitch,
                        bpm: bpm,
                        isRecording: isRecording,
                        navLists: navLists,
                      ),
                      activeItemId: fileActions.buildCurrentActiveItemId(),
                      currentTabIndex: ctx.currentIndex,
                      activeView: LayoutBuilder(
                        builder: (paneContext, paneConstraints) {
                          final mq = MediaQuery.of(paneContext);
                          return MediaQuery(
                            data: mq.copyWith(
                              size: Size(
                                paneConstraints.maxWidth,
                                paneConstraints.maxHeight,
                              ),
                            ),
                            child: viewportContent,
                          );
                        },
                      ),
                      secondaryView: ctx.currentIndex == 1
                          ? ModularStudioRackView(
                              viewModel: ctx.modularRackViewModel,
                            )
                          : ctx.currentIndex == 3
                          ? const TunerScreen()
                          : (ctx.modularRackViewModelOrNull == null
                                ? const SizedBox.shrink()
                                : ModularStudioRackView(
                                    viewModel: ctx.modularRackViewModel,
                                  )),
                      onOpenSearch: () =>
                          fileActions.openCommandPalette(viewModel),
                      onOpenShortcuts: () =>
                          fileActions.openShortcutsGuide(viewModel),
                      onOpenHelp: () =>
                          fileActions.openShortcutsGuide(viewModel),
                      onOpenAutomations: () =>
                          StudioAutomationsModal.show(context, viewModel),
                      onOpenCustomizations: () =>
                          StudioCustomizationsModal.show(context, viewModel),
                      onOpenSettings: () =>
                          StudioSettingsModal.show(context, viewModel),
                      onOpenMasterConsole: fileActions.openMasterConsole,
                      onMenuNewScore: () =>
                          StudioAssetsModals.showNewScoreDialog(
                            context: context,
                            viewModel: viewModel,
                            onNavigateToTab: fileActions.navigateToTab,
                          ),
                      onMenuImportFile: () =>
                          StudioAssetsModals.showImportScoreDialog(
                            context: context,
                            viewModel: viewModel,
                            onNavigateToTab: fileActions.navigateToTab,
                          ),
                      onMenuNewPreset: () =>
                          StudioAssetsModals.showNewTuningPresetDialog(
                            context: context,
                            viewModel: viewModel,
                          ),
                      onMenuSaveWorkspace: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await viewModel.savePersistedState();
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Espacio de trabajo guardado correctamente en almacenamiento local.',
                              ),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Error al guardar espacio de trabajo: $e',
                              ),
                              duration: Duration(seconds: 3),
                            ),
                          );
                        }
                      },
                      onMenuSaveAs: () => StudioAssetsModals.showSaveAsDialog(
                        context: context,
                        viewModel: viewModel,
                        fileSystemService: ctx.fileSystemService,
                      ),
                      onMenuExport: () => StudioAssetsModals.showExportDialog(
                        context: context,
                        viewModel: viewModel,
                        fileSystemService: ctx.fileSystemService,
                      ),
                      onMenuOpenWorkspaceInExplorer: () =>
                          ctx.fileSystemService.openInSystemExplorer('/'),
                      onMenuResetWorkspace: () => viewModel.resetSongState(),
                      onMenuToggleRack: () => fileActions.navigateToTab(3),
                      onNavigateToTabIndex: (idx) =>
                          fileActions.navigateToTab(idx),
                      workspaceTabWrapper: (tab, child) =>
                          SpringLoadedTabTarget(
                            key: Key(
                              'spring_loaded_workspace_tab_${tab.index}',
                            ),
                            tabIndex: tab.index,
                            isActive: tab.index == ctx.currentIndex,
                            sessionController: dragSessionController,
                            onActivateTab: () =>
                                fileActions.navigateToTab(tab.index),
                            child: child,
                          ),
                      onOpenSpectrogram: () =>
                          HarmonicSpectrogramModal.show(context),
                      promptSuggestions: fileActions.buildPromptSuggestions(
                        viewModel,
                      ),
                      onCommandSubmitted: (cmd) {
                        unawaited(
                          fileActions.handlePromptCommandSubmitted(cmd),
                        );
                      },
                      isRecording: isAudioRecording,
                      onToggleRecording: () {
                        if (viewModel.isAudioRecording) {
                          unawaited(viewModel.stopPracticeRecording());
                        } else {
                          unawaited(viewModel.startPracticeRecording());
                        }
                      },
                      customStatusItems: [
                        ctx.buildMasterMeterPill(fileActions.openMasterConsole),
                        Text(
                          'A4 = ${referencePitch.toInt()} Hz',
                          style: TextStyle(
                            color: palette.textMutedColor,
                            fontSize: 9.0,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'TEMPO: ${bpm.round()} BPM',
                          style: TextStyle(
                            color: palette.textMutedColor,
                            fontSize: 9.0,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'INSTRUMENTO: ${activeInstrument.name.toUpperCase()}',
                          style: TextStyle(
                            color: palette.primaryAccent,
                            fontSize: 9.0,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      sidebarFooter: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: palette.cardBackground,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: palette.primaryAccent.withValues(
                                    alpha: 0.3,
                                  ),
                                ),
                              ),
                              child: Text(
                                activeInstrument.clefSymbol,
                                style: TextStyle(
                                  color: palette.primaryAccent,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    activeInstrument.name,
                                    style: TextStyle(
                                      color: palette.textColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${activeInstrument.familyDisplayName} • ${activeInstrument.keyDisplayName}',
                                    style: TextStyle(
                                      color: palette.textMutedColor,
                                      fontSize: 9,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton(
                              onPressed: () =>
                                  fileActions.openInstrumentSelector(viewModel),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: palette.primaryAccent,
                                side: BorderSide(
                                  color: palette.primaryAccent.withValues(
                                    alpha: 0.3,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              child: const Text(
                                'Cambiar',
                                style: TextStyle(fontSize: 10),
                              ),
                            ),
                          ],
                        ),
                      ),
                      customSidebarExplorer: StudioVsCodeExplorerWidget(
                        service: ctx.fileSystemService,
                        fileGateway: ctx.platformFileGateway,
                        fileTileWrapper: navTree.wrapExplorerFileTile,
                        folderTileWrapper: navTree.wrapExplorerFolderTile,
                      ),
                    ),
                    if (ctx.isTerminalOpen)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: TunnerOsTerminalDrawer(
                          kernel: ctx.terminalKernel,
                          externalHistory:
                              List<TunnerOsCommandHistoryItem>.unmodifiable(
                                ctx.terminalExternalHistory,
                              ),
                          onClose: () =>
                              ctx.updateState(() => ctx.isTerminalOpen = false),
                        ),
                      ),
                  ],
                );
              }

              // Vista móvil / compacta
              return Stack(
                children: [
                  Scaffold(
                    backgroundColor: tokens.canvasBackground,
                    body: Stack(
                      children: [
                        viewportContent,
                        QuickActionDockWidget(
                          viewModel: viewModel,
                          palette: palette,
                          onOpenCommandPalette: () =>
                              fileActions.openCommandPalette(viewModel),
                          onOpenShortcutsGuide: () =>
                              fileActions.openShortcutsGuide(viewModel),
                          onOpenTunerTab: () => fileActions.navigateToTab(1),
                        ),
                      ],
                    ),
                    bottomNavigationBar: Container(
                      decoration: BoxDecoration(
                        color: tokens.panelBackground,
                        border: Border(
                          top: BorderSide(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                        ),
                      ),
                      child: NavigationBar(
                        selectedIndex: ctx.currentIndex.clamp(
                          0,
                          StudioWorkspaceTabSpec.canonicalTabs.length - 1,
                        ),
                        onDestinationSelected: fileActions.navigateToTab,
                        backgroundColor: tokens.panelBackground,
                        indicatorColor: tokens.elevatedSurface,
                        elevation: 0,
                        labelBehavior:
                            NavigationDestinationLabelBehavior.alwaysShow,
                        destinations: StudioWorkspaceTabSpec.canonicalTabs
                            .map(
                              (spec) => NavigationDestination(
                                key: Key(spec.navKey),
                                icon: SpringLoadedTabTarget(
                                  tabIndex: spec.index,
                                  isActive: spec.index == ctx.currentIndex,
                                  sessionController: dragSessionController,
                                  onActivateTab: () =>
                                      fileActions.navigateToTab(spec.index),
                                  child: StudioIcon(
                                    spec.iconId,
                                    size: 20,
                                    color: tokens.textMuted,
                                    tintCustomAsset: true,
                                  ),
                                ),
                                selectedIcon: StudioIcon(
                                  spec.iconId,
                                  size: 20,
                                  color: tokens.accentPrimary,
                                  tintCustomAsset: true,
                                ),
                                label: spec.mobileLabel,
                                tooltip:
                                    '${spec.mobileLabel} — ${spec.windowShortcut}',
                              ),
                            )
                            .toList(growable: false),
                      ),
                    ),
                  ),
                  if (ctx.isTerminalOpen)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: TunnerOsTerminalDrawer(
                        kernel: ctx.terminalKernel,
                        externalHistory:
                            List<TunnerOsCommandHistoryItem>.unmodifiable(
                              ctx.terminalExternalHistory,
                            ),
                        onClose: () =>
                            ctx.updateState(() => ctx.isTerminalOpen = false),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
