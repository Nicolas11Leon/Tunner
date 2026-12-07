import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../design_system/studio_design_system.dart';
import '../application/studio_drag_drop_router.dart';
import '../application/studio_drag_session_controller.dart';
import '../application/studio_drop_compatibility_registry.dart';
import '../domain/studio_drag_payload.dart';
import '../domain/studio_drop_action.dart';
import '../domain/studio_drop_target_descriptor.dart';

/// Duración de la transición magnética del borde al entrar/salir de una zona de soltado.
const Duration kDropZoneHighlightDuration = Duration(milliseconds: 140);

/// Grosor del borde magnético activo cuando el cursor sobrevuela una zona de soltado.
const double kDropZoneHoverBorderWidthPx = 2.0;

/// Grosor del borde sutil cuando existe un arrastre global compatible activo.
const double kDropZoneSubtleBorderWidthPx = 1.0;

/// Ancho máximo de la píldora contextual de acción o motivo de incompatibilidad.
const double kDropZoneHintPillMaxWidthPx = 260.0;

/// Envoltorio reutilizable que registra un destino en [StudioDragDropRouter],
/// escucha de forma granular a [StudioDragSessionController] mediante
/// [StudioDragSessionController.addTargetListener] y renderiza retroalimentación
/// magnética y píldoras contextuales basadas en [StudioDesignTokens].
class StudioDropZoneOverlay extends StatefulWidget {
  final StudioDropTargetDescriptor descriptor;
  final StudioDropHandler onDrop;
  final Widget child;
  final bool enabled;
  final StudioDragDropRouter? router;
  final StudioDragSessionController? sessionController;
  final BorderRadius? borderRadius;

  const StudioDropZoneOverlay({
    super.key,
    required this.descriptor,
    required this.onDrop,
    required this.child,
    this.enabled = true,
    this.router,
    this.sessionController,
    this.borderRadius,
  });

  @override
  State<StudioDropZoneOverlay> createState() => _StudioDropZoneOverlayState();
}

class _StudioDropZoneOverlayState extends State<StudioDropZoneOverlay> {
  static const StudioDropCompatibilityRegistry _fallbackRegistry =
      StudioDropCompatibilityRegistry();

  StudioDragSessionController? _boundController;
  StudioDragDropRouter? _boundRouter;
  String? _registeredTargetId;
  String? _listenedTargetId;

  @override
  void initState() {
    super.initState();
    _syncBindings();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBindings();
  }

