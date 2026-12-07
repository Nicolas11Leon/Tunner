import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../design_system/studio_design_system.dart';
import '../../drag_drop/application/studio_drag_session_controller.dart';
import '../../drag_drop/domain/studio_drag_payload.dart';
import '../../drag_drop/domain/studio_drop_action.dart';
import '../../drag_drop/domain/studio_drop_target_descriptor.dart';
import '../domain/studio_dock_zone.dart';
import 'studio_dockable_panel_entity.dart';

/// Callback enriquecido para soltados direccionales sobre una zona de acoplamiento.
typedef StudioDirectionalPanelDropCallback =
    void Function(
      StudioDockablePanelEntity panel,
      StudioDockDropDirection direction,
    );

/// Área de anclaje que detecta cuando un panel arrastrado se sitúa sobre ella
/// y renderiza una vista previa direccional animada con tokens de diseño del estudio.
class StudioDockDropZoneTarget extends StatefulWidget {
  final StudioDockZone zone;
  final ValueChanged<StudioDockablePanelEntity> onPanelDropped;
  final StudioDirectionalPanelDropCallback? onPanelDroppedWithDirection;
  final StudioDockDropDirection? preferredDirection;
  final bool allowSameZoneDrop;
  final Widget child;

  const StudioDockDropZoneTarget({
    super.key,
    required this.zone,
    required this.onPanelDropped,
    required this.child,
    this.onPanelDroppedWithDirection,
    this.preferredDirection,
    this.allowSameZoneDrop = false,
  });

  @override
  State<StudioDockDropZoneTarget> createState() =>
      _StudioDockDropZoneTargetState();
}

class _StudioDockDropZoneTargetState extends State<StudioDockDropZoneTarget> {
  StudioDockDropDirection? _hoveredDirection;
  StudioDragSessionController? _registeredSession;
  bool _isSessionHovered = false;

  String get _targetId => 'dock_zone_${widget.zone.name}';

  StudioDockDropDirection get _defaultDirection {
    if (widget.preferredDirection != null) {
      return widget.preferredDirection!;
    }
    switch (widget.zone) {
      case StudioDockZone.left:
        return StudioDockDropDirection.left;
      case StudioDockZone.right:
        return StudioDockDropDirection.right;
      case StudioDockZone.bottom:
        return StudioDockDropDirection.bottom;
      case StudioDockZone.center:
      case StudioDockZone.floating:
        return StudioDockDropDirection.center;
    }
  }

  StudioDockDropDirection get _effectiveDirection =>
      _hoveredDirection ?? _defaultDirection;

  StudioDragSessionController? _maybeDragSession(BuildContext context) {
    try {
      return Provider.of<StudioDragSessionController>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = _maybeDragSession(context);
    if (!identical(session, _registeredSession)) {
      _unregisterFromSession();
      _registeredSession = session;
      _registerWithSession();
    }
  }

  @override
  void didUpdateWidget(covariant StudioDockDropZoneTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.zone != widget.zone) {
      _registeredSession?.router.unregisterTarget(
        'dock_zone_${oldWidget.zone.name}',
      );
      _registerWithSession();
    }
  }

  @override
  void dispose() {
    _unregisterFromSession();
    super.dispose();
  }

