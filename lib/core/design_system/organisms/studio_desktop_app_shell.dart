import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../studio_theme_provider.dart';
import '../studio_design_tokens.dart';
import '../atoms/studio_hairline.dart';
import '../atoms/studio_icon.dart';
import '../atoms/studio_status_led.dart';
import '../atoms/studio_theme_switcher.dart';
import '../atoms/studio_splitter.dart';
import '../domain/studio_icon_catalog.dart';
import '../domain/studio_workspace_tab_spec.dart';
import '../molecules/studio_tree_view.dart';
import '../molecules/studio_command_prompt_bar.dart';
import '../molecules/studio_workspace_tab_bar.dart';
import '../molecules/studio_hover_info_view.dart';

/// Organismo de UI: Estación de Trabajo Desktop Profesional (StudioDesktopAppShell).
///
/// Implementa la arquitectura visual y ergonómica de software de audio comercial de alta gama (DAW / IDE):
/// 1. Top Window & Menu Bar: Menús nativos estilizados, selector de espacios de trabajo fijado,
///    breadcrumbs contextuales, conmutadores de paneles y temas.
/// 2. Left Hierarchical Sidebar: Explorador de proyectos ajustable con splitter táctil,
///    accesos directos a utilidades y pie con ajustes del estudio.
/// 3. Central Canvas Viewport: Sistema de división dual interactivo (Split Dual View)
///    para trabajar en múltiples herramientas a la vez con divisores arrastrables.
/// 4. Bottom Telemetry Status Bar: Lecturas de audio en tiempo real, latencia y DSP en línea.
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
  });

  @override
  State<StudioDesktopAppShell> createState() => StudioDesktopAppShellState();
}

class StudioDesktopAppShellState extends State<StudioDesktopAppShell> {
  double _sidebarWidth = 260.0;
  bool _isSidebarVisible = true;
  bool _isDualSplitActive = false;
  double _dualSplitRatio = 0.50;
  late String _sidebarMode;
  late bool _isCommandPromptVisible;
  late bool _isInspectorVisible;
  bool _isInspectorLevel2Expanded = false;

  bool get isCommandPromptVisible => _isCommandPromptVisible;
  bool get isInspectorVisible => _isInspectorVisible;

  void toggleSidebar() => _toggleSidebar();
  void toggleDualSplit() => _toggleDualSplit();
  void toggleInspector() {
    setState(() {
      _isInspectorVisible = !_isInspectorVisible;
    });
  }

  void toggleCommandPromptBar() {
    setState(() {
      _isCommandPromptVisible = !_isCommandPromptVisible;
    });
  }

  @override
  void initState() {
    super.initState();
    _sidebarMode = widget.initialSidebarMode;
    _isCommandPromptVisible = widget.initialCommandPromptVisible;
    _isInspectorVisible = widget.initialInspectorVisible;
  }

  void _toggleSidebar() {
    setState(() {
      _isSidebarVisible = !_isSidebarVisible;
    });
  }

  void _toggleDualSplit() {
    setState(() {
      _isDualSplitActive = !_isDualSplitActive;
    });
  }

  void _onResizeSidebar(double delta) {
    setState(() {
      _sidebarWidth = (_sidebarWidth + delta).clamp(180.0, 520.0);
    });
  }

