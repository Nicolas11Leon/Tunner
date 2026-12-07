import 'package:flutter/material.dart';
import '../studio_theme_provider.dart';
import '../molecules/studio_tree_view.dart';
import '../molecules/studio_command_prompt_bar.dart';
import '../molecules/studio_workspace_tab_bar.dart';
import 'studio_desktop_shell/studio_desktop_shell_controller.dart';
import 'studio_desktop_shell/studio_desktop_top_bar.dart';
import 'studio_desktop_shell/studio_desktop_workspace_area.dart';

class StudioDesktopAppShell extends StatefulWidget {
  final String appTitle;
  final String appVersion;
  final String currentBreadcrumb;
  final List<StudioTreeSection> navigationSections;
  final String activeItemId;
  final int currentTabIndex;
  final Widget activeView;
  final Widget? secondaryView;
  final Widget? sidebarFooter;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenShortcuts;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenMasterConsole;
  final VoidCallback? onOpenAutomations;
  final VoidCallback? onOpenCustomizations;
  final List<Widget>? customStatusItems;
  final ValueChanged<String>? onCommandSubmitted;
  final List<PromptSuggestion>? promptSuggestions;
  final VoidCallback? onOpenHelp;
  final bool isRecording;
  final VoidCallback? onToggleRecording;
  final String engineName;
  final VoidCallback? onMenuNewScore;
  final VoidCallback? onMenuImportFile;
  final VoidCallback? onMenuNewPreset;
  final VoidCallback? onMenuSaveWorkspace;
  final VoidCallback? onMenuSaveAs;
  final VoidCallback? onMenuExport;
  final VoidCallback? onMenuOpenWorkspaceInExplorer;
  final VoidCallback? onMenuResetWorkspace;
  final VoidCallback? onMenuToggleRack;
  final ValueChanged<int>? onNavigateToTabIndex;
  final VoidCallback? onOpenSpectrogram;
  final Widget? customSidebarExplorer;
  final String initialSidebarMode;
  final String? bufferLatencyLabel;
  final bool initialCommandPromptVisible;
  final bool initialInspectorVisible;
  final Widget? rightInspectorContent;
  final double a4Hz;
  final double tempoBpm;
  final String activeInstrumentName;
  final String? activeTabId;
  final String? audioStatusLabel;
  final bool isAudioEngineActive;
  final StudioWorkspaceTabWrapper? workspaceTabWrapper;

  const StudioDesktopAppShell({
    super.key,
    this.appTitle = 'Tunner',
    this.appVersion = 'v1.0.0',
    required this.currentBreadcrumb,
    required this.navigationSections,
    required this.activeItemId,
    this.currentTabIndex = 0,
    required this.activeView,
    this.secondaryView,
    this.sidebarFooter,
    required this.onOpenSearch,
    required this.onOpenShortcuts,
    this.onOpenSettings,
    this.onOpenMasterConsole,
    this.onOpenAutomations,
    this.onOpenCustomizations,
    this.customStatusItems,
    this.onCommandSubmitted,
    this.promptSuggestions,
    this.onOpenHelp,
    this.isRecording = false,
    this.onToggleRecording,
    this.engineName = 'Tartini DSP 2.1',
    this.bufferLatencyLabel,
    this.onMenuNewScore,
    this.onMenuImportFile,
    this.onMenuNewPreset,
    this.onMenuSaveWorkspace,
    this.onMenuSaveAs,
    this.onMenuExport,
    this.onMenuOpenWorkspaceInExplorer,
    this.onMenuResetWorkspace,
    this.onMenuToggleRack,
    this.onNavigateToTabIndex,
    this.onOpenSpectrogram,
    this.customSidebarExplorer,
    this.initialSidebarMode = 'tools',
    this.initialCommandPromptVisible = true,
    this.initialInspectorVisible = false,
    this.rightInspectorContent,
    this.a4Hz = 440.0,
    this.tempoBpm = 120.0,
    this.activeInstrumentName = 'Cromático Universal (A0-C8)',
    this.activeTabId,
    this.audioStatusLabel,
    this.isAudioEngineActive = true,
    this.workspaceTabWrapper,
  });

  @override
  State<StudioDesktopAppShell> createState() => StudioDesktopAppShellState();
}