  @override
  void didUpdateWidget(covariant StudioDropZoneOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.descriptor != widget.descriptor ||
        oldWidget.onDrop != widget.onDrop ||
        oldWidget.enabled != widget.enabled ||
        oldWidget.router != widget.router ||
        oldWidget.sessionController != widget.sessionController) {
      _syncBindings();
    }
  }

  @override
  void dispose() {
    _unbindController();
    _unbindRouter();
    super.dispose();
  }

  void _syncBindings() {
    final nextController =
        widget.sessionController ?? _tryReadSessionController(context);
    final nextRouter =
        widget.router ?? nextController?.router ?? _tryReadRouter(context);

    final controllerChanged =
        !identical(_boundController, nextController) ||
        _listenedTargetId != widget.descriptor.targetId ||
        !widget.enabled;

    if (controllerChanged) {
      _unbindController();
      _boundController = nextController;
      if (widget.enabled && _boundController != null) {
        _boundController!.addTargetListener(
          widget.descriptor.targetId,
          _onSessionTargetChanged,
        );
        _listenedTargetId = widget.descriptor.targetId;
      }
    }

    final routerChanged =
        !identical(_boundRouter, nextRouter) ||
        _registeredTargetId != widget.descriptor.targetId ||
        !widget.enabled;

    if (routerChanged) {
      _unbindRouter();
      _boundRouter = nextRouter;
      if (widget.enabled && _boundRouter != null) {
        _boundRouter!.registerTarget(widget.descriptor, _handleDrop);
        _registeredTargetId = widget.descriptor.targetId;
      }
    } else if (widget.enabled && _boundRouter != null) {
      _boundRouter!.registerTarget(widget.descriptor, _handleDrop);
    }
  }

  void _unbindController() {
    if (_boundController != null && _listenedTargetId != null) {
      _boundController!.removeTargetListener(
        _listenedTargetId!,
        _onSessionTargetChanged,
      );
    }
    _listenedTargetId = null;
    _boundController = null;
  }

  void _unbindRouter() {
    if (_boundRouter != null && _registeredTargetId != null) {
      _boundRouter!.unregisterTarget(_registeredTargetId!);
    }
    _registeredTargetId = null;
    _boundRouter = null;
  }

  void _onSessionTargetChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<StudioDropExecutionResult> _handleDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) {
    return widget.onDrop(payload, action, modifier);
  }

  StudioDropResolution _evaluate(StudioDragPayload payload) {
    final modifier =
        _boundController?.state.modifier ?? StudioDropModifier.none;
    if (_boundRouter != null &&
        _boundRouter!.hasTarget(widget.descriptor.targetId)) {
      return _boundRouter!.evaluate(
        payload,
        widget.descriptor.targetId,
        modifier: modifier,
      );
    }
    return _fallbackRegistry.resolve(
      payload,
      widget.descriptor,
      modifier: modifier,
    );
  }

  bool _isGlobalCompatibleDragActive() {
    final controller = _boundController;
    if (controller == null || !controller.state.isActive) {
      return false;
    }
    final payload = controller.state.activePayload;
    if (payload == null) {
      return false;
    }
    return _evaluate(payload).isAccepted;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }

    final tokens = StudioThemeScope.tokensOf(context);
    final effectiveRadius =
        widget.borderRadius ?? BorderRadius.circular(tokens.radiusMedium);

    return DragTarget<StudioDragPayload>(
      onWillAcceptWithDetails: (details) {
        final resolution = _evaluate(details.data);
        final controller = _boundController;
        if (controller != null &&
            controller.state.isActive &&
            controller.state.hoveredTargetId != widget.descriptor.targetId) {
          controller.enterTarget(widget.descriptor.targetId);
        }
        return resolution.isAccepted;
      },
      onLeave: (_) {
        final controller = _boundController;
        if (controller != null &&
            controller.state.hoveredTargetId == widget.descriptor.targetId) {
          controller.leaveTarget(widget.descriptor.targetId);
        }
      },
      onAcceptWithDetails: (details) {
        final controller = _boundController;
        if (controller != null && controller.state.isActive) {
          unawaited(
            controller.commitDrop(targetId: widget.descriptor.targetId),
          );
          return;
        }
        final router = _boundRouter;
        if (router != null && router.hasTarget(widget.descriptor.targetId)) {
          unawaited(router.dispatch(details.data, widget.descriptor.targetId));
          return;
        }
        final resolution = _evaluate(details.data);
        if (resolution.isAccepted && resolution.primaryAction != null) {
          unawaited(
            widget.onDrop(
              details.data,
              resolution.primaryAction!,
              StudioDropModifier.none,
            ),
          );
        }
      },
      builder: (context, candidateData, rejectedData) {
        final StudioDragPayload? pointerPayload = candidateData.isNotEmpty
            ? candidateData.first
            : (rejectedData.isNotEmpty
                  ? rejectedData.first as StudioDragPayload?
                  : null);

        final StudioDropResolution? hoveredResolution;
        if (pointerPayload != null) {
          hoveredResolution = _evaluate(pointerPayload);
        } else if (_boundController != null &&
            _boundController!.state.isActive &&
            _boundController!.state.hoveredTargetId ==
                widget.descriptor.targetId &&
            _boundController!.state.activePayload != null) {
          hoveredResolution =
              _boundController!.state.activeResolution ??
              _evaluate(_boundController!.state.activePayload!);
        } else {
          hoveredResolution = null;
        }

        final isHovered = hoveredResolution != null;
        final isGlobalCompatible =
            !isHovered && _isGlobalCompatibleDragActive();

        final _DropZoneVisualStyle visual = _resolveVisualStyle(
          tokens: tokens,
          hoveredResolution: hoveredResolution,
          isGlobalCompatible: isGlobalCompatible,
        );

        return Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: <Widget>[
            widget.child,
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedContainer(
                  key: ValueKey<String>(
                    'studio_drop_zone_border_${widget.descriptor.targetId}',
                  ),
                  duration: kDropZoneHighlightDuration,
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: visual.fillColor,
                    borderRadius: effectiveRadius,
                    border: Border.all(
                      color: visual.borderColor,
                      width: visual.borderWidth,
                    ),
                  ),
                ),
              ),
            ),
            if (isHovered && visual.pillLabel != null)
              Positioned(
                top: 6.0,
                right: 6.0,
                child: IgnorePointer(
                  child: _DropZoneHintPill(
                    key: ValueKey<String>(
                      'studio_drop_zone_pill_${widget.descriptor.targetId}',
                    ),
                    label: visual.pillLabel!,
                    backgroundColor: visual.pillBackgroundColor!,
                    foregroundColor: visual.pillForegroundColor!,
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  _DropZoneVisualStyle _resolveVisualStyle({
    required StudioDesignTokens tokens,
    required StudioDropResolution? hoveredResolution,
    required bool isGlobalCompatible,
  }) {
    if (hoveredResolution != null) {
      switch (hoveredResolution.compatibility) {
        case StudioDropCompatibility.compatible:
          return _DropZoneVisualStyle(
            borderColor: tokens.accentPrimary,
            fillColor: tokens.accentPrimary.withValues(alpha: 0.12),
            borderWidth: kDropZoneHoverBorderWidthPx,
            pillLabel:
                hoveredResolution.primaryAction?.label ??
                widget.descriptor.label,
            pillBackgroundColor: tokens.accentPrimary,
            pillForegroundColor: tokens.textOnAccent,
          );
        case StudioDropCompatibility.compatibleWithTranscode:
          return _DropZoneVisualStyle(
            borderColor: tokens.accentWarning,
            fillColor: tokens.accentWarning.withValues(alpha: 0.12),
            borderWidth: kDropZoneHoverBorderWidthPx,
            pillLabel:
                hoveredResolution.primaryAction?.label ??
                widget.descriptor.label,
            pillBackgroundColor: tokens.accentWarning,
            pillForegroundColor: tokens.textOnAccent,
          );
        case StudioDropCompatibility.incompatible:
          return _DropZoneVisualStyle(
            borderColor: tokens.accentDanger,
            fillColor: tokens.accentDanger.withValues(alpha: 0.12),
            borderWidth: kDropZoneHoverBorderWidthPx,
            pillLabel:
                hoveredResolution.incompatibilityReason ?? 'Incompatible',
            pillBackgroundColor: tokens.accentDanger,
            pillForegroundColor: tokens.textOnAccent,
          );
      }
    }

    if (isGlobalCompatible) {
      return _DropZoneVisualStyle(
        borderColor: tokens.accentPrimary.withValues(alpha: 0.45),
        fillColor: tokens.accentPrimary.withValues(alpha: 0.05),
        borderWidth: kDropZoneSubtleBorderWidthPx,
      );
    }

    final transparent = tokens.canvasBackground.withValues(alpha: 0.0);
    return _DropZoneVisualStyle(
      borderColor: transparent,
      fillColor: transparent,
      borderWidth: kDropZoneSubtleBorderWidthPx,
    );
  }

  static StudioDragSessionController? _tryReadSessionController(
    BuildContext context,
  ) {
    try {
      return Provider.of<StudioDragSessionController>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  static StudioDragDropRouter? _tryReadRouter(BuildContext context) {
    try {
      return Provider.of<StudioDragDropRouter>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _DropZoneVisualStyle {
  final Color borderColor;
  final Color fillColor;
  final double borderWidth;
  final String? pillLabel;
  final Color? pillBackgroundColor;
  final Color? pillForegroundColor;

  const _DropZoneVisualStyle({
    required this.borderColor,
    required this.fillColor,
    required this.borderWidth,
    this.pillLabel,
    this.pillBackgroundColor,
    this.pillForegroundColor,
  });
}

class _DropZoneHintPill extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final BorderRadius borderRadius;

  const _DropZoneHintPill({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: kDropZoneHintPillMaxWidthPx),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: borderRadius,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}
