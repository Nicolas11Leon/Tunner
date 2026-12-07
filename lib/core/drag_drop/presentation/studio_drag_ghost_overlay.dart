import 'package:flutter/material.dart';

import '../../design_system/studio_design_system.dart';
import '../domain/studio_drag_payload.dart';

/// Distancia mínima de desplazamiento (en píxeles lógicos) antes de promover
/// un gesto de puntero a sesión de arrastre activo, evitando disparos accidentales.
const double kDragStartSlopPx = 6.0;

/// Duración de pulsación prolongada (en milisegundos) requerida en interfaces
/// táctiles o listas desplazables para iniciar un arrastre sin competir con el scroll.
const int kTouchLongPressDragMs = 220;

/// Ancho máximo de la tarjeta flotante OLED durante el arrastre.
const double kDragGhostMaxWidthPx = 280.0;

/// Ancho mínimo de la tarjeta flotante OLED durante el arrastre.
const double kDragGhostMinWidthPx = 168.0;

/// Tarjeta flotante OLED que representa visualmente un [StudioDragPayload]
/// mientras es arrastrado por el usuario sobre el espacio de trabajo.
///
/// Está envuelta en [RepaintBoundary] y [MaterialType.transparency] para aislar
/// la capa de composición y respetar exclusivamente los tokens de [StudioDesignTokens].
class StudioDragGhostOverlay extends StatelessWidget {
  final StudioDragPayload payload;

  const StudioDragGhostOverlay({super.key, required this.payload});

  bool get _showsBatchPill =>
      payload.batchItems.length > 1 ||
      payload.kind == StudioDragPayloadKind.multiItemBatch;

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final extensionLabel = payload.resolvedExtension?.toUpperCase();
    final bpmLabel = _formatBpm(payload.bpm);
    final keyLabel = payload.musicalKey;
    final hasBadges =
        extensionLabel != null || bpmLabel != null || keyLabel != null;

    return RepaintBoundary(
      child: IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: kDragGhostMinWidthPx,
              maxWidth: kDragGhostMaxWidthPx,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.elevatedSurface.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(tokens.radiusMedium),
                border: Border.all(
                  color: tokens.borderFocus.withValues(alpha: 0.85),
                  width: tokens.borderWidth,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: tokens.canvasBackground.withValues(alpha: 0.65),
                    blurRadius: 16.0,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10.0,
                  vertical: 8.0,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        StudioIcon(
                          _iconForKind(payload.kind),
                          size: 16.0,
                          color: tokens.accentPrimary,
                          tintCustomAsset: true,
                        ),
                        const SizedBox(width: 8.0),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                payload.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                ),
                              ),
                              if (payload.subtitle != null) ...<Widget>[
                                const SizedBox(height: 2.0),
                                Text(
                                  payload.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w400,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_showsBatchPill) ...<Widget>[
                          const SizedBox(width: 8.0),
                          _BatchCountPill(
                            count: payload.itemCount,
                            tokens: tokens,
                          ),
                        ],
                      ],
                    ),
                    if (hasBadges) ...<Widget>[
                      const SizedBox(height: 6.0),
                      Wrap(
                        spacing: 4.0,
                        runSpacing: 4.0,
                        children: <Widget>[
                          if (extensionLabel != null)
                            StudioBadge(
                              label: extensionLabel,
                              accentColor: tokens.accentPrimary,
                            ),
                          if (bpmLabel != null)
                            StudioBadge(
                              label: bpmLabel,
                              accentColor: tokens.accentSecondary,
                            ),
                          if (keyLabel != null)
                            StudioBadge(
                              label: keyLabel,
                              accentColor: tokens.accentSuccess,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String? _formatBpm(double? bpm) {
    if (bpm == null) return null;
    final formatted = bpm % 1 == 0
        ? bpm.toStringAsFixed(0)
        : bpm.toStringAsFixed(1);
    return '$formatted BPM';
  }

  static StudioIconId _iconForKind(StudioDragPayloadKind kind) {
    switch (kind) {
      case StudioDragPayloadKind.audioFile:
        return StudioIconId.fileWavAudio;
      case StudioDragPayloadKind.scoreFile:
        return StudioIconId.fileMusicXmlMidi;
      case StudioDragPayloadKind.alexandriaSong:
        return StudioIconId.moduleScoreSheet;
      case StudioDragPayloadKind.tuningPreset:
        return StudioIconId.filePreset;
      case StudioDragPayloadKind.rackTool:
        return StudioIconId.moduleRack;
      case StudioDragPayloadKind.djBlueprint:
        return StudioIconId.moduleDjConsole;
      case StudioDragPayloadKind.dockPanel:
        return StudioIconId.uiWorkspaceLayout;
      case StudioDragPayloadKind.mediaClip:
        return StudioIconId.moduleRecorder;
      case StudioDragPayloadKind.projectBundle:
        return StudioIconId.fileFolder;
      case StudioDragPayloadKind.multiItemBatch:
        return StudioIconId.uiAddRemove;
    }
  }
}

class _BatchCountPill extends StatelessWidget {
  final int count;
  final StudioDesignTokens tokens;

  const _BatchCountPill({required this.count, required this.tokens});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.accentPrimary,
        borderRadius: BorderRadius.circular(tokens.radiusSmall),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
        child: Text(
          '+$count',
          style: TextStyle(
            color: tokens.textOnAccent,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
