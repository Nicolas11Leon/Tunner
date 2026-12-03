import 'package:flutter/material.dart';
import '../../studio_design_tokens.dart';
import '../../atoms/studio_hairline.dart';
import '../../atoms/studio_theme_switcher.dart';
import '../../molecules/studio_hover_info_view.dart';
import 'studio_desktop_menus.dart';
import 'studio_desktop_shell_controller.dart';

class StudioDesktopTopBar {
  final StudioDesktopShellController ctrl;
  final StudioDesktopShellProps props;
  final StudioDesktopMenus menus;

  StudioDesktopTopBar(this.ctrl, this.props)
    : menus = StudioDesktopMenus(ctrl, props);

  Widget buildTopAppBar(BuildContext context, StudioDesignTokens tokens) {
    return Container(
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
              menus.buildTunnerMenu(context, tokens),
              menus.buildFileMenu(context, tokens),
              menus.buildWorkspaceMenu(context, tokens),
              menus.buildViewMenu(context, tokens),
              menus.buildWindowMenu(context, tokens),

              const SizedBox(width: 4),
              const StudioHairline(orientation: Axis.vertical, length: 14),
              const SizedBox(width: 4),

              // Versión / Badge
              Text(
                'Version ${props.appVersion}',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 10.0,
                  fontFamily: 'monospace',
                ),
              ),

              const SizedBox(width: 4),
              const StudioHairline(orientation: Axis.vertical, length: 14),
              const SizedBox(width: 4),

              // Breadcrumb del módulo activo
              Expanded(
                child: Text(
                  props.currentBreadcrumb,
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
                    ctrl.isSidebarVisible
                        ? Icons.view_sidebar_rounded
                        : Icons.view_sidebar_outlined,
                    size: 16,
                    color: ctrl.isSidebarVisible
                        ? tokens.accentPrimary
                        : tokens.textSecondary,
                  ),
                  tooltip: ctrl.isSidebarVisible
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
                  onPressed: ctrl.toggleSidebar,
                ),
              ),
              if (props.secondaryView != null) ...[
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
                      ctrl.isDualSplitActive
                          ? Icons.vertical_split_rounded
                          : Icons.splitscreen_rounded,
                      size: 16,
                      color: ctrl.isDualSplitActive
                          ? tokens.accentPrimary
                          : tokens.textSecondary,
                    ),
                    tooltip: ctrl.isDualSplitActive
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
                    onPressed: ctrl.toggleDualSplit,
                  ),
                ),
              ],

              const SizedBox(width: 2),
              const StudioHairline(orientation: Axis.vertical, length: 14),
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
                  onPressed: props.onOpenSearch,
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
                  onPressed: props.onOpenShortcuts,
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
                  tooltip: 'Consola Maestra de E/S & Reloj (Ctrl+Shift+I)',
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
                  onPressed: props.onOpenMasterConsole,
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
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 16,
                  color: tokens.textMuted,
                ),
                color: tokens.panelBackground,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusSmall),
                  side: BorderSide(
                    color: tokens.borderHairline,
                    width: tokens.borderWidth,
                  ),
                ),
                onSelected: (val) {
                  if (val == 'master_console') {
                    props.onOpenMasterConsole?.call();
                  }
                  if (val == 'settings') props.onOpenSettings?.call();
                  if (val == 'shortcuts') props.onOpenShortcuts();
                  if (val == 'automations') {
                    props.onOpenAutomations?.call();
                  }
                  if (val == 'customizations') {
                    props.onOpenCustomizations?.call();
                  }
                  if (val == 'about') {
                    menus.showAboutTunnerDialog(context, tokens);
                  }
                },
                itemBuilder: (ctx) => [
                  menus.buildPopupMenuItem(
                    'master_console',
                    'Consola Maestra de E/S',
                    Icons.tune_rounded,
                    tokens,
                    shortcut: 'Ctrl+Shift+I',
                  ),
                  menus.buildPopupMenuItem(
                    'settings',
                    'Ajustes del Estudio',
                    Icons.settings_outlined,
                    tokens,
                  ),
                  menus.buildPopupMenuItem(
                    'shortcuts',
                    'Atajos de Teclado',
                    Icons.keyboard_outlined,
                    tokens,
                    shortcut: '?',
                  ),
                  menus.buildPopupMenuItem(
                    'automations',
                    'Automatizaciones',
                    Icons.access_time_rounded,
                    tokens,
                  ),
                  menus.buildPopupMenuItem(
                    'customizations',
                    'Personalización Técnica',
                    Icons.tune_rounded,
                    tokens,
                  ),
                  const PopupMenuDivider(height: 8),
                  menus.buildPopupMenuItem(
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
    );
  }
}
