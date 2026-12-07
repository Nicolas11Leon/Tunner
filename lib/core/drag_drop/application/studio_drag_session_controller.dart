import '../../domain/i_studio_listenable.dart';
import '../domain/studio_drag_payload.dart';
import '../domain/studio_drop_action.dart';
import 'studio_drag_drop_router.dart';

/// Fases deterministas de la máquina de estados de sesión Drag & Drop.
enum StudioDragSessionPhase {
  idle,
  dragging,
  hoveringTarget,
  hoveringTab,
  resolving,
  committed,
  rejected,
  cancelled,
}

const Object _unset = Object();

/// Instantánea inmutable del estado de la sesión de arrastre global.
class StudioDragSessionState {
  final StudioDragSessionPhase phase;
  final StudioDragPayload? activePayload;
  final String? hoveredTargetId;
  final int? hoveredTabIndex;
  final StudioDropResolution? activeResolution;
  final StudioDropModifier modifier;
  final StudioDropExecutionResult? lastResult;

  const StudioDragSessionState({
    required this.phase,
    this.activePayload,
    this.hoveredTargetId,
    this.hoveredTabIndex,
    this.activeResolution,
    this.modifier = StudioDropModifier.none,
    this.lastResult,
  });

  const StudioDragSessionState.idle()
    : phase = StudioDragSessionPhase.idle,
      activePayload = null,
      hoveredTargetId = null,
      hoveredTabIndex = null,
      activeResolution = null,
      modifier = StudioDropModifier.none,
      lastResult = null;

  bool get isActive =>
      activePayload != null &&
      (phase == StudioDragSessionPhase.dragging ||
          phase == StudioDragSessionPhase.hoveringTarget ||
          phase == StudioDragSessionPhase.hoveringTab ||
          phase == StudioDragSessionPhase.resolving);

  StudioDragSessionState copyWith({
    StudioDragSessionPhase? phase,
    Object? activePayload = _unset,
    Object? hoveredTargetId = _unset,
    Object? hoveredTabIndex = _unset,
    Object? activeResolution = _unset,
    StudioDropModifier? modifier,
    Object? lastResult = _unset,
  }) {
    return StudioDragSessionState(
      phase: phase ?? this.phase,
      activePayload: identical(activePayload, _unset)
          ? this.activePayload
          : activePayload as StudioDragPayload?,
      hoveredTargetId: identical(hoveredTargetId, _unset)
          ? this.hoveredTargetId
          : hoveredTargetId as String?,
      hoveredTabIndex: identical(hoveredTabIndex, _unset)
          ? this.hoveredTabIndex
          : hoveredTabIndex as int?,
      activeResolution: identical(activeResolution, _unset)
          ? this.activeResolution
          : activeResolution as StudioDropResolution?,
      modifier: modifier ?? this.modifier,
      lastResult: identical(lastResult, _unset)
          ? this.lastResult
          : lastResult as StudioDropExecutionResult?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StudioDragSessionState) return false;
    return phase == other.phase &&
        activePayload == other.activePayload &&
        hoveredTargetId == other.hoveredTargetId &&
        hoveredTabIndex == other.hoveredTabIndex &&
        activeResolution == other.activeResolution &&
        modifier == other.modifier &&
        lastResult == other.lastResult;
  }

  @override
  int get hashCode => Object.hash(
    phase,
    activePayload,
    hoveredTargetId,
    hoveredTabIndex,
    activeResolution,
    modifier,
    lastResult,
  );

  @override
  String toString() =>
      'StudioDragSessionState(phase: ${phase.name}, '
      'payload: ${activePayload?.id}, hoveredTarget: $hoveredTargetId, '
      'hoveredTab: $hoveredTabIndex, modifier: ${modifier.name})';
}

/// Controlador reactivo en Dart puro para la sesión global de Drag & Drop.
/// Usa [StudioPureNotifierMixin] y suscripciones granulares por `targetId`
/// para evitar reconstrucciones fuera de las zonas afectadas.
class StudioDragSessionController with StudioPureNotifierMixin {
  final StudioDragDropRouter _router;
  final Map<String, List<StudioVoidCallback>> _targetListeners =
      <String, List<StudioVoidCallback>>{};

  StudioDragSessionState _state = const StudioDragSessionState.idle();
  int _sessionGeneration = 0;
  bool _disposed = false;

  StudioDragSessionController({required StudioDragDropRouter router})
    : _router = router;