  void _registerWithSession() {
    final session = _registeredSession;
    if (session == null || session.isDisposed) return;
    session.router.registerTarget(
      StudioDropTargetDescriptor(
        targetId: _targetId,
        zone: StudioDropTargetZone.dockingWorkspace,
        label: widget.zone.displayName,
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.dockPanel,
        },
        metadata: <String, Object?>{'dockZone': widget.zone.name},
      ),
      (payload, action, modifier) async => StudioDropExecutionResult.ok(
        'Panel acoplado en ${widget.zone.displayName}.',
      ),
    );
  }

  void _unregisterFromSession() {
    final session = _registeredSession;
    if (session == null) return;
    if (_isSessionHovered && !session.isDisposed) {
      session.leaveTarget(_targetId);
    }
    _isSessionHovered = false;
    session.router.unregisterTarget(_targetId);
    _registeredSession = null;
  }

  StudioDockDropDirection _computeDirectionFromGlobalOffset(
    Offset globalOffset,
  ) {
    if (widget.preferredDirection != null) {
      return widget.preferredDirection!;
    }
    // Las zonas laterales e inferior siempre proyectan su dirección natural.
    if (widget.zone == StudioDockZone.left ||
        widget.zone == StudioDockZone.right ||
        widget.zone == StudioDockZone.bottom) {
      return _defaultDirection;
    }

    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return _defaultDirection;
    }

    final size = renderObject.size;
    if (size.width <= 0 || size.height <= 0) {
      return _defaultDirection;
    }

    final local = renderObject.globalToLocal(globalOffset);
    final dx = local.dx.clamp(0.0, size.width);
    final dy = local.dy.clamp(0.0, size.height);

    final relX = dx / size.width;
    final relY = dy / size.height;

    const edgeThreshold = 0.25;
    if (relX < edgeThreshold) {
      return StudioDockDropDirection.left;
    }
    if (relX > 1.0 - edgeThreshold) {
      return StudioDockDropDirection.right;
    }
    if (relY < edgeThreshold) {
      return StudioDockDropDirection.top;
    }
    if (relY > 1.0 - edgeThreshold) {
      return StudioDockDropDirection.bottom;
    }
    return StudioDockDropDirection.center;
  }

  Alignment _alignmentForDirection(StudioDockDropDirection direction) {
    switch (direction) {
      case StudioDockDropDirection.left:
        return Alignment.centerLeft;
      case StudioDockDropDirection.right:
        return Alignment.centerRight;
      case StudioDockDropDirection.top:
        return Alignment.topCenter;
      case StudioDockDropDirection.bottom:
        return Alignment.bottomCenter;
      case StudioDockDropDirection.center:
        return Alignment.center;
    }
  }

  double _widthFactorForDirection(StudioDockDropDirection direction) {
    switch (direction) {
      case StudioDockDropDirection.left:
      case StudioDockDropDirection.right:
        return 0.45;
      case StudioDockDropDirection.top:
      case StudioDockDropDirection.bottom:
        return 1.0;
      case StudioDockDropDirection.center:
        return 0.92;
    }
  }

  double _heightFactorForDirection(StudioDockDropDirection direction) {
    switch (direction) {
      case StudioDockDropDirection.top:
      case StudioDockDropDirection.bottom:
        return 0.45;
      case StudioDockDropDirection.left:
      case StudioDockDropDirection.right:
        return 1.0;
      case StudioDockDropDirection.center:
        return 0.92;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.of(context);

    return DragTarget<StudioDockablePanelEntity>(
      onWillAcceptWithDetails: (details) =>
          widget.allowSameZoneDrop || details.data.currentZone != widget.zone,
      onMove: (details) {
        final nextDirection = _computeDirectionFromGlobalOffset(details.offset);
        if (_hoveredDirection != nextDirection) {
          setState(() => _hoveredDirection = nextDirection);
        }
        final session = _registeredSession;
        if (!_isSessionHovered && session != null && !session.isDisposed) {
          _isSessionHovered = true;
          session.enterTarget(_targetId);
        }
      },
      onLeave: (_) {
        if (_hoveredDirection != null) {
          setState(() => _hoveredDirection = null);
        }
        if (_isSessionHovered) {
          _isSessionHovered = false;
          final session = _registeredSession;
          if (session != null && !session.isDisposed) {
            session.leaveTarget(_targetId);
          }
        }
      },
      onAcceptWithDetails: (details) {
        final resolvedDirection =
            _hoveredDirection ??
            _computeDirectionFromGlobalOffset(details.offset);
        setState(() => _hoveredDirection = null);
        _isSessionHovered = false;

        final session = _registeredSession;
        if (session != null && !session.isDisposed && session.state.isActive) {
          unawaited(session.commitDrop(targetId: _targetId));
        }

        if (widget.onPanelDroppedWithDirection != null) {
          widget.onPanelDroppedWithDirection!(details.data, resolvedDirection);
        } else {
          widget.onPanelDropped(details.data);
        }
      },
      builder: (context, candidateData, rejectedData) {
        final isHovering = candidateData.isNotEmpty;
        final activeDirection = _effectiveDirection;

        return Stack(
          children: [
            widget.child,
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: isHovering
                        ? tokens.accentPrimary.withValues(alpha: 0.08)
                        : Colors.transparent,
                    border: isHovering
                        ? Border.all(
                            color: tokens.accentPrimary.withValues(alpha: 0.45),
                            width: 1.5,
                          )
                        : null,
                  ),
                  child: isHovering
                      ? Stack(
                          children: [
                            Positioned.fill(
                              child: AnimatedAlign(
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                alignment: _alignmentForDirection(
                                  activeDirection,
                                ),
                                child: FractionallySizedBox(
                                  widthFactor: _widthFactorForDirection(
                                    activeDirection,
                                  ),
                                  heightFactor: _heightFactorForDirection(
                                    activeDirection,
                                  ),
                                  child: AnimatedContainer(
                                    key: ValueKey(
                                      'dock_drop_preview_${widget.zone.name}_${activeDirection.name}',
                                    ),
                                    duration: const Duration(milliseconds: 160),
                                    curve: Curves.easeOutCubic,
                                    margin: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: tokens.accentPrimary.withValues(
                                        alpha: 0.18,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: tokens.accentPrimary,
                                        width: 2.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Center(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.panelBackground,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: tokens.accentPrimary,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: tokens.accentPrimary.withValues(
                                        alpha: 0.35,
                                      ),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    StudioIcon(
                                      StudioIconId.uiWorkspaceLayout,
                                      color: tokens.accentPrimary,
                                      size: 16,
                                      tintCustomAsset: true,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      activeDirection.previewLabel,
                                      style: TextStyle(
                                        color: tokens.accentPrimary,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )
                      : null,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
