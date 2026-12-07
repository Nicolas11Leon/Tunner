import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../design_system/studio_design_system.dart';
import '../../drag_drop/application/studio_drag_session_controller.dart';
import '../../drag_drop/domain/studio_drag_payload.dart';
import '../domain/studio_dock_zone.dart';
import 'studio_dockable_panel_entity.dart';

/// Tarjeta de ventana desacoplable y arrastrable tipo DAW profesional.
class StudioDockableWindowCard extends StatelessWidget {
  final StudioDockablePanelEntity panel;
  final Widget child;
  final ValueChanged<StudioDockZone>? onMoveToZone;
  final VoidCallback? onClose;
  final VoidCallback? onToggleMaximize;
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragCompleted;
  final GestureDragUpdateCallback? onHeaderPanUpdate;
  final bool isMaximized;

  const StudioDockableWindowCard({
    super.key,
    required this.panel,
    required this.child,
    this.onMoveToZone,
    this.onClose,
    this.onToggleMaximize,
    this.onDragStarted,
    this.onDragCompleted,
    this.onHeaderPanUpdate,
    this.isMaximized = false,
  });

  StudioDragSessionController? _maybeDragSession(BuildContext context) {
    try {
      return Provider.of<StudioDragSessionController>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  StudioDragPayload _buildDockDragPayload() {
    final safeTitle = panel.title.trim().isEmpty ? panel.id : panel.title;
    return StudioDragPayload(
      id: 'dock_panel_${panel.id}',
      kind: StudioDragPayloadKind.dockPanel,
      title: safeTitle,
      subtitle: panel.subtitle.trim().isEmpty
          ? panel.currentZone.displayName
          : panel.subtitle,
      panelId: panel.id,
      metadata: <String, Object?>{'currentZone': panel.currentZone.name},
    );
  }

  void _handleDragStarted(BuildContext context) {
    _maybeDragSession(context)?.startDrag(_buildDockDragPayload());
    onDragStarted?.call();
  }

  void _handleDragEnded(BuildContext context, {required bool wasAccepted}) {
    final session = _maybeDragSession(context);
    if (session != null &&
        session.state.isActive &&
        session.state.phase != StudioDragSessionPhase.resolving) {
      if (!wasAccepted) {
        session.cancelDrag();
      } else {
        // Si el destino no resolvió commitDrop, cerrar la sesión sin quedar bloqueada.
        session.cancelDrag();
        session.clearFeedback();
      }
    }
    onDragCompleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.of(context);

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: tokens.borderHairline, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar con agarrador Draggable y atajo de doble clic
          GestureDetector(
            onDoubleTap: onToggleMaximize,
            onPanUpdate: onHeaderPanUpdate,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              decoration: BoxDecoration(
                color: tokens.panelHeaderBackground,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(8.0),
                ),
                border: Border(
                  bottom: BorderSide(color: tokens.borderHairline),
                ),
              ),
              child: Row(
                children: [
                  // Agarrador de Arrastre (Draggable Grip)
                  Draggable<StudioDockablePanelEntity>(
                    key: ValueKey('dock_drag_handle_${panel.id}'),
                    data: panel,
                    onDragStarted: () => _handleDragStarted(context),
                    onDragEnd: (details) => _handleDragEnded(
                      context,
                      wasAccepted: details.wasAccepted,
                    ),
                    onDraggableCanceled: (_, _) =>
                        _handleDragEnded(context, wasAccepted: false),
                    feedback: Material(
                      color: Colors.transparent,
                      child: Container(
                        width: 280,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.elevatedSurface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: tokens.accentPrimary,
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: tokens.canvasBackground.withValues(
                                alpha: 0.8,
                              ),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              panel.icon,
                              color: tokens.accentPrimary,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                panel.title,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            StudioIcon(
                              StudioIconId.uiWorkspaceLayout,
                              color: tokens.accentPrimary,
                              size: 14,
                              tintCustomAsset: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                    childWhenDragging: Opacity(
                      opacity: 0.3,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          child: StudioIcon(
                            StudioIconId.uiWorkspaceLayout,
                            size: 16,
                            color: tokens.textSecondary,
                            tintCustomAsset: true,
                          ),
                        ),
                      ),
                    ),
                    child: Tooltip(
                      message: 'Arrastrar para reubicar panel',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          child: StudioIcon(
                            StudioIconId.uiWorkspaceLayout,
                            size: 16,
                            color: tokens.textSecondary,
                            tintCustomAsset: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(panel.icon, size: 15, color: tokens.accentPrimary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      panel.title,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),

                  // Botones de Acción Directa de Acoplamiento Rápido (1-Click)
                  if (onMoveToZone != null) ...[
                    if (panel.currentZone != StudioDockZone.left)
                      IconButton(
                        tooltip: 'Mover al Panel Izquierdo',
                        icon: StudioIcon(
                          StudioIconId.transportRewind,
                          size: 14,
                          color: tokens.textSecondary,
                          tintCustomAsset: true,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        onPressed: () =>
                            onMoveToZone?.call(StudioDockZone.left),
                      ),
                    if (panel.currentZone != StudioDockZone.center)
                      IconButton(
                        tooltip: 'Mover al Panel Central',
                        icon: StudioIcon(
                          StudioIconId.uiSearch,
                          size: 14,
                          color: tokens.textSecondary,
                          tintCustomAsset: true,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        onPressed: () =>
                            onMoveToZone?.call(StudioDockZone.center),
                      ),
                    if (panel.currentZone != StudioDockZone.right)
                      IconButton(
                        tooltip: 'Mover al Panel Derecho',
                        icon: StudioIcon(
                          StudioIconId.transportForward,
                          size: 14,
                          color: tokens.textSecondary,
                          tintCustomAsset: true,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        onPressed: () =>
                            onMoveToZone?.call(StudioDockZone.right),
                      ),
                    if (panel.currentZone != StudioDockZone.bottom)
                      IconButton(
                        tooltip: 'Mover al Panel Inferior',
                        icon: StudioIcon(
                          StudioIconId.uiSidebarToggle,
                          size: 14,
                          color: tokens.textSecondary,
                          tintCustomAsset: true,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        onPressed: () =>
                            onMoveToZone?.call(StudioDockZone.bottom),
                      ),
                    if (panel.currentZone != StudioDockZone.floating)
                      IconButton(
                        key: Key('float_window_btn_${panel.id}'),
                        tooltip: 'Desacoplar en Ventana Flotante Libre',
                        icon: StudioIcon(
                          StudioIconId.uiWorkspaceLayout,
                          size: 14,
                          color: tokens.accentPrimary,
                          tintCustomAsset: true,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        onPressed: () =>
                            onMoveToZone?.call(StudioDockZone.floating),
                      ),
                  ],

                  // Selector rápido de zona de anclaje (Quick Move desplegable)
                  PopupMenuButton<StudioDockZone>(
                    tooltip: 'Menú de zonas',
                    icon: StudioIcon(
                      StudioIconId.uiWorkspaceLayout,
                      size: 15,
                      color: tokens.textSecondary,
                      tintCustomAsset: true,
                    ),
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(22, 22),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    color: tokens.elevatedSurface,
                    padding: EdgeInsets.zero,
                    itemBuilder: (ctx) => StudioDockZone.values.map((zone) {
                      final isCurrent = panel.currentZone == zone;
                      return PopupMenuItem<StudioDockZone>(
                        value: zone,
                        child: Row(
                          children: [
                            StudioIcon(
                              isCurrent
                                  ? StudioIconId.uiLock
                                  : StudioIconId.uiAddRemove,
                              size: 14,
                              color: isCurrent
                                  ? tokens.accentPrimary
                                  : tokens.textSecondary,
                              tintCustomAsset: true,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              zone.displayName,
                              style: TextStyle(
                                color: isCurrent
                                    ? tokens.accentPrimary
                                    : tokens.textPrimary,
                                fontSize: 12,
                                fontWeight: isCurrent
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onSelected: onMoveToZone,
                  ),

                  // Botón Maximizar / Restaurar
                  if (onToggleMaximize != null) ...[
                    IconButton(
                      tooltip: isMaximized
                          ? 'Restaurar'
                          : 'Maximizar (Doble clic en barra)',
                      icon: StudioIcon(
                        StudioIconId.uiWorkspaceLayout,
                        size: 16,
                        color: tokens.textSecondary,
                        tintCustomAsset: true,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      onPressed: onToggleMaximize,
                    ),
                  ],

                  // Botón Cerrar
                  if (panel.isClosable && onClose != null) ...[
                    IconButton(
                      tooltip: 'Cerrar Panel',
                      icon: StudioIcon(
                        StudioIconId.uiCloseConfirm,
                        size: 15,
                        color: tokens.textSecondary,
                        tintCustomAsset: true,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      onPressed: onClose,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Cuerpo de la Ventana aislado con RepaintBoundary para alto rendimiento
          Expanded(child: RepaintBoundary(child: child)),
        ],
      ),
    );
  }
}
