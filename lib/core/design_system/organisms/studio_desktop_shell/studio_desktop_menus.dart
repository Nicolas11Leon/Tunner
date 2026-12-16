import 'dart:async';
import 'package:flutter/material.dart';
import '../../studio_design_tokens.dart';
import '../../atoms/studio_hairline.dart';
import '../../atoms/studio_icon.dart';
import '../../domain/studio_icon_catalog.dart';
import '../../domain/studio_workspace_tab_spec.dart';
import 'studio_desktop_shell_controller.dart';

class StudioDesktopMenus {
  final StudioDesktopShellController ctrl;
  final StudioDesktopShellProps props;

  const StudioDesktopMenus(this.ctrl, this.props);

  Widget buildTunnerMenu(BuildContext context, StudioDesignTokens tokens) {
    return buildTopPopupMenu(
      context: context,
      label: 'Tunner',
      tokens: tokens,
      isBrand: true,
      onSelected: (val) {
        if (val == 'about') showAboutTunnerDialog(context, tokens);
        if (val == 'shortcuts') props.onOpenShortcuts();
        if (val == 'settings') props.onOpenSettings?.call();
      },
      items: [
        buildPopupMenuItem(
          'about',
          'Acerca de Tunner',
          Icons.info_outline_rounded,
          tokens,
        ),
        buildPopupMenuItem(
          'shortcuts',
          'Guía de Atajos de Teclado',
          Icons.keyboard_outlined,
          tokens,
          shortcut: '?',
        ),
        buildPopupMenuItem(
          'settings',
          'Preferencias del Estudio...',
          Icons.tune_rounded,
          tokens,
          shortcut: 'Ctrl+,',
        ),
      ],
    );
  }

  Widget buildFileMenu(BuildContext context, StudioDesignTokens tokens) {
    return buildTopPopupMenu(
      context: context,
      label: 'Archivos',
      tokens: tokens,
      onSelected: (val) {
        if (val == 'new_file') props.onMenuNewScore?.call();
        if (val == 'open_file') props.onMenuImportFile?.call();
        if (val == 'save') props.onMenuSaveWorkspace?.call();
        if (val == 'save_as') props.onMenuSaveAs?.call();
        if (val == 'import_file') props.onMenuImportFile?.call();
        if (val == 'export_file') props.onMenuExport?.call();
        if (val == 'open_in_explorer') {
          props.onMenuOpenWorkspaceInExplorer?.call();
        }
      },
      items: [
        buildPopupMenuItem(
          'new_file',
          'Nuevo Archivo / Partitura...',
          Icons.note_add_outlined,
          tokens,
          shortcut: 'Ctrl+N',
          iconId: StudioIconId.fileNew,
        ),
        buildPopupMenuItem(
          'open_file',
          'Abrir Archivo...',
          Icons.file_open_outlined,
          tokens,
          shortcut: 'Ctrl+O',
          iconId: StudioIconId.fileOpen,
        ),
        const PopupMenuDivider(height: 8),
        buildPopupMenuItem(
          'save',
          'Guardar',
          Icons.save_outlined,
          tokens,
          shortcut: 'Ctrl+S',
          iconId: StudioIconId.fileSave,
        ),
        buildPopupMenuItem(
          'save_as',
          'Guardar como...',
          Icons.save_as_outlined,
          tokens,
          shortcut: 'Ctrl+Shift+S',
          iconId: StudioIconId.fileSave,
        ),
        const PopupMenuDivider(height: 8),
        buildPopupMenuItem(
          'import_file',
          'Importar (MusicXML / MIDI / Audio / PDF)...',
          Icons.drive_folder_upload_outlined,
          tokens,
          iconId: StudioIconId.fileMusicXmlMidi,
        ),
        buildPopupMenuItem(
          'export_file',
          'Exportar (PDF / MusicXML / MIDI / Stems)...',
          Icons.ios_share_outlined,
          tokens,
          iconId: StudioIconId.fileExportPdf,
        ),
        const PopupMenuDivider(height: 8),
        buildPopupMenuItem(
          'open_in_explorer',
          'Abrir carpeta en explorador del sistema',
          Icons.folder_open_rounded,
          tokens,
          iconId: StudioIconId.fileFolder,
        ),
      ],
    );
  }

