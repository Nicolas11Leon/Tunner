import 'package:flutter/material.dart';
import '../../molecules/studio_tree_view.dart';
import '../../molecules/studio_command_prompt_bar.dart';
import '../../molecules/studio_workspace_tab_bar.dart';

class StudioDesktopShellProps {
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

  const StudioDesktopShellProps({
    required this.appTitle,
    required this.appVersion,
    required this.currentBreadcrumb,
    required this.navigationSections,
    required this.activeItemId,
    required this.currentTabIndex,
    required this.activeView,
    required this.secondaryView,
    required this.sidebarFooter,
    required this.onOpenSearch,
    required this.onOpenShortcuts,
    required this.onOpenSettings,
    required this.onOpenMasterConsole,
    required this.onOpenAutomations,
    required this.onOpenCustomizations,
    required this.customStatusItems,
    required this.onCommandSubmitted,
    required this.promptSuggestions,
    required this.onOpenHelp,
    required this.isRecording,
    required this.onToggleRecording,
    required this.engineName,
    required this.onMenuNewScore,
    required this.onMenuImportFile,
    required this.onMenuNewPreset,
    required this.onMenuSaveWorkspace,
    required this.onMenuSaveAs,
    required this.onMenuExport,
    required this.onMenuOpenWorkspaceInExplorer,
    required this.onMenuResetWorkspace,
    required this.onMenuToggleRack,
    required this.onNavigateToTabIndex,
    required this.onOpenSpectrogram,
    required this.customSidebarExplorer,
    required this.initialSidebarMode,
    required this.bufferLatencyLabel,
    required this.initialCommandPromptVisible,
    required this.initialInspectorVisible,
    required this.rightInspectorContent,
    required this.a4Hz,
    required this.tempoBpm,
    required this.activeInstrumentName,
    required this.activeTabId,
    required this.audioStatusLabel,
    required this.isAudioEngineActive,
    this.workspaceTabWrapper,
  });
}

class StudioDesktopShellController {
  double sidebarWidth = 260.0;
  bool isSidebarVisible = true;
  bool isDualSplitActive = false;
  double dualSplitRatio = 0.50;
  String sidebarMode;
  bool isCommandPromptVisible;
  bool isInspectorVisible;
  bool isInspectorLevel2Expanded = false;
  final void Function(VoidCallback) updateState;

  StudioDesktopShellController({
    required this.sidebarMode,
    required this.isCommandPromptVisible,
    required this.isInspectorVisible,
    required this.updateState,
  });

  void toggleSidebar() {
    updateState(() {
      isSidebarVisible = !isSidebarVisible;
    });
  }

  void toggleDualSplit() {
    updateState(() {
      isDualSplitActive = !isDualSplitActive;
    });
  }

  void toggleInspector() {
    updateState(() {
      isInspectorVisible = !isInspectorVisible;
    });
  }

  void toggleCommandPromptBar() {
    updateState(() {
      isCommandPromptVisible = !isCommandPromptVisible;
    });
  }

  void onResizeSidebar(double delta) {
    updateState(() {
      sidebarWidth = (sidebarWidth + delta).clamp(180.0, 520.0);
    });
  }

  void onResizeSplit(double delta, double totalWidth) {
    if (totalWidth <= 0) return;
    updateState(() {
      final deltaRatio = delta / totalWidth;
      dualSplitRatio = (dualSplitRatio + deltaRatio).clamp(0.20, 0.80);
    });
  }
}
