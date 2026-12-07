import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../design_system/studio_design_system.dart';
import '../application/studio_drag_session_controller.dart';
import '../domain/studio_drag_payload.dart';
import 'studio_drag_ghost_overlay.dart';

/// Opacidad aplicada al origen mientras su elemento se encuentra en arrastre.
const double kDraggingSourceOpacity = 0.45;

/// Envoltorio reutilizable que convierte cualquier widget de Tunner Studio en
/// una fuente arrastrable de [StudioDragPayload].
///
/// Soporta arrastre inmediato (escritorio) o mediante pulsación prolongada
/// ([useLongPress], calibrado con [kTouchLongPressDragMs]) para listas
/// desplazables y pantallas táctiles, sincronizando automáticamente la sesión
/// global con [StudioDragSessionController] si existe en el árbol.
class StudioDraggableCard extends StatelessWidget {
  final StudioDragPayload payload;
  final Widget child;
  final bool useLongPress;
  final bool enabled;
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragEnded;
  final StudioDragSessionController? sessionController;

  const StudioDraggableCard({
    super.key,
    required this.payload,
    required this.child,
    this.useLongPress = false,
    this.enabled = true,
    this.onDragStarted,
    this.onDragEnded,
    this.sessionController,
  });

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return child;
    }

    final themeController = StudioThemeScope.controllerOf(context);
    final Widget ghost = StudioDragGhostOverlay(payload: payload);
    final Widget feedback = themeController != null
        ? StudioThemeScope(controller: themeController, child: ghost)
        : ghost;

    final Widget dimmedChild = Opacity(
      opacity: kDraggingSourceOpacity,
      child: child,
    );

    void handleDragStarted() {
      _resolveSessionController(context)?.startDrag(payload);
      onDragStarted?.call();
    }

    void handleDragCanceled(Velocity velocity, Offset offset) {
      _resolveSessionController(context)?.cancelDrag();
    }

    void handleDragEnd(DraggableDetails details) {
      onDragEnded?.call();
    }

    if (useLongPress) {
      return LongPressDraggable<StudioDragPayload>(
        data: payload,
        delay: const Duration(milliseconds: kTouchLongPressDragMs),
        feedback: feedback,
        childWhenDragging: dimmedChild,
        onDragStarted: handleDragStarted,
        onDraggableCanceled: handleDragCanceled,
        onDragEnd: handleDragEnd,
        child: child,
      );
    }

    return Draggable<StudioDragPayload>(
      data: payload,
      feedback: feedback,
      childWhenDragging: dimmedChild,
      onDragStarted: handleDragStarted,
      onDraggableCanceled: handleDragCanceled,
      onDragEnd: handleDragEnd,
      child: child,
    );
  }

  StudioDragSessionController? _resolveSessionController(BuildContext context) {
    if (sessionController != null) {
      return sessionController;
    }
    try {
      return Provider.of<StudioDragSessionController>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }
}