  Widget buildWorkspaceMenu(BuildContext context, StudioDesignTokens tokens) {
    return buildTopPopupMenu(
      context: context,
      label: 'Workspace',
      tokens: tokens,
      onSelected: (val) {
        if (val == 'new_score') props.onMenuNewScore?.call();
        if (val == 'import_file') props.onMenuImportFile?.call();
        if (val == 'new_preset') props.onMenuNewPreset?.call();
        if (val == 'save_workspace') props.onMenuSaveWorkspace?.call();
        if (val == 'reset_workspace') props.onMenuResetWorkspace?.call();
      },
      items: [
        buildPopupMenuItem(
          'new_score',
          'Nueva Partitura...',
          Icons.post_add_rounded,
          tokens,
          shortcut: 'Ctrl+N',
        ),
        buildPopupMenuItem(
          'import_file',
          'Importar Archivo Universal...',
          Icons.file_open_outlined,
          tokens,
          shortcut: 'Ctrl+O',
        ),
        buildPopupMenuItem(
          'new_preset',
          'Nuevo Preset de Afinación...',
          Icons.bookmark_add_outlined,
          tokens,
        ),
        const PopupMenuDivider(height: 8),
        buildPopupMenuItem(
          'save_workspace',
          'Guardar Estado de Sesión',
          Icons.save_outlined,
          tokens,
          shortcut: 'Ctrl+S',
        ),
        buildPopupMenuItem(
          'reset_workspace',
          'Reiniciar Espacio de Trabajo',
          Icons.refresh_rounded,
          tokens,
        ),
      ],
    );
  }

  Widget buildViewMenu(BuildContext context, StudioDesignTokens tokens) {
    return buildTopPopupMenu(
      context: context,
      label: 'View',
      tokens: tokens,
      onSelected: (val) {
        if (val == 'toggle_sidebar') ctrl.toggleSidebar();
        if (val == 'toggle_dual_split') ctrl.toggleDualSplit();
        if (val == 'toggle_command_prompt') ctrl.toggleCommandPromptBar();
        if (val == 'toggle_rack') props.onMenuToggleRack?.call();
        if (val == 'search') props.onOpenSearch();
        if (val == 'automations') props.onOpenAutomations?.call();
        if (val == 'customizations') props.onOpenCustomizations?.call();
        if (val == 'spectrogram') props.onOpenSpectrogram?.call();
      },
      items: [
        buildPopupMenuItem(
          'toggle_sidebar',
          'Alternar Barra Lateral',
          Icons.view_sidebar_rounded,
          tokens,
          shortcut: 'Ctrl+B',
        ),
        buildPopupMenuItem(
          'toggle_dual_split',
          'Alternar Vista Dividida Dual',
          Icons.vertical_split_rounded,
          tokens,
          shortcut: 'Ctrl+Shift+D',
        ),
        buildPopupMenuItem(
          'toggle_command_prompt',
          ctrl.isCommandPromptVisible
              ? 'Ocultar Barra de Comandos CLI'
              : 'Mostrar Barra de Comandos CLI',
          Icons.terminal,
          tokens,
          shortcut: 'Ctrl+~',
        ),
        const PopupMenuDivider(height: 8),
        buildPopupMenuItem(
          'search',
          'Búsqueda Rápida Omnibox',
          Icons.search_rounded,
          tokens,
          shortcut: 'Ctrl+K',
        ),
        buildPopupMenuItem(
          'toggle_rack',
          'Rack Modular de Estudio',
          Icons.developer_board_rounded,
          tokens,
          shortcut: 'F2',
        ),
        buildPopupMenuItem(
          'spectrogram',
          'Espectrograma FFT Pantalla Completa',
          Icons.graphic_eq_rounded,
          tokens,
        ),
        const PopupMenuDivider(height: 8),
        buildPopupMenuItem(
          'automations',
          'Panel de Automatizaciones',
          Icons.access_time_rounded,
          tokens,
        ),
        buildPopupMenuItem(
          'customizations',
          'Personalización Técnica DSP',
          Icons.tune_rounded,
          tokens,
        ),
      ],
    );
  }

  Widget buildWindowMenu(BuildContext context, StudioDesignTokens tokens) {
    return buildTopPopupMenu(
      context: context,
      label: 'Window',
      tokens: tokens,
      onSelected: (val) {
        final spec = StudioWorkspaceTabSpec.findById(val);
        if (spec != null) {
          props.onNavigateToTabIndex?.call(spec.index);
        }
      },
      items: StudioWorkspaceTabSpec.canonicalTabs
          .map(
            (spec) => buildPopupMenuItem(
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

  Widget buildTopPopupMenu({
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

  PopupMenuItem<String> buildPopupMenuItem(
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

  void showAboutTunnerDialog(BuildContext context, StudioDesignTokens tokens) {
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
                      Expanded(
                        child: Column(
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
                              'Version ${props.appVersion} • Licencia Libre y Abierta',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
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
}
