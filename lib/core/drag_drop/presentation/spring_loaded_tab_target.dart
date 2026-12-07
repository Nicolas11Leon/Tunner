import 'dart:async';

import 'package:flutter/material.dart';

import '../../design_system/studio_design_system.dart';
import '../application/studio_drag_session_controller.dart';
import '../domain/studio_drag_payload.dart';

/// Tiempo de permanencia (dwell time) en milisegundos requerido sobre una
/// pestaña de espacio de trabajo para activarla automáticamente durante una
/// sesión de arrastre (`DND-US-2.3`: Spring-Loaded Tab Navigation).
///
/// 450 ms sigue la ergonomía estándar de DAWs y sistemas de archivos de
/// escritorio: suficientemente largo para evitar cambios accidentales al cruzar
/// la barra de pestañas y suficientemente corto para mantener la fluidez de
/// arrastre entre módulos.
const int kSpringLoadedTabHoverMs = 450;

/// Altura en píxeles lógicos de la barra de progreso inferior que indica el
/// avance del temporizador spring-loaded sobre la pestaña.
const double _kSpringLoadedProgressBarHeight = 2.5;

/// Envuelve un botón de pestaña de espacio de trabajo con un
/// [DragTarget<StudioDragPayload>] spring-loaded.
///
/// Cuando el usuario mantiene un elemento arrastrado sobre la pestaña durante
/// [hoverDelayMs] milisegundos (por defecto [kSpringLoadedTabHoverMs]), se
/// invoca [onActivateTab] automáticamente para revelar el destino interno sin
/// consumir el soltado (`onWillAcceptWithDetails` siempre retorna `false`).
class SpringLoadedTabTarget extends StatefulWidget {
  final int tabIndex;
  final VoidCallback onActivateTab;
  final Widget child;
  final StudioDragSessionController? sessionController;
  final int hoverDelayMs;
  final bool isActive;
  final bool enabled;

  const SpringLoadedTabTarget({
    super.key,
    required this.tabIndex,
    required this.onActivateTab,
    required this.child,
    this.sessionController,
    this.hoverDelayMs = kSpringLoadedTabHoverMs,
    this.isActive = false,
    this.enabled = true,
  }) : assert(hoverDelayMs > 0, 'hoverDelayMs debe ser mayor que cero.');

  @override
  State<SpringLoadedTabTarget> createState() => _SpringLoadedTabTargetState();
}

class _SpringLoadedTabTargetState extends State<SpringLoadedTabTarget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;
  Timer? _hoverTimer;
  bool _isHovering = false;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.hoverDelayMs),
    );
  }

  @override
  void didUpdateWidget(covariant SpringLoadedTabTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hoverDelayMs != widget.hoverDelayMs) {
      _progressController.duration = Duration(
        milliseconds: widget.hoverDelayMs,
      );
    }
    if ((!widget.enabled || widget.isActive) &&
        (_hoverTimer != null || _isHovering)) {
      _cancelHover(notifySession: true, updateUi: false);
    }
  }

  bool _handleWillAccept(DragTargetDetails<StudioDragPayload> details) {
    if (!widget.enabled || widget.isActive) {
      return false;
    }

    _hoverTimer?.cancel();
    _hoverTimer = null;

    if (!_isHovering && mounted) {
      setState(() {
        _isHovering = true;
      });
    } else {
      _isHovering = true;
    }

    widget.sessionController?.enterTab(widget.tabIndex);
    unawaited(_progressController.forward(from: 0.0));
    _hoverTimer = Timer(
      Duration(milliseconds: widget.hoverDelayMs),
      _handleHoverTimerFired,
    );

    // Retorna false intencionalmente para no consumir el drop: el usuario
    // continúa arrastrando el payload hacia los destinos dentro de la pestaña
    // recién revelada.
    return false;
  }

  void _handleHoverTimerFired() {
    _hoverTimer = null;
    if (!mounted) return;

    final wasHovering = _isHovering;
    if (wasHovering) {
      setState(() {
        _isHovering = false;
      });
    }
    _progressController.stop();
    _progressController.reset();
    if (wasHovering) {
      widget.sessionController?.leaveTab(widget.tabIndex);
    }
    widget.onActivateTab();
  }

  void _handleLeave(StudioDragPayload? _) {
    _cancelHover(notifySession: true, updateUi: true);
  }

  void _cancelHover({required bool notifySession, required bool updateUi}) {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    final wasHovering = _isHovering;
    _isHovering = false;
    _progressController.stop();
    _progressController.reset();

    if (updateUi && mounted && wasHovering) {
      setState(() {});
    }
    if (notifySession && wasHovering) {
      widget.sessionController?.leaveTab(widget.tabIndex);
    }
  }

  @override
  void dispose() {
    _cancelHover(notifySession: true, updateUi: false);
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return DragTarget<StudioDragPayload>(
      onWillAcceptWithDetails: _handleWillAccept,
      onLeave: _handleLeave,
      builder: (context, _, _) {
        return Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            widget.child,
            if (_isHovering)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.accentPrimary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(tokens.radiusMedium),
                      border: Border.all(
                        color: tokens.accentPrimary.withValues(alpha: 0.55),
                        width: tokens.borderWidth,
                      ),
                    ),
                  ),
                ),
              ),
            if (_isHovering)
              Positioned(
                left: 2.0,
                right: 2.0,
                bottom: 0.0,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    key: Key('spring_loaded_tab_progress_${widget.tabIndex}'),
                    animation: _progressController,
                    builder: (context, _) {
                      return SizedBox(
                        height: _kSpringLoadedProgressBarHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.borderSubtle.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSmall,
                            ),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: _progressController.value.clamp(
                                0.0,
                                1.0,
                              ),
                              heightFactor: 1.0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: tokens.accentPrimary,
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusSmall,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