  StudioDragDropRouter get router => _router;

  StudioDragSessionState get state => _state;

  bool get isDisposed => _disposed;

  /// Suscribe un listener granular que solo recibe notificaciones cuando
  /// el estado relevante para [targetId] cambia (inicio/fin de arrastre o hover sobre ese target).
  void addTargetListener(String targetId, StudioVoidCallback listener) {
    if (_disposed) return;
    final listeners = _targetListeners.putIfAbsent(
      targetId,
      () => <StudioVoidCallback>[],
    );
    listeners.add(listener);
  }

  /// Elimina un listener granular previamente registrado para [targetId].
  void removeTargetListener(String targetId, StudioVoidCallback listener) {
    final listeners = _targetListeners[targetId];
    if (listeners == null) return;
    listeners.remove(listener);
    if (listeners.isEmpty) {
      _targetListeners.remove(targetId);
    }
  }

  /// Inicia una nueva sesión de arrastre con [payload].
  void startDrag(
    StudioDragPayload payload, {
    StudioDropModifier modifier = StudioDropModifier.none,
  }) {
    if (_disposed) return;
    _sessionGeneration++;
    _state = StudioDragSessionState(
      phase: StudioDragSessionPhase.dragging,
      activePayload: payload,
      modifier: modifier,
    );
    notifyListeners();
    _notifyAllTargetListeners();
  }

  /// Actualiza el modificador activo (`Alt`/`Shift`) y recalcula la resolución sobre el target actual.
  void updateModifier(StudioDropModifier modifier) {
    if (_disposed) return;
    final payload = _state.activePayload;
    if (payload == null || _state.phase == StudioDragSessionPhase.resolving) {
      return;
    }
    if (_state.modifier == modifier) return;

    final hoveredId = _state.hoveredTargetId;
    final updatedResolution = hoveredId != null
        ? _router.evaluate(payload, hoveredId, modifier: modifier)
        : null;

    _state = _state.copyWith(
      modifier: modifier,
      activeResolution: updatedResolution,
    );
    notifyListeners();
    if (hoveredId != null) {
      _notifyTargets(<String>{hoveredId});
    }
  }

  /// Registra el ingreso del puntero sobre un destino [targetId].
  void enterTarget(String targetId) {
    if (_disposed) return;
    final payload = _state.activePayload;
    if (payload == null || _state.phase == StudioDragSessionPhase.resolving) {
      return;
    }

    final previousTargetId = _state.hoveredTargetId;
    final resolution = _router.evaluate(
      payload,
      targetId,
      modifier: _state.modifier,
    );

    _state = _state.copyWith(
      phase: StudioDragSessionPhase.hoveringTarget,
      hoveredTargetId: targetId,
      hoveredTabIndex: null,
      activeResolution: resolution,
    );
    notifyListeners();
    _notifyTargets(<String>{?previousTargetId, targetId});
  }

  /// Registra la salida del puntero de un destino [targetId].
  void leaveTarget(String targetId) {
    if (_disposed) return;
    if (_state.hoveredTargetId != targetId ||
        _state.phase == StudioDragSessionPhase.resolving) {
      return;
    }

    _state = _state.copyWith(
      phase: _state.activePayload != null
          ? StudioDragSessionPhase.dragging
          : StudioDragSessionPhase.idle,
      hoveredTargetId: null,
      activeResolution: null,
    );
    notifyListeners();
    _notifyTargets(<String>{targetId});
  }

  /// Registra el ingreso del puntero sobre una pestaña [tabIndex] (para auto-switch / spring-loading).
  void enterTab(int tabIndex) {
    if (_disposed) return;
    if (_state.activePayload == null ||
        _state.phase == StudioDragSessionPhase.resolving) {
      return;
    }

    final previousTargetId = _state.hoveredTargetId;
    _state = _state.copyWith(
      phase: StudioDragSessionPhase.hoveringTab,
      hoveredTabIndex: tabIndex,
      hoveredTargetId: null,
      activeResolution: null,
    );
    notifyListeners();
    if (previousTargetId != null) {
      _notifyTargets(<String>{previousTargetId});
    }
  }

  /// Registra la salida del puntero de una pestaña [tabIndex].
  void leaveTab(int tabIndex) {
    if (_disposed) return;
    if (_state.hoveredTabIndex != tabIndex ||
        _state.phase == StudioDragSessionPhase.resolving) {
      return;
    }

    _state = _state.copyWith(
      phase: _state.activePayload != null
          ? StudioDragSessionPhase.dragging
          : StudioDragSessionPhase.idle,
      hoveredTabIndex: null,
    );
    notifyListeners();
  }

