import 'package:flutter/material.dart';
import '../../studio_design_tokens.dart';
import '../../domain/studio_workspace_tab_spec.dart';
import '../../molecules/studio_hover_info_view.dart';
import 'studio_desktop_shell_controller.dart';

class StudioDesktopInspectorPrompt {
  final StudioDesktopShellController ctrl;
  final StudioDesktopShellProps props;

  const StudioDesktopInspectorPrompt(this.ctrl, this.props);

  Widget buildSidebarUtilityItem({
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

  Widget buildStudioPromptBar(StudioDesignTokens tokens) {
    return InkWell(
      onTap: () => props.onCommandSubmitted?.call('help'),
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
                props.engineName,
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

  Widget buildRightContextualInspectorPanel(StudioDesignTokens tokens) {
    final tabs = StudioWorkspaceTabSpec.canonicalTabs;
    final activeSpec =
        (props.currentTabIndex >= 0 && props.currentTabIndex < tabs.length)
        ? tabs[props.currentTabIndex]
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
                  onTap: ctrl.toggleInspector,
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
                        buildInspectorKeyValueRow(
                          tokens,
                          'Espacio Activo',
                          props.activeTabId ??
                              activeSpec?.windowMenuTitle ??
                              'Estudio',
                        ),
                        const SizedBox(height: 5.0),
                        buildInspectorKeyValueRow(
                          tokens,
                          'Referencia A4',
                          '${props.a4Hz.toStringAsFixed(1)} Hz',
                        ),
                        const SizedBox(height: 5.0),
                        buildInspectorKeyValueRow(
                          tokens,
                          'Tempo Maestro',
                          '${props.tempoBpm.toStringAsFixed(0)} BPM',
                        ),
                        const SizedBox(height: 5.0),
                        buildInspectorKeyValueRow(
                          tokens,
                          'Instrumento',
                          props.activeInstrumentName,
                        ),
                        if (props.rightInspectorContent != null) ...[
                          const SizedBox(height: 8.0),
                          props.rightInspectorContent!,
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8.0),
                  InkWell(
                    key: const Key('inspector_level_2_advanced_toggle'),
                    onTap: () {
                      ctrl.updateState(() {
                        ctrl.isInspectorLevel2Expanded =
                            !ctrl.isInspectorLevel2Expanded;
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
                            ctrl.isInspectorLevel2Expanded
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
                  if (ctrl.isInspectorLevel2Expanded) ...[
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
                          buildInspectorKeyValueRow(
                            tokens,
                            'Motor DSP',
                            props.engineName,
                          ),
                          const SizedBox(height: 5.0),
                          buildInspectorKeyValueRow(
                            tokens,
                            'Buffer & Latencia',
                            props.audioStatusLabel ??
                                props.bufferLatencyLabel ??
                                '256 samples • 5.3 ms',
                          ),
                          const SizedBox(height: 5.0),
                          buildInspectorKeyValueRow(
                            tokens,
                            'Estado Audio',
                            props.isAudioEngineActive
                                ? 'EN LÍNEA (ACTIVO)'
                                : 'EN ESPERA',
                          ),
                          const SizedBox(height: 5.0),
                          buildInspectorKeyValueRow(
                            tokens,
                            'Vista Dual Split',
                            ctrl.isDualSplitActive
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

  Widget buildInspectorKeyValueRow(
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