class StudioDesktopAppShellState extends State<StudioDesktopAppShell> {
  late final StudioDesktopShellController _ctrl;

  bool get isCommandPromptVisible => _ctrl.isCommandPromptVisible;
  bool get isInspectorVisible => _ctrl.isInspectorVisible;

  void toggleSidebar() => _ctrl.toggleSidebar();
  void toggleDualSplit() => _ctrl.toggleDualSplit();
  void toggleInspector() => _ctrl.toggleInspector();
  void toggleCommandPromptBar() => _ctrl.toggleCommandPromptBar();

  @override
  void initState() {
    super.initState();
    _ctrl = StudioDesktopShellController(
      sidebarMode: widget.initialSidebarMode,
      isCommandPromptVisible: widget.initialCommandPromptVisible,
      isInspectorVisible: widget.initialInspectorVisible,
      updateState: _updateState,
    );
  }

  void _updateState(VoidCallback fn) {
    if (mounted) {
      setState(fn);
    }
  }

  StudioDesktopShellProps _buildProps() => StudioDesktopShellProps(
    appTitle: widget.appTitle,
    appVersion: widget.appVersion,
    currentBreadcrumb: widget.currentBreadcrumb,
    navigationSections: widget.navigationSections,
    activeItemId: widget.activeItemId,
    currentTabIndex: widget.currentTabIndex,
    activeView: widget.activeView,
    secondaryView: widget.secondaryView,
    sidebarFooter: widget.sidebarFooter,
    onOpenSearch: widget.onOpenSearch,
    onOpenShortcuts: widget.onOpenShortcuts,
    onOpenSettings: widget.onOpenSettings,
    onOpenMasterConsole: widget.onOpenMasterConsole,
    onOpenAutomations: widget.onOpenAutomations,
    onOpenCustomizations: widget.onOpenCustomizations,
    customStatusItems: widget.customStatusItems,
    onCommandSubmitted: widget.onCommandSubmitted,
    promptSuggestions: widget.promptSuggestions,
    onOpenHelp: widget.onOpenHelp,
    isRecording: widget.isRecording,
    onToggleRecording: widget.onToggleRecording,
    engineName: widget.engineName,
    onMenuNewScore: widget.onMenuNewScore,
    onMenuImportFile: widget.onMenuImportFile,
    onMenuNewPreset: widget.onMenuNewPreset,
    onMenuSaveWorkspace: widget.onMenuSaveWorkspace,
    onMenuSaveAs: widget.onMenuSaveAs,
    onMenuExport: widget.onMenuExport,
    onMenuOpenWorkspaceInExplorer: widget.onMenuOpenWorkspaceInExplorer,
    onMenuResetWorkspace: widget.onMenuResetWorkspace,
    onMenuToggleRack: widget.onMenuToggleRack,
    onNavigateToTabIndex: widget.onNavigateToTabIndex,
    onOpenSpectrogram: widget.onOpenSpectrogram,
    customSidebarExplorer: widget.customSidebarExplorer,
    initialSidebarMode: widget.initialSidebarMode,
    bufferLatencyLabel: widget.bufferLatencyLabel,
    initialCommandPromptVisible: widget.initialCommandPromptVisible,
    initialInspectorVisible: widget.initialInspectorVisible,
    rightInspectorContent: widget.rightInspectorContent,
    a4Hz: widget.a4Hz,
    tempoBpm: widget.tempoBpm,
    activeInstrumentName: widget.activeInstrumentName,
    activeTabId: widget.activeTabId,
    audioStatusLabel: widget.audioStatusLabel,
    isAudioEngineActive: widget.isAudioEngineActive,
    workspaceTabWrapper: widget.workspaceTabWrapper,
  );

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final props = _buildProps();
    final topBar = StudioDesktopTopBar(_ctrl, props);
    final workspaceArea = StudioDesktopWorkspaceArea(_ctrl, props);

    return Scaffold(
      backgroundColor: tokens.canvasBackground,
      body: SafeArea(
        child: Column(
          children: [
            topBar.buildTopAppBar(context, tokens),
            workspaceArea.buildMainWorkspaceArea(context, tokens),
            workspaceArea.buildBottomStatusBar(context, tokens),
          ],
        ),
      ),
    );
  }
}