  /// Confirma y despacha el soltado sobre [targetId] (o el target actualmente hovered).
  Future<StudioDropExecutionResult> commitDrop({
    String? targetId,
    StudioDropAction? overrideAction,
  }) async {
    if (_disposed) {
      return const StudioDropExecutionResult.failure(
        'La sesión de arrastre ya fue liberada.',
      );
    }

    if (_state.phase == StudioDragSessionPhase.resolving) {
      return const StudioDropExecutionResult.failure(
        'Ya existe una operación de soltado en curso.',
      );
    }

    final payload = _state.activePayload;
    if (payload == null) {
      return const StudioDropExecutionResult.failure(
        'No hay ningún elemento activo siendo arrastrado.',
      );
    }

    final effectiveTargetId = targetId ?? _state.hoveredTargetId;
    if (effectiveTargetId == null || effectiveTargetId.trim().isEmpty) {
      const failure = StudioDropExecutionResult.failure(
        'No hay un destino válido bajo el cursor.',
      );
      _state = const StudioDragSessionState(
        phase: StudioDragSessionPhase.rejected,
        lastResult: failure,
      );
      notifyListeners();
      _notifyAllTargetListeners();
      return failure;
    }

    final generation = _sessionGeneration;
    final modifier = _state.modifier;
    final resolution = _router.evaluate(
      payload,
      effectiveTargetId,
      modifier: modifier,
    );

    _state = _state.copyWith(
      phase: StudioDragSessionPhase.resolving,
      hoveredTargetId: effectiveTargetId,
      hoveredTabIndex: null,
      activeResolution: resolution,
    );
    notifyListeners();
    _notifyTargets(<String>{effectiveTargetId});

    final result = await _router.dispatch(
      payload,
      effectiveTargetId,
      modifier: modifier,
      overrideAction: overrideAction,
    );

    if (_disposed || generation != _sessionGeneration) {
      return const StudioDropExecutionResult.failure(
        'La operación de arrastre fue cancelada antes de completarse.',
      );
    }

    _state = StudioDragSessionState(
      phase: result.success
          ? StudioDragSessionPhase.committed
          : StudioDragSessionPhase.rejected,
      lastResult: result,
    );
    notifyListeners();
    _notifyAllTargetListeners();
    return result;
  }

  /// Cancela inmediatamente la sesión activa (tecla Escape o pérdida de foco).
  void cancelDrag() {
    if (_disposed) return;
    _sessionGeneration++;
    if (_state.phase == StudioDragSessionPhase.idle &&
        _state.activePayload == null) {
      return;
    }

    _state = const StudioDragSessionState(
      phase: StudioDragSessionPhase.cancelled,
    );
    notifyListeners();
    _notifyAllTargetListeners();
  }

  /// Limpia el estado terminal (`committed`, `rejected`, `cancelled`) volviendo a `idle`.
  void clearFeedback() {
    if (_disposed) return;
    if (_state.phase == StudioDragSessionPhase.idle &&
        _state.lastResult == null) {
      return;
    }
    if (_state.isActive) return;

    _state = const StudioDragSessionState.idle();
    notifyListeners();
  }

  /// Consulta rápida de compatibilidad para pintar estados visuales en destinos.
  bool isTargetCompatible(
    String targetId, {
    StudioDragPayload? payloadOverride,
  }) {
    final payload = payloadOverride ?? _state.activePayload;
    if (payload == null) return false;
    return _router
        .evaluate(payload, targetId, modifier: _state.modifier)
        .isAccepted;
  }

  void _notifyTargets(Set<String> targetIds) {
    if (_disposed) return;
    for (final targetId in targetIds) {
      final listeners = _targetListeners[targetId];
      if (listeners == null || listeners.isEmpty) continue;
      final snapshot = List<StudioVoidCallback>.of(listeners, growable: false);
      for (final listener in snapshot) {
        listener();
      }
    }
  }

  void _notifyAllTargetListeners() {
    if (_disposed || _targetListeners.isEmpty) return;
    _notifyTargets(Set<String>.of(_targetListeners.keys));
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _sessionGeneration++;
    _targetListeners.clear();
    super.dispose();
  }
}
