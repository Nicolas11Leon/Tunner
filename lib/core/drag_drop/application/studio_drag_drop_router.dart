import '../domain/studio_drag_payload.dart';
import '../domain/studio_drop_action.dart';
import '../domain/studio_drop_target_descriptor.dart';
import 'studio_drop_compatibility_registry.dart';

class _RegisteredDropTarget {
  final StudioDropTargetDescriptor descriptor;
  final StudioDropHandler handler;

  const _RegisteredDropTarget({
    required this.descriptor,
    required this.handler,
  });
}

/// Bus desacoplado de registro, evaluación y despacho de destinos Drag & Drop.
/// 100 % Dart puro, sin singletons globales y con ciclo de vida explícito.
class StudioDragDropRouter {
  final StudioDropCompatibilityRegistry _registry;
  final Map<String, _RegisteredDropTarget> _targets =
      <String, _RegisteredDropTarget>{};

  StudioDragDropRouter({StudioDropCompatibilityRegistry? registry})
    : _registry = registry ?? const StudioDropCompatibilityRegistry();

  StudioDropCompatibilityRegistry get registry => _registry;

  /// Registra o actualiza un destino activo en el router.
  void registerTarget(
    StudioDropTargetDescriptor descriptor,
    StudioDropHandler handler,
  ) {
    _targets[descriptor.targetId] = _RegisteredDropTarget(
      descriptor: descriptor,
      handler: handler,
    );
  }

  /// Elimina un destino del router cuando el módulo o widget se desmonta.
  bool unregisterTarget(String targetId) {
    return _targets.remove(targetId) != null;
  }

  bool hasTarget(String targetId) => _targets.containsKey(targetId);

  StudioDropTargetDescriptor? descriptorFor(String targetId) =>
      _targets[targetId]?.descriptor;

  List<StudioDropTargetDescriptor> get registeredTargets =>
      List<StudioDropTargetDescriptor>.unmodifiable(
        _targets.values.map((entry) => entry.descriptor),
      );

  /// Evalúa la compatibilidad de [payload] sobre el destino [targetId].
  StudioDropResolution evaluate(
    StudioDragPayload payload,
    String targetId, {
    StudioDropModifier modifier = StudioDropModifier.none,
  }) {
    final entry = _targets[targetId];
    if (entry == null) {
      final safeId = targetId.trim().isEmpty ? '_unknown_target' : targetId;
      return StudioDropResolution(
        compatibility: StudioDropCompatibility.incompatible,
        target: StudioDropTargetDescriptor(
          targetId: safeId,
          zone: StudioDropTargetZone.shellWorkspace,
          label: 'Destino no registrado',
        ),
        payload: payload,
        incompatibilityReason:
            'El destino "$targetId" no está registrado o ya fue desmontado.',
      );
    }
    return _registry.resolve(payload, entry.descriptor, modifier: modifier);
  }

  /// Devuelve todas las resoluciones compatibles para [payload] entre los destinos registrados.
  List<StudioDropResolution> compatibleTargetsFor(
    StudioDragPayload payload, {
    StudioDropModifier modifier = StudioDropModifier.none,
  }) {
    final compatible = <StudioDropResolution>[];
    for (final entry in _targets.values) {
      final resolution = _registry.resolve(
        payload,
        entry.descriptor,
        modifier: modifier,
      );
      if (resolution.isAccepted) {
        compatible.add(resolution);
      }
    }
    return List<StudioDropResolution>.unmodifiable(compatible);
  }

  /// Evalúa y ejecuta el manejador del destino [targetId].
  Future<StudioDropExecutionResult> dispatch(
    StudioDragPayload payload,
    String targetId, {
    StudioDropModifier modifier = StudioDropModifier.none,
    StudioDropAction? overrideAction,
  }) async {
    final entry = _targets[targetId];
    if (entry == null) {
      return StudioDropExecutionResult.failure(
        'El destino "$targetId" no está registrado o ya fue desmontado.',
      );
    }

    final resolution = _registry.resolve(
      payload,
      entry.descriptor,
      modifier: modifier,
    );
    if (!resolution.isAccepted) {
      return StudioDropExecutionResult.failure(
        resolution.incompatibilityReason ??
            'Elemento incompatible con "${entry.descriptor.label}".',
      );
    }

    final StudioDropAction selectedAction;
    if (overrideAction != null) {
      final matching = resolution.allActions.where(
        (action) => action.actionId == overrideAction.actionId,
      );
      if (matching.isEmpty) {
        return StudioDropExecutionResult.failure(
          'La acción "${overrideAction.actionId}" no es válida para "${entry.descriptor.label}".',
        );
      }
      selectedAction = matching.first;
    } else {
      selectedAction = resolution.primaryAction!;
    }

    try {
      return await entry.handler(payload, selectedAction, modifier);
    } catch (error) {
      return StudioDropExecutionResult.failure(
        'Error al ejecutar "${selectedAction.label}" en "${entry.descriptor.label}": $error',
      );
    }
  }

  /// Limpia todos los destinos registrados (usado al destruir el Composition Root).
  void clear() {
    _targets.clear();
  }
}
