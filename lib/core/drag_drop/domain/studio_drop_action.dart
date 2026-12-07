import 'studio_drag_payload.dart';
import 'studio_drop_target_descriptor.dart';

/// Estado de compatibilidad entre un [StudioDragPayload] y un [StudioDropTargetDescriptor].
enum StudioDropCompatibility {
  compatible,
  compatibleWithTranscode,
  incompatible,
}

/// Modificador de teclado activo durante la operación de soltado.
enum StudioDropModifier { none, altSecondary, shiftAppend }

/// Acción concreta ejecutable al soltar un payload sobre un destino.
class StudioDropAction {
  final String actionId;
  final String label;
  final String description;
  final bool isPrimary;
  final bool requiresTranscode;

  StudioDropAction({
    required String actionId,
    required String label,
    required String description,
    this.isPrimary = true,
    this.requiresTranscode = false,
  }) : actionId = _requireNonEmpty(actionId, 'actionId', 'El actionId'),
       label = _requireNonEmpty(label, 'label', 'La etiqueta de la acción'),
       description = description.trim();

  StudioDropAction copyWith({
    String? actionId,
    String? label,
    String? description,
    bool? isPrimary,
    bool? requiresTranscode,
  }) {
    return StudioDropAction(
      actionId: actionId ?? this.actionId,
      label: label ?? this.label,
      description: description ?? this.description,
      isPrimary: isPrimary ?? this.isPrimary,
      requiresTranscode: requiresTranscode ?? this.requiresTranscode,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StudioDropAction) return false;
    return actionId == other.actionId &&
        label == other.label &&
        description == other.description &&
        isPrimary == other.isPrimary &&
        requiresTranscode == other.requiresTranscode;
  }

  @override
  int get hashCode =>
      Object.hash(actionId, label, description, isPrimary, requiresTranscode);

  @override
  String toString() =>
      'StudioDropAction(actionId: $actionId, label: "$label", '
      'isPrimary: $isPrimary, requiresTranscode: $requiresTranscode)';

  static String _requireNonEmpty(String value, String name, String label) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, name, '$label no puede estar vacío.');
    }
    return trimmed;
  }
}

/// Resultado declarativo de evaluar la compatibilidad entre un payload y un destino.
class StudioDropResolution {
  final StudioDropCompatibility compatibility;
  final StudioDropAction? primaryAction;
  final List<StudioDropAction> secondaryActions;
  final String? incompatibilityReason;
  final StudioDropTargetDescriptor target;
  final StudioDragPayload payload;

  StudioDropResolution({
    required this.compatibility,
    required this.target,
    required this.payload,
    this.primaryAction,
    List<StudioDropAction> secondaryActions = const <StudioDropAction>[],
    String? incompatibilityReason,
  }) : secondaryActions = List<StudioDropAction>.unmodifiable(secondaryActions),
       incompatibilityReason = _normalizeOptionalString(incompatibilityReason) {
    if (compatibility == StudioDropCompatibility.incompatible) {
      if (this.incompatibilityReason == null) {
        throw ArgumentError.value(
          incompatibilityReason,
          'incompatibilityReason',
          'Una resolución incompatible debe indicar incompatibilityReason.',
        );
      }
    } else if (primaryAction == null) {
      throw ArgumentError.value(
        primaryAction,
        'primaryAction',
        'Una resolución compatible debe incluir primaryAction.',
      );
    }
  }

  bool get isAccepted => compatibility != StudioDropCompatibility.incompatible;

  bool get requiresTranscode =>
      compatibility == StudioDropCompatibility.compatibleWithTranscode;

  List<StudioDropAction> get allActions => <StudioDropAction>[
    ?primaryAction,
    ...secondaryActions,
  ];

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StudioDropResolution) return false;
    return compatibility == other.compatibility &&
        primaryAction == other.primaryAction &&
        _listsEqual(secondaryActions, other.secondaryActions) &&
        incompatibilityReason == other.incompatibilityReason &&
        target == other.target &&
        payload == other.payload;
  }

  @override
  int get hashCode => Object.hash(
    compatibility,
    primaryAction,
    Object.hashAll(secondaryActions),
    incompatibilityReason,
    target,
    payload,
  );

  @override
  String toString() =>
      'StudioDropResolution(compatibility: ${compatibility.name}, '
      'target: ${target.targetId}, primaryAction: ${primaryAction?.actionId})';

  static String? _normalizeOptionalString(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static bool _listsEqual<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Resultado de ejecutar una acción de soltado sobre un handler registrado.
class StudioDropExecutionResult {
  final bool success;
  final String message;
  final String? undoLabel;
  final bool canUndo;

  const StudioDropExecutionResult({
    required this.success,
    required this.message,
    this.undoLabel,
    this.canUndo = false,
  });

  const StudioDropExecutionResult.ok(
    this.message, {
    this.undoLabel,
    bool? canUndo,
  }) : success = true,
       canUndo = canUndo ?? (undoLabel != null);

  const StudioDropExecutionResult.failure(this.message)
    : success = false,
      undoLabel = null,
      canUndo = false;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StudioDropExecutionResult) return false;
    return success == other.success &&
        message == other.message &&
        undoLabel == other.undoLabel &&
        canUndo == other.canUndo;
  }

  @override
  int get hashCode => Object.hash(success, message, undoLabel, canUndo);

  @override
  String toString() =>
      'StudioDropExecutionResult(success: $success, message: "$message", '
      'canUndo: $canUndo)';
}

/// Contrato de manejador asíncrono invocado por el router al despachar un soltado.
typedef StudioDropHandler =
    Future<StudioDropExecutionResult> Function(
      StudioDragPayload payload,
      StudioDropAction action,
      StudioDropModifier modifier,
    );