  void _onResizeSplit(double delta, double totalWidth) {
    if (totalWidth <= 0) return;
    setState(() {
      final deltaRatio = delta / totalWidth;
      _dualSplitRatio = (_dualSplitRatio + deltaRatio).clamp(0.20, 0.80);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.canvasBackground,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Barra de Menú Superior de Alta Gama (Top App Bar & Menus estilo DAW / IDE Pro)
            Container(
              height: 38.0,
              padding: const EdgeInsets.symmetric(horizontal: 10.0),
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
                builder: (context, constraints) {
                  return Row(
                    children: [
                      // Menús de Aplicación de Escritorio
                      _buildTunnerMenu(context, tokens),
                      _buildFileMenu(context, tokens),
                      _buildWorkspaceMenu(context, tokens),
                      _buildViewMenu(context, tokens),
                      _buildWindowMenu(context, tokens),

                      const SizedBox(width: 4),
                      const StudioHairline(
                        orientation: Axis.vertical,
                        length: 14,
                      ),
                      const SizedBox(width: 4),

                      // Versión / Badge
                      Text(
                        'Version ${widget.appVersion}',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 10.0,
                          fontFamily: 'monospace',
                        ),
                      ),

                      const SizedBox(width: 4),
                      const StudioHairline(
                        orientation: Axis.vertical,
                        length: 14,
                      ),
                      const SizedBox(width: 4),

                      // Breadcrumb del módulo activo
                      Expanded(
                        child: Text(
                          widget.currentBreadcrumb,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),

                      // Controles de Gestión de Paneles y Ventanas
                      StudioHoverInfoTarget(
                        item: const StudioHoverInfoItem(
                          title: 'Barra Lateral de Proyectos & Herramientas',
                          description:
                              'Conmuta la visibilidad del panel lateral jerárquico para explorar archivos, partituras y herramientas acústicas.',
                          shortcut: 'Ctrl+B',
                          category: 'NAVEGACIÓN',
                        ),
                        child: IconButton(
                          icon: Icon(
                            _isSidebarVisible
                                ? Icons.view_sidebar_rounded
                                : Icons.view_sidebar_outlined,
                            size: 16,
                            color: _isSidebarVisible
                                ? tokens.accentPrimary
                                : tokens.textSecondary,
                          ),
                          tooltip: _isSidebarVisible
                              ? 'Ocultar Barra Lateral (Ctrl+B)'
                              : 'Mostrar Barra Lateral (Ctrl+B)',
                          splashRadius: 14,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(24, 24),
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          onPressed: _toggleSidebar,
                        ),
                      ),
                      if (widget.secondaryView != null) ...[
                        StudioHoverInfoTarget(
                          item: const StudioHoverInfoItem(
                            title: 'Modo Vista Dividida Dual (Split Dual View)',
                            description:
                                'Divide el lienzo central en dos estaciones sincronizadas para visualizar el Rack DSP o Espectrograma junto a tu herramienta principal.',
                            shortcut: 'Ctrl+Shift+D',
                            category: 'VENTANA',
                          ),
                          child: IconButton(
                            key: const Key('desktop_dual_split_btn'),
                            icon: Icon(
                              _isDualSplitActive
                                  ? Icons.vertical_split_rounded
                                  : Icons.splitscreen_rounded,
                              size: 16,
                              color: _isDualSplitActive
                                  ? tokens.accentPrimary
                                  : tokens.textSecondary,
                            ),
                            tooltip: _isDualSplitActive
                                ? 'Desactivar Vista Dividida Dual (Ctrl+Shift+D)'
                                : 'Activar Vista Dividida Dual (Ctrl+Shift+D)',
                            splashRadius: 14,
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(24, 24),
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            onPressed: _toggleDualSplit,
                          ),
                        ),
                      ],

                      const SizedBox(width: 2),
                      const StudioHairline(
                        orientation: Axis.vertical,
                        length: 14,
                      ),
                      const SizedBox(width: 2),

                      // Acciones rápidas (Buscador, Atajos, Tema)
                      StudioHoverInfoTarget(
                        item: const StudioHoverInfoItem(
                          title: 'Omnibox de Búsqueda Rápida & Comandos',
                          description:
                              'Abre el buscador instantáneo para saltar a cualquier módulo, temperamento histórico, partitura o preset DSP.',
                          shortcut: 'Ctrl+K',
                          category: 'COMANDOS',
                        ),
                        child: IconButton(
                          icon: Icon(
                            Icons.search_rounded,
                            size: 16,
                            color: tokens.textSecondary,
                          ),
                          tooltip: 'Búsqueda Rápida (Ctrl+K)',
                          splashRadius: 14,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(24, 24),
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          onPressed: widget.onOpenSearch,
                        ),
                      ),
                      StudioHoverInfoTarget(
                        item: const StudioHoverInfoItem(
                          title: 'Mapa de Atajos de Teclado del Estudio',
                          description:
                              'Consulta todos los atajos ergonómicos de baja latencia para operar el afinador, metrónomo y transporte sin usar el ratón.',
                          shortcut: '?',
                          category: 'AYUDA',
                        ),
                        child: IconButton(
                          icon: Icon(
                            Icons.keyboard_outlined,
                            size: 16,
                            color: tokens.textSecondary,
                          ),
                          tooltip: 'Guía de Atajos de Teclado (?)',
                          splashRadius: 14,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(24, 24),
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          onPressed: widget.onOpenShortcuts,
                        ),
                      ),
                      StudioHoverInfoTarget(
                        item: const StudioHoverInfoItem(
                          title: 'Consola Maestra de E/S & Reloj Acústico',
                          description:
                              'Configura el ruteo de entrada de micrófono, calibración A4, tamaño de buffer y telemetría de reloj DSP.',
                          shortcut: 'Ctrl+Shift+I',
                          acousticFormula:
                              'Latency_ms = (BufferSize / SampleRate) * 1000',
                          category: 'MOTOR DSP',
                        ),
                        child: IconButton(
                          key: const Key('open_master_console_header_btn'),
                          icon: Icon(
                            Icons.tune_rounded,
                            size: 16,
                            color: tokens.accentPrimary,
                          ),
                          tooltip:
                              'Consola Maestra de E/S & Reloj (Ctrl+Shift+I)',
                          splashRadius: 14,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(24, 24),
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          onPressed: widget.onOpenMasterConsole,
                        ),
                      ),
                      if (constraints.maxWidth > 850) ...[
                        const SizedBox(width: 4),
                        const StudioThemeSwitcher(),
                      ],
                      const SizedBox(width: 4),
                      PopupMenuButton<String>(
                        tooltip: 'Opciones de la Estación',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 24,
                          minHeight: 24,
                        ),
                        icon: Icon(
                          Icons.more_vert_rounded,
                          size: 16,
                          color: tokens.textMuted,
                        ),
                        color: tokens.panelBackground,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          side: BorderSide(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                        ),
                        onSelected: (val) {
                          if (val == 'master_console') {
                            widget.onOpenMasterConsole?.call();
                          }
                          if (val == 'settings') widget.onOpenSettings?.call();
                          if (val == 'shortcuts') widget.onOpenShortcuts();
                          if (val == 'automations') {
                            widget.onOpenAutomations?.call();
                          }
                          if (val == 'customizations') {
                            widget.onOpenCustomizations?.call();
                          }
                          if (val == 'about') {
                            _showAboutTunnerDialog(context, tokens);
                          }
                        },
                        itemBuilder: (ctx) => [
                          _buildPopupMenuItem(
                            'master_console',
                            'Consola Maestra de E/S',
                            Icons.tune_rounded,
                            tokens,
                            shortcut: 'Ctrl+Shift+I',
                          ),
                          _buildPopupMenuItem(
                            'settings',
                            'Ajustes del Estudio',
                            Icons.settings_outlined,
                            tokens,
                          ),
                          _buildPopupMenuItem(
                            'shortcuts',
                            'Atajos de Teclado',
                            Icons.keyboard_outlined,
                            tokens,
                            shortcut: '?',
                          ),
                          _buildPopupMenuItem(
                            'automations',
                            'Automatizaciones',
                            Icons.access_time_rounded,
                            tokens,
                          ),
                          _buildPopupMenuItem(
                            'customizations',
                            'Personalización Técnica',
                            Icons.tune_rounded,
                            tokens,
                          ),
                          const PopupMenuDivider(height: 8),
                          _buildPopupMenuItem(
                            'about',
                            'Acerca de Tunner',
                            Icons.info_outline_rounded,
                            tokens,
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),

            // 2. Área Central (Sidebar Ajustable + Viewport con Splitter Interactivo)
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxAllowedSidebarWidth = math
                      .min(520.0, constraints.maxWidth - 200.0)
                      .clamp(150.0, 520.0);
                  final effectiveSidebarWidth = _sidebarWidth.clamp(
                    150.0,
                    maxAllowedSidebarWidth,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Barra Lateral Izquierda (Ajustable con Splitter)
                      if (_isSidebarVisible) ...[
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildSidebarUtilityItem(
                                        icon: Icons.access_time_rounded,
                                        title: 'Automations',
                                        tokens: tokens,
                                        onTap:
                                            widget.onOpenAutomations ?? () {},
                                      ),
                                      _buildSidebarUtilityItem(
                                        icon: Icons.tune_rounded,
                                        title: 'Customizations',
                                        tokens: tokens,
                                        onTap:
                                            widget.onOpenCustomizations ??
                                            () {},
                                      ),
                                    ],
                                  ),
                                ),

                                const StudioHairline(
                                  orientation: Axis.horizontal,
                                ),

                                // Conmutador de Modo de Barra Lateral (Archivos VS Code / Suite de Herramientas)
                                if (widget.customSidebarExplorer != null) ...[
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
                                            key: const Key(
                                              'sidebar_mode_explorer_btn',
                                            ),
                                            onTap: () => setState(
                                              () => _sidebarMode = 'explorer',
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              tokens.radiusMedium,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color:
                                                    _sidebarMode == 'explorer'
                                                    ? tokens.elevatedSurface
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.radiusMedium,
                                                    ),
                                                border:
                                                    _sidebarMode == 'explorer'
                                                    ? Border.all(
                                                        color: tokens
                                                            .accentPrimary,
                                                        width:
                                                            tokens.borderWidth,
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
                                                        _sidebarMode ==
                                                            'explorer'
                                                        ? tokens.accentPrimary
                                                        : tokens.textSecondary,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      'Archivos',
                                                      style: TextStyle(
                                                        color:
                                                            _sidebarMode ==
                                                                'explorer'
                                                            ? tokens.textPrimary
                                                            : tokens
                                                                  .textSecondary,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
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
                                            key: const Key(
                                              'sidebar_mode_tools_btn',
                                            ),
                                            onTap: () => setState(
                                              () => _sidebarMode = 'tools',
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              tokens.radiusMedium,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: _sidebarMode == 'tools'
                                                    ? tokens.elevatedSurface
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.radiusMedium,
                                                    ),
                                                border: _sidebarMode == 'tools'
                                                    ? Border.all(
                                                        color: tokens
                                                            .accentPrimary,
                                                        width:
                                                            tokens.borderWidth,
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
                                                    color:
                                                        _sidebarMode == 'tools'
                                                        ? tokens.accentPrimary
                                                        : tokens.textSecondary,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      'Herramientas',
                                                      style: TextStyle(
                                                        color:
                                                            _sidebarMode ==
                                                                'tools'
                                                            ? tokens.textPrimary
                                                            : tokens
                                                                  .textSecondary,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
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
                                      (_sidebarMode == 'explorer' &&
                                          widget.customSidebarExplorer != null)
                                      ? widget.customSidebarExplorer!
                                      : StudioTreeView(
                                          sections: widget.navigationSections,
                                          selectedItemId: widget.activeItemId,
                                        ),
                                ),

                                // Instrumento Activo
                                if (widget.sidebarFooter != null) ...[
                                  const StudioHairline(
                                    orientation: Axis.horizontal,
                                  ),
                                  widget.sidebarFooter!,
                                ],

                                // Pie Fijo de la Barra Lateral: Settings
                                const StudioHairline(
                                  orientation: Axis.horizontal,
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8.0,
                                    vertical: 6.0,
                                  ),
                                  child: _buildSidebarUtilityItem(
                                    icon: Icons.settings_outlined,
                                    title: 'Settings',
                                    tokens: tokens,
                                    onTap: widget.onOpenSettings ?? () {},
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Divisor interactivo de redimensionamiento de sidebar
                        StudioSplitter(
                          orientation: Axis.horizontal,
                          onDelta: _onResizeSidebar,
                          onDoubleTapReset: () =>
                              setState(() => _sidebarWidth = 260.0),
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
                                                activeIndex:
                                                    widget.currentTabIndex,
                                                onTabSelected: (idx) => widget
                                                    .onNavigateToTabIndex
                                                    ?.call(idx),
                                              ),
                                            ),
                                            if (headerConstraints.maxWidth >=
                                                640) ...[
                                              const SizedBox(width: 8),
                                              if (_isDualSplitActive &&
                                                  widget.secondaryView !=
                                                      null) ...[
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6.0,
                                                        vertical: 2.0,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: tokens.accentPrimary
                                                        .withValues(
                                                          alpha: 0.15,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          3.0,
                                                        ),
                                                    border: Border.all(
                                                      color: tokens
                                                          .accentPrimary
                                                          .withValues(
                                                            alpha: 0.3,
                                                          ),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    'MODO DUAL SPLIT ACTIVO',
                                                    style: TextStyle(
                                                      color:
                                                          tokens.accentPrimary,
                                                      fontSize: 9.0,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      letterSpacing: 0.4,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                              ],
                                              Text(
                                                'Workspace: ${widget.currentBreadcrumb.split("/").last.trim()}',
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
                                        (_isDualSplitActive &&
                                            widget.secondaryView != null)
                                        ? Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              SizedBox(
                                                width: () {
                                                  final minPane =
                                                      constraints.maxWidth *
                                                              0.35 <
                                                          200.0
                                                      ? constraints.maxWidth *
                                                            0.35
                                                      : 200.0;
                                                  final maxPane =
                                                      (constraints.maxWidth -
                                                              minPane) >
                                                          minPane
                                                      ? (constraints.maxWidth -
                                                            minPane)
                                                      : minPane;
                                                  return (constraints.maxWidth *
                                                          _dualSplitRatio)
                                                      .clamp(minPane, maxPane);
                                                }(),
                                                child: widget.activeView,
                                              ),
                                              StudioSplitter(
                                                orientation: Axis.horizontal,
                                                onDelta: (d) => _onResizeSplit(
                                                  d,
                                                  constraints.maxWidth,
                                                ),
                                                onDoubleTapReset: () =>
                                                    setState(
                                                      () => _dualSplitRatio =
                                                          0.50,
                                                    ),
                                              ),
                                              Expanded(
                                                child: widget.secondaryView!,
                                              ),
                                            ],
                                          )
                                        : widget.activeView,
                                  ),

                                  // Barra de Comandos / Prompt Acústico estilo Antigravity IDE
                                  if (_isCommandPromptVisible) ...[
                                    if (widget.promptSuggestions != null &&
                                        widget.promptSuggestions!.isNotEmpty)
                                      StudioCommandPromptBar(
                                        suggestions: widget.promptSuggestions!,
                                        onOpenHelp:
                                            widget.onOpenHelp ??
                                            widget.onOpenShortcuts,
                                        onCommandExecuted:
                                            widget.onCommandSubmitted,
                                        engineName: widget.engineName,
                                        isRecording: widget.isRecording,
                                        onToggleRecording:
                                            widget.onToggleRecording,
                                      )
                                    else
                                      _buildStudioPromptBar(tokens),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      if (_isInspectorVisible) ...[
                        _buildRightContextualInspectorPanel(tokens),
                      ],
                    ],
                  );
                },
              ),
            ),

            // 3. Barra Inferior de Telemetría (Bottom Status Bar)
            Container(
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
                        const StudioStatusLed(
                          state: StudioLedState.active,
                          size: 6.0,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'MOTOR DSP EN LÍNEA',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 9.0,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const StudioHairline(
                          orientation: Axis.vertical,
                          length: 12,
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            widget.bufferLatencyLabel ??
                                'BUFFER: 256 • LATENCIA: 5.3 ms',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 9.0,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (widget.customStatusItems != null) ...[
                          for (
                            int i = 0;
                            i < widget.customStatusItems!.length;
                            i++
                          ) ...[
                            if (i > 0) ...[
                              const SizedBox(width: 8),
                              const StudioHairline(
                                orientation: Axis.vertical,
                                length: 12,
                              ),
                              const SizedBox(width: 8),
                            ],
                            widget.customStatusItems![i],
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
                      message: _isInspectorVisible
                          ? 'Ocultar Inspector Contextual (Ctrl+I)'
                          : 'Mostrar Inspector Contextual (Ctrl+I)',
                      child: InkWell(
                        key: const Key('btn_toggle_right_inspector'),
                        onTap: toggleInspector,
                        borderRadius: BorderRadius.circular(3.0),
                        child: Container(
                          height: 18.0,
                          padding: const EdgeInsets.symmetric(horizontal: 6.0),
                          decoration: BoxDecoration(
                            color: _isInspectorVisible
                                ? tokens.accentPrimary.withValues(alpha: 0.16)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(3.0),
                            border: Border.all(
                              color: _isInspectorVisible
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
                                color: _isInspectorVisible
                                    ? tokens.accentPrimary
                                    : tokens.textMuted,
                              ),
                              const SizedBox(width: 4.0),
                              Text(
                                'INSPECTOR',
                                style: TextStyle(
                                  color: _isInspectorVisible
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
                    message: _isCommandPromptVisible
                        ? 'Ocultar Barra de Comandos CLI'
                        : 'Mostrar Barra de Comandos CLI',
                    child: InkWell(
                      key: const Key('btn_toggle_command_prompt_bar'),
                      onTap: toggleCommandPromptBar,
                      borderRadius: BorderRadius.circular(3.0),
                      child: Container(
                        height: 18.0,
                        padding: const EdgeInsets.symmetric(horizontal: 6.0),
                        decoration: BoxDecoration(
                          color: _isCommandPromptVisible
                              ? tokens.accentPrimary.withValues(alpha: 0.16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(3.0),
                          border: Border.all(
                            color: _isCommandPromptVisible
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
                              color: _isCommandPromptVisible
                                  ? tokens.accentPrimary
                                  : tokens.textMuted,
                            ),
                            const SizedBox(width: 4.0),
                            Text(
                              'CLI',
                              style: TextStyle(
                                color: _isCommandPromptVisible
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTunnerMenu(BuildContext context, StudioDesignTokens tokens) {
    return _buildTopPopupMenu(
      context: context,
      label: 'Tunner',
      tokens: tokens,
      isBrand: true,
      onSelected: (val) {
        if (val == 'about') _showAboutTunnerDialog(context, tokens);
        if (val == 'shortcuts') widget.onOpenShortcuts();
        if (val == 'settings') widget.onOpenSettings?.call();
        if (val == 'updates') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Tunner v1.0.0 Pro Studio está actualizado con el motor acústico más reciente.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        }
      },
      items: [
        _buildPopupMenuItem(
          'about',
          'Acerca de Tunner',
          Icons.info_outline_rounded,
          tokens,
        ),
        _buildPopupMenuItem(
          'shortcuts',
          'Guía de Atajos de Teclado',
          Icons.keyboard_outlined,
          tokens,
          shortcut: '?',
        ),
        _buildPopupMenuItem(
          'settings',
          'Preferencias del Estudio...',
          Icons.tune_rounded,
          tokens,
          shortcut: 'Ctrl+,',
        ),
        const PopupMenuDivider(height: 8),
        _buildPopupMenuItem(
          'updates',
          'Comprobar Actualizaciones',
          Icons.system_update_alt_rounded,
          tokens,
        ),
      ],
    );
  }

  Widget _buildFileMenu(BuildContext context, StudioDesignTokens tokens) {
    return _buildTopPopupMenu(
      context: context,
      label: 'Archivos',
      tokens: tokens,
      onSelected: (val) {
        if (val == 'new_file') widget.onMenuNewScore?.call();
        if (val == 'open_file') widget.onMenuImportFile?.call();
        if (val == 'save') widget.onMenuSaveWorkspace?.call();
        if (val == 'save_as') widget.onMenuSaveAs?.call();
        if (val == 'import_file') widget.onMenuImportFile?.call();
        if (val == 'export_file') widget.onMenuExport?.call();
        if (val == 'open_in_explorer') {
          widget.onMenuOpenWorkspaceInExplorer?.call();
        }
      },
      items: [
        _buildPopupMenuItem(
          'new_file',
          'Nuevo Archivo / Partitura...',
          Icons.note_add_outlined,
          tokens,
          shortcut: 'Ctrl+N',
          iconId: StudioIconId.fileNew,
        ),
        _buildPopupMenuItem(
          'open_file',
          'Abrir Archivo...',
          Icons.file_open_outlined,
          tokens,
          shortcut: 'Ctrl+O',
          iconId: StudioIconId.fileOpen,
        ),
        const PopupMenuDivider(height: 8),
        _buildPopupMenuItem(
          'save',
          'Guardar',
          Icons.save_outlined,
          tokens,
          shortcut: 'Ctrl+S',
          iconId: StudioIconId.fileSave,
        ),
        _buildPopupMenuItem(
          'save_as',
          'Guardar como...',
          Icons.save_as_outlined,
          tokens,
          shortcut: 'Ctrl+Shift+S',
          iconId: StudioIconId.fileSave,
        ),
        const PopupMenuDivider(height: 8),
        _buildPopupMenuItem(
          'import_file',
          'Importar (MusicXML / MIDI / Audio / PDF)...',
          Icons.drive_folder_upload_outlined,
          tokens,
          iconId: StudioIconId.fileMusicXmlMidi,
        ),
        _buildPopupMenuItem(
          'export_file',
          'Exportar (PDF / MusicXML / MIDI / Stems)...',
          Icons.ios_share_outlined,
          tokens,
          iconId: StudioIconId.fileExportPdf,
        ),
        const PopupMenuDivider(height: 8),
        _buildPopupMenuItem(
          'open_in_explorer',
          'Abrir carpeta en explorador del sistema',
          Icons.folder_open_rounded,
          tokens,
          iconId: StudioIconId.fileFolder,
        ),
      ],
    );
  }

  Widget _buildWorkspaceMenu(BuildContext context, StudioDesignTokens tokens) {
    return _buildTopPopupMenu(
      context: context,
      label: 'Workspace',
      tokens: tokens,
      onSelected: (val) {
        if (val == 'new_score') widget.onMenuNewScore?.call();
        if (val == 'import_file') widget.onMenuImportFile?.call();
        if (val == 'new_preset') widget.onMenuNewPreset?.call();
        if (val == 'save_workspace') widget.onMenuSaveWorkspace?.call();
        if (val == 'reset_workspace') widget.onMenuResetWorkspace?.call();
      },
      items: [
        _buildPopupMenuItem(
          'new_score',
          'Nueva Partitura...',
          Icons.post_add_rounded,
          tokens,
          shortcut: 'Ctrl+N',
        ),
        _buildPopupMenuItem(
          'import_file',
          'Importar Archivo Universal...',
          Icons.file_open_outlined,
          tokens,
          shortcut: 'Ctrl+O',
        ),
        _buildPopupMenuItem(
          'new_preset',
          'Nuevo Preset de Afinación...',
          Icons.bookmark_add_outlined,
          tokens,
        ),
        const PopupMenuDivider(height: 8),
        _buildPopupMenuItem(
          'save_workspace',
          'Guardar Estado de Sesión',
          Icons.save_outlined,
          tokens,
          shortcut: 'Ctrl+S',
        ),
        _buildPopupMenuItem(
          'reset_workspace',
          'Reiniciar Espacio de Trabajo',
          Icons.refresh_rounded,
          tokens,
        ),
      ],
    );
  }

  Widget _buildViewMenu(BuildContext context, StudioDesignTokens tokens) {
    return _buildTopPopupMenu(
      context: context,
      label: 'View',
      tokens: tokens,
      onSelected: (val) {
        if (val == 'toggle_sidebar') _toggleSidebar();
        if (val == 'toggle_dual_split') _toggleDualSplit();
        if (val == 'toggle_command_prompt') toggleCommandPromptBar();
        if (val == 'toggle_rack') widget.onMenuToggleRack?.call();
        if (val == 'search') widget.onOpenSearch();
        if (val == 'automations') widget.onOpenAutomations?.call();
        if (val == 'customizations') widget.onOpenCustomizations?.call();
        if (val == 'spectrogram') widget.onOpenSpectrogram?.call();
      },
      items: [
        _buildPopupMenuItem(
          'toggle_sidebar',
          'Alternar Barra Lateral',
          Icons.view_sidebar_rounded,
          tokens,
          shortcut: 'Ctrl+B',
        ),
        _buildPopupMenuItem(
          'toggle_dual_split',
          'Alternar Vista Dividida Dual',
          Icons.vertical_split_rounded,
          tokens,
          shortcut: 'Ctrl+Shift+D',
        ),
        _buildPopupMenuItem(
          'toggle_command_prompt',
          _isCommandPromptVisible
              ? 'Ocultar Barra de Comandos CLI'
              : 'Mostrar Barra de Comandos CLI',
          Icons.terminal,
          tokens,
          shortcut: 'Ctrl+~',
        ),
        const PopupMenuDivider(height: 8),
        _buildPopupMenuItem(
          'search',
          'Búsqueda Rápida Omnibox',
          Icons.search_rounded,
          tokens,
          shortcut: 'Ctrl+K',
        ),
        _buildPopupMenuItem(
          'toggle_rack',
          'Rack Modular de Estudio',
          Icons.developer_board_rounded,
          tokens,
          shortcut: 'F2',
        ),
        _buildPopupMenuItem(
          'spectrogram',
          'Espectrograma FFT Pantalla Completa',
          Icons.graphic_eq_rounded,
          tokens,
        ),
        const PopupMenuDivider(height: 8),
        _buildPopupMenuItem(
          'automations',
          'Panel de Automatizaciones',
          Icons.access_time_rounded,
          tokens,
        ),
        _buildPopupMenuItem(
          'customizations',
          'Personalización Técnica DSP',
          Icons.tune_rounded,
          tokens,
        ),
      ],
    );
  }

  Widget _buildWindowMenu(BuildContext context, StudioDesignTokens tokens) {
    return _buildTopPopupMenu(
      context: context,
      label: 'Window',
      tokens: tokens,
      onSelected: (val) {
        final spec = StudioWorkspaceTabSpec.findById(val);
        if (spec != null) {
          widget.onNavigateToTabIndex?.call(spec.index);
        }
      },
      items: StudioWorkspaceTabSpec.canonicalTabs
          .map(
            (spec) => _buildPopupMenuItem(
              spec.id,
              spec.windowMenuTitle,
              StudioIcon.fallbackIconFor(spec.iconId),
              tokens,
              shortcut: spec.windowShortcut,
              iconId: spec.iconId,
            ),
          )
          .toList(growable: false),
    );
  }

  Widget _buildTopPopupMenu({
    required BuildContext context,
    required String label,
    required StudioDesignTokens tokens,
    required List<PopupMenuEntry<String>> items,
    required ValueChanged<String> onSelected,
    bool isBrand = false,
  }) {
    return Theme(
      data: Theme.of(context).copyWith(
        popupMenuTheme: PopupMenuThemeData(
          color: tokens.panelBackground,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusSmall),
            side: BorderSide(
              color: tokens.borderHairline,
              width: tokens.borderWidth,
            ),
          ),
        ),
      ),
      child: PopupMenuButton<String>(
        tooltip: label,
        offset: const Offset(0, 26),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 10, minHeight: 10),
        color: tokens.panelBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          side: BorderSide(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
        onSelected: onSelected,
        itemBuilder: (ctx) => items,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 3.0),
          child: Text(
            label,
            style: TextStyle(
              color: isBrand ? tokens.accentPrimary : tokens.textPrimary,
              fontSize: 11.5,
              fontWeight: isBrand ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPopupMenuItem(
    String value,
    String title,
    IconData icon,
    StudioDesignTokens tokens, {
    String? shortcut,
    StudioIconId? iconId,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 32,
      child: Row(
        children: [
          if (iconId != null)
            StudioIcon(
              iconId,
              size: 14,
              color: tokens.textSecondary,
              tintCustomAsset: true,
            )
          else
            Icon(icon, size: 14, color: tokens.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (shortcut != null) ...[
            const SizedBox(width: 8),
            Text(
              shortcut,
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: 9.5,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showAboutTunnerDialog(BuildContext context, StudioDesignTokens tokens) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: tokens.panelBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMedium),
            side: BorderSide(
              color: tokens.borderHairline,
              width: tokens.borderWidth,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          border: Border.all(
                            color: tokens.accentPrimary.withValues(alpha: 0.3),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'T',
                          style: TextStyle(
                            color: tokens.accentPrimary,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tunner Studio Workstation',
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            'Version ${widget.appVersion} • Licencia Libre y Abierta',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const StudioHairline(orientation: Axis.horizontal),
                  const SizedBox(height: 14),
                  Text(
                    'Tunner es una estación de trabajo acústica y pedagógica de alta fidelidad, construida bajo Clean Architecture para educación musical y producción de audio profesional.',
                    style: TextStyle(
                      color: tokens.textSecondary,
                      fontSize: 11.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Diseñada con rendimiento determinista, sin bucles activos de CPU y operando 100% offline.',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(
                        'Cerrar',
                        style: TextStyle(
                          color: tokens.accentPrimary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebarUtilityItem({
    required IconData icon,
    required String title,
    required StudioDesignTokens tokens,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
        child: Row(
          children: [
            Icon(icon, size: 14, color: tokens.textMuted),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStudioPromptBar(StudioDesignTokens tokens) {
    return InkWell(
      onTap: () => widget.onCommandSubmitted?.call('help'),
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        height: 38.0,
        margin: const EdgeInsets.all(10.0),
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        decoration: BoxDecoration(
          color: tokens.panelHeaderBackground,
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.terminal_rounded, size: 15, color: tokens.accentPrimary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Escribe un comando o presiona Ctrl+~ para abrir Tunner OS CLI...',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 11.0,
                  fontFamily: 'monospace',
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6.0,
                vertical: 2.0,
              ),
              decoration: BoxDecoration(
                color: tokens.canvasBackground,
                borderRadius: BorderRadius.circular(3.0),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Text(
                widget.engineName,
                style: TextStyle(
                  color: tokens.accentPrimary,
                  fontSize: 9.0,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6.0,
                vertical: 2.0,
              ),
              decoration: BoxDecoration(
                color: tokens.canvasBackground,
                borderRadius: BorderRadius.circular(3.0),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Text(
                'Ctrl+~',
                style: TextStyle(
                  color: tokens.accentPrimary,
                  fontSize: 9.0,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightContextualInspectorPanel(StudioDesignTokens tokens) {
    final tabs = StudioWorkspaceTabSpec.canonicalTabs;
    final activeSpec =
        (widget.currentTabIndex >= 0 && widget.currentTabIndex < tabs.length)
        ? tabs[widget.currentTabIndex]
        : null;
    return Container(
      key: const Key('studio_right_contextual_inspector_panel'),
      width: 280.0,
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        border: Border(
          left: BorderSide(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 34.0,
            padding: const EdgeInsets.symmetric(horizontal: 10.0),
            decoration: BoxDecoration(
              color: tokens.panelHeaderBackground,
              border: Border(
                bottom: BorderSide(
                  color: tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 13.0,
                  color: tokens.accentPrimary,
                ),
                const SizedBox(width: 6.0),
                Expanded(
                  child: Text(
                    'INSPECTOR CONTEXTUAL',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 10.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  key: const Key('btn_close_right_inspector'),
                  onTap: toggleInspector,
                  child: Icon(
                    Icons.close_rounded,
                    size: 14.0,
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(10.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    key: const Key('inspector_level_1_essential_section'),
                    padding: const EdgeInsets.all(10.0),
                    decoration: BoxDecoration(
                      color: tokens.panelBackground,
                      borderRadius: BorderRadius.circular(tokens.radiusSmall),
                      border: Border.all(
                        color: tokens.borderHairline,
                        width: tokens.borderWidth,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NIVEL 1 · PROPIEDADES ESENCIALES',
                          style: TextStyle(
                            color: tokens.accentPrimary,
                            fontSize: 9.0,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8.0),
                        _buildInspectorKeyValueRow(
                          tokens,
                          'Espacio Activo',
                          widget.activeTabId ??
                              activeSpec?.windowMenuTitle ??
                              'Estudio',
                        ),
                        const SizedBox(height: 5.0),
                        _buildInspectorKeyValueRow(
                          tokens,
                          'Referencia A4',
                          '${widget.a4Hz.toStringAsFixed(1)} Hz',
                        ),
                        const SizedBox(height: 5.0),
                        _buildInspectorKeyValueRow(
                          tokens,
                          'Tempo Maestro',
                          '${widget.tempoBpm.toStringAsFixed(0)} BPM',
                        ),
                        const SizedBox(height: 5.0),
                        _buildInspectorKeyValueRow(
                          tokens,
                          'Instrumento',
                          widget.activeInstrumentName,
                        ),
                        if (widget.rightInspectorContent != null) ...[
                          const SizedBox(height: 8.0),
                          widget.rightInspectorContent!,
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8.0),
                  InkWell(
                    key: const Key('inspector_level_2_advanced_toggle'),
                    onTap: () {
                      setState(() {
                        _isInspectorLevel2Expanded =
                            !_isInspectorLevel2Expanded;
                      });
                    },
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10.0,
                        vertical: 8.0,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panelHeaderBackground,
                        borderRadius: BorderRadius.circular(tokens.radiusSmall),
                        border: Border.all(
                          color: tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isInspectorLevel2Expanded
                                ? Icons.expand_more_rounded
                                : Icons.chevron_right_rounded,
                            size: 14.0,
                            color: tokens.accentPrimary,
                          ),
                          const SizedBox(width: 4.0),
                          Expanded(
                            child: Text(
                              'PARÁMETROS DSP & MOTOR AVANZADO',
                              style: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: 9.0,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_isInspectorLevel2Expanded) ...[
                    const SizedBox(height: 6.0),
                    Container(
                      key: const Key('inspector_level_2_advanced_content'),
                      padding: const EdgeInsets.all(10.0),
                      decoration: BoxDecoration(
                        color: tokens.panelBackground,
                        borderRadius: BorderRadius.circular(tokens.radiusSmall),
                        border: Border.all(
                          color: tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildInspectorKeyValueRow(
                            tokens,
                            'Motor DSP',
                            widget.engineName,
                          ),
                          const SizedBox(height: 5.0),
                          _buildInspectorKeyValueRow(
                            tokens,
                            'Buffer & Latencia',
                            widget.audioStatusLabel ??
                                widget.bufferLatencyLabel ??
                                '256 samples • 5.3 ms',
                          ),
                          const SizedBox(height: 5.0),
                          _buildInspectorKeyValueRow(
                            tokens,
                            'Estado Audio',
                            widget.isAudioEngineActive
                                ? 'EN LÍNEA (ACTIVO)'
                                : 'EN ESPERA',
                          ),
                          const SizedBox(height: 5.0),
                          _buildInspectorKeyValueRow(
                            tokens,
                            'Vista Dual Split',
                            _isDualSplitActive
                                ? 'Habilitada'
                                : 'Simple (Canvas-First)',
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: const StudioHoverInfoViewPanel(),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorKeyValueRow(
    StudioDesignTokens tokens,
    String label,
    String value,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: tokens.textMuted, fontSize: 10.0)),
        const SizedBox(width: 8.0),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 10.0,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
