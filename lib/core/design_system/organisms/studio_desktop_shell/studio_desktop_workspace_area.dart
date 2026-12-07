import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../studio_design_tokens.dart';
import '../../atoms/studio_hairline.dart';
import '../../atoms/studio_status_led.dart';
import '../../atoms/studio_splitter.dart';
import '../../molecules/studio_tree_view.dart';
import '../../molecules/studio_command_prompt_bar.dart';
import '../../molecules/studio_workspace_tab_bar.dart';
import '../../molecules/studio_hover_info_view.dart';
import 'studio_desktop_inspector_prompt.dart';
import 'studio_desktop_shell_controller.dart';

class StudioDesktopWorkspaceArea {
  final StudioDesktopShellController ctrl;
  final StudioDesktopShellProps props;
  final StudioDesktopInspectorPrompt inspector;

  StudioDesktopWorkspaceArea(this.ctrl, this.props)
    : inspector = StudioDesktopInspectorPrompt(ctrl, props);

  Widget buildMainWorkspaceArea(
    BuildContext context,
    StudioDesignTokens tokens,
  ) {
    return Expanded(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxAllowedSidebarWidth = math
              .min(520.0, constraints.maxWidth - 200.0)
              .clamp(150.0, 520.0);
          final effectiveSidebarWidth = ctrl.sidebarWidth.clamp(
            150.0,
            maxAllowedSidebarWidth,
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Barra Lateral Izquierda (Ajustable con Splitter)
              if (ctrl.isSidebarVisible) ...[
                SizedBox(
                  width: effectiveSidebarWidth,
                  child: Container(
                    color: tokens.panelBackground,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Accesos directos superiores de nivel de sistema
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.0,
                            vertical: 6.0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              inspector.buildSidebarUtilityItem(
                                icon: Icons.access_time_rounded,
                                title: 'Automations',
                                tokens: tokens,
                                onTap: props.onOpenAutomations ?? () {},
                              ),
                              inspector.buildSidebarUtilityItem(
                                icon: Icons.tune_rounded,
                                title: 'Customizations',
                                tokens: tokens,
                                onTap: props.onOpenCustomizations ?? () {},
                              ),
                            ],
                          ),
                        ),

                        const StudioHairline(orientation: Axis.horizontal),

                        // Conmutador de Modo de Barra Lateral (Archivos VS Code / Suite de Herramientas)
                        if (props.customSidebarExplorer != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.panelHeaderBackground,
                              border: Border(
                                bottom: BorderSide(
                                  color: tokens.borderHairline,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    key: const Key('sidebar_mode_explorer_btn'),
                                    onTap: () => ctrl.updateState(
                                      () => ctrl.sidebarMode = 'explorer',
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusMedium,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ctrl.sidebarMode == 'explorer'
                                            ? tokens.elevatedSurface
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          tokens.radiusMedium,
                                        ),
                                        border: ctrl.sidebarMode == 'explorer'
                                            ? Border.all(
                                                color: tokens.accentPrimary,
                                                width: tokens.borderWidth,
                                              )
                                            : null,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.folder_outlined,
                                            size: 12,
                                            color:
                                                ctrl.sidebarMode == 'explorer'
                                                ? tokens.accentPrimary
                                                : tokens.textSecondary,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              'Archivos',
                                              style: TextStyle(
                                                color:
                                                    ctrl.sidebarMode ==
                                                        'explorer'
                                                    ? tokens.textPrimary
                                                    : tokens.textSecondary,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: InkWell(
                                    key: const Key('sidebar_mode_tools_btn'),
                                    onTap: () => ctrl.updateState(
                                      () => ctrl.sidebarMode = 'tools',
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusMedium,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ctrl.sidebarMode == 'tools'
                                            ? tokens.elevatedSurface
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          tokens.radiusMedium,
                                        ),
                                        border: ctrl.sidebarMode == 'tools'
                                            ? Border.all(
                                                color: tokens.accentPrimary,
                                                width: tokens.borderWidth,
                                              )
                                            : null,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.grid_view_outlined,
                                            size: 12,
                                            color: ctrl.sidebarMode == 'tools'
                                                ? tokens.accentPrimary
                                                : tokens.textSecondary,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              'Herramientas',
                                              style: TextStyle(
                                                color:
                                                    ctrl.sidebarMode == 'tools'
                                                    ? tokens.textPrimary
                                                    : tokens.textSecondary,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Árbol Jerárquico de Proyectos y Carpetas (VS Code Explorer o Suite de Herramientas)
                        Expanded(
                          child:
                              (ctrl.sidebarMode == 'explorer' &&
                                  props.customSidebarExplorer != null)
                              ? props.customSidebarExplorer!
                              : StudioTreeView(
                                  sections: props.navigationSections,
                                  selectedItemId: props.activeItemId,
                                ),
                        ),

                        // Instrumento Activo
                        if (props.sidebarFooter != null) ...[
                          const StudioHairline(orientation: Axis.horizontal),
                          props.sidebarFooter!,
                        ],

                        // Pie Fijo de la Barra Lateral: Settings
                        const StudioHairline(orientation: Axis.horizontal),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.0,
                            vertical: 6.0,
                          ),
                          child: inspector.buildSidebarUtilityItem(
                            icon: Icons.settings_outlined,
                            title: 'Settings',
                            tokens: tokens,
                            onTap: props.onOpenSettings ?? () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Divisor interactivo de redimensionamiento de sidebar
                StudioSplitter(
                  orientation: Axis.horizontal,
                  onDelta: ctrl.onResizeSidebar,
                  onDoubleTapReset: () =>
                      ctrl.updateState(() => ctrl.sidebarWidth = 260.0),
                ),
              ],

              // Viewport Principal (con soporte para División Dual)
              Expanded(
                child: LayoutBuilder(
                  builder: (ctx, constraints) {
                    return Container(
                      color: tokens.canvasBackground,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Barra de Espacios de Trabajo estilo DAW comercial
                          Container(
                            height: 34.0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10.0,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.panelHeaderBackground,
                              border: Border(
                                bottom: BorderSide(
                                  color: tokens.borderHairline,
                                  width: tokens.borderWidth,
                                ),
                              ),
                            ),
                            child: LayoutBuilder(
                              builder: (ctx, headerConstraints) {
                                return Row(
                                  children: [
                                    // Pestañas de Espacios de Trabajo (Workspace Tabs adaptativas)
                                    Expanded(
                                      child: StudioWorkspaceTabBar(
                                        activeIndex: props.currentTabIndex,
                                        onTabSelected: (idx) => props
                                            .onNavigateToTabIndex
                                            ?.call(idx),
                                        tabWrapper: props.workspaceTabWrapper,
                                      ),
                                    ),
                                    if (headerConstraints.maxWidth >= 640) ...[
                                      const SizedBox(width: 8),
                                      if (ctrl.isDualSplitActive &&
                                          props.secondaryView != null) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6.0,
                                            vertical: 2.0,
                                          ),
                                          decoration: BoxDecoration(
                                            color: tokens.accentPrimary
                                                .withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(
                                              3.0,
                                            ),
                                            border: Border.all(
                                              color: tokens.accentPrimary
                                                  .withValues(alpha: 0.3),
                                            ),
                                          ),
                                          child: Text(
                                            'MODO DUAL SPLIT ACTIVO',
                                            style: TextStyle(
                                              color: tokens.accentPrimary,
                                              fontSize: 9.0,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Text(
                                        'Workspace: ${props.currentBreadcrumb.split("/").last.trim()}',
                                        style: TextStyle(
                                          color: tokens.textMuted,
                                          fontSize: 10.0,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ),

                          // Viewport central interactivo (Individual o Split Dual)
                          Expanded(
                            child:
                                (ctrl.isDualSplitActive &&
                                    props.secondaryView != null)
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(
                                        width: () {
                                          final minPane =
                                              constraints.maxWidth * 0.35 <
                                                  200.0
                                              ? constraints.maxWidth * 0.35
                                              : 200.0;
                                          final maxPane =
                                              (constraints.maxWidth - minPane) >
                                                  minPane
                                              ? (constraints.maxWidth - minPane)
                                              : minPane;
                                          return (constraints.maxWidth *
                                                  ctrl.dualSplitRatio)
                                              .clamp(minPane, maxPane);
                                        }(),
                                        child: props.activeView,
                                      ),
                                      StudioSplitter(
                                        orientation: Axis.horizontal,
                                        onDelta: (d) => ctrl.onResizeSplit(
                                          d,
                                          constraints.maxWidth,
                                        ),
                                        onDoubleTapReset: () =>
                                            ctrl.updateState(
                                              () => ctrl.dualSplitRatio = 0.50,
                                            ),
                                      ),
                                      Expanded(child: props.secondaryView!),
                                    ],
                                  )
                                : props.activeView,
                          ),

                          // Barra de Comandos / Prompt Acústico estilo Antigravity IDE
                          if (ctrl.isCommandPromptVisible) ...[
                            if (props.promptSuggestions != null &&
                                props.promptSuggestions!.isNotEmpty)
                              StudioCommandPromptBar(
                                suggestions: props.promptSuggestions!,
                                onOpenHelp:
                                    props.onOpenHelp ?? props.onOpenShortcuts,
                                onCommandExecuted: props.onCommandSubmitted,
                                engineName: props.engineName,
                                isRecording: props.isRecording,
                                onToggleRecording: props.onToggleRecording,
                              )
                            else
                              inspector.buildStudioPromptBar(tokens),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
              if (ctrl.isInspectorVisible) ...[
                inspector.buildRightContextualInspectorPanel(tokens),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget buildBottomStatusBar(BuildContext context, StudioDesignTokens tokens) {
    return Container(
      height: 24.0,
      padding: const EdgeInsets.symmetric(horizontal: 10.0),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        border: Border(
          top: BorderSide(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                StudioStatusLed(
                  state: props.isAudioEngineActive
                      ? StudioLedState.active
                      : StudioLedState.off,
                  size: 6.0,
                ),
                const SizedBox(width: 6),
                Text(
                  props.isAudioEngineActive
                      ? 'MOTOR DSP EN LÍNEA'
                      : 'MOTOR DSP EN ESPERA',
                  style: TextStyle(
                    color: props.isAudioEngineActive
                        ? tokens.textSecondary
                        : tokens.textMuted,
                    fontSize: 9.0,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(width: 12),
                const StudioHairline(orientation: Axis.vertical, length: 12),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    props.isAudioEngineActive
                        ? (props.bufferLatencyLabel ?? 'MOTOR EN ESPERA')
                        : 'MOTOR DESCONECTADO / SIN HARDWARE',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 9.0,
                      fontFamily: 'monospace',
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                if (props.customStatusItems != null) ...[
                  for (int i = 0; i < props.customStatusItems!.length; i++) ...[
                    if (i > 0) ...[
                      const SizedBox(width: 8),
                      const StudioHairline(
                        orientation: Axis.vertical,
                        length: 12,
                      ),
                      const SizedBox(width: 8),
                    ],
                    props.customStatusItems![i],
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          StudioHoverInfoTarget(
            item: const StudioHoverInfoItem(
              title: 'Inspector Contextual Derecho & Info View',
              description:
                  'Muestra propiedades esenciales del espacio de trabajo activo (Nivel 1), parámetros DSP avanzados (Nivel 2) y el panel Info View en tiempo real.',
              shortcut: 'Ctrl+I',
              acousticFormula: 'f = A4 * 2^((n - 69) / 12)',
              category: 'INSPECTOR',
            ),
            child: Tooltip(
              message: ctrl.isInspectorVisible
                  ? 'Ocultar Inspector Contextual (Ctrl+I)'
                  : 'Mostrar Inspector Contextual (Ctrl+I)',
              child: InkWell(
                key: const Key('btn_toggle_right_inspector'),
                onTap: ctrl.toggleInspector,
                borderRadius: BorderRadius.circular(3.0),
                child: Container(
                  height: 18.0,
                  padding: const EdgeInsets.symmetric(horizontal: 6.0),
                  decoration: BoxDecoration(
                    color: ctrl.isInspectorVisible
                        ? tokens.accentPrimary.withValues(alpha: 0.16)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(3.0),
                    border: Border.all(
                      color: ctrl.isInspectorVisible
                          ? tokens.accentPrimary.withValues(alpha: 0.45)
                          : tokens.borderHairline,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 11.0,
                        color: ctrl.isInspectorVisible
                            ? tokens.accentPrimary
                            : tokens.textMuted,
                      ),
                      const SizedBox(width: 4.0),
                      Text(
                        'INSPECTOR',
                        style: TextStyle(
                          color: ctrl.isInspectorVisible
                              ? tokens.accentPrimary
                              : tokens.textSecondary,
                          fontSize: 9.0,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: ctrl.isCommandPromptVisible
                ? 'Ocultar Barra de Comandos CLI'
                : 'Mostrar Barra de Comandos CLI',
            child: InkWell(
              key: const Key('btn_toggle_command_prompt_bar'),
              onTap: ctrl.toggleCommandPromptBar,
              borderRadius: BorderRadius.circular(3.0),
              child: Container(
                height: 18.0,
                padding: const EdgeInsets.symmetric(horizontal: 6.0),
                decoration: BoxDecoration(
                  color: ctrl.isCommandPromptVisible
                      ? tokens.accentPrimary.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(3.0),
                  border: Border.all(
                    color: ctrl.isCommandPromptVisible
                        ? tokens.accentPrimary.withValues(alpha: 0.45)
                        : tokens.borderHairline,
                    width: tokens.borderWidth,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.terminal,
                      size: 11.0,
                      color: ctrl.isCommandPromptVisible
                          ? tokens.accentPrimary
                          : tokens.textMuted,
                    ),
                    const SizedBox(width: 4.0),
                    Text(
                      'CLI',
                      style: TextStyle(
                        color: ctrl.isCommandPromptVisible
                            ? tokens.accentPrimary
                            : tokens.textSecondary,
                        fontSize: 9.0,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
