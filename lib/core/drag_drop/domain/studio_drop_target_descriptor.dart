import 'studio_drag_payload.dart';

/// Zonas canónicas receptoras de Drag & Drop en Tunner Studio.
enum StudioDropTargetZone {
  djDeckA,
  djDeckB,
  djHotCuePad,
  djPatchbayChannel,
  djStemsSplitter,
  djConsoleBlueprint,
  sheetMusicViewer,
  scoreEditor,
  scoreEditorAppend,
  transcriptionFft,
  vocalAutotune,
  practiceEvaluator,
  tunerReference,
  harmonicDrone,
  acousticLab,
  chordAnalyzer,
  metronomeBpm,
  modularRack,
  dockingWorkspace,
  quickActionDock,
  mediaVaultTimeline,
  navigationTreeFolder,
  guidedLessons,
  earTraining,
  harmonicTutor,
  exerciseGenerator,
  ensembleStudio,
  shellWorkspace,
}

const Object _unset = Object();

/// Descriptor inmutable de un destino activo registrado en el bus de Drag & Drop.
class StudioDropTargetDescriptor {
  final String targetId;
  final StudioDropTargetZone zone;
  final String label;
  final Set<StudioDragPayloadKind> acceptedKinds;
  final bool supportsBatch;
  final int? tabIndex;
  final Map<String, Object?> metadata;

  StudioDropTargetDescriptor({
    required String targetId,
    required this.zone,
    required String label,
    Set<StudioDragPayloadKind> acceptedKinds = const <StudioDragPayloadKind>{},
    this.supportsBatch = false,
    this.tabIndex,
    Map<String, Object?> metadata = const <String, Object?>{},
  }) : targetId = _requireNonEmpty(
         targetId,
         'targetId',
         'El targetId del destino',
       ),
       label = _requireNonEmpty(label, 'label', 'La etiqueta del destino'),
       acceptedKinds = Set<StudioDragPayloadKind>.unmodifiable(acceptedKinds),
       metadata = Map<String, Object?>.unmodifiable(
         Map<String, Object?>.from(metadata),
       ) {
    if (tabIndex != null && tabIndex! < 0) {
      throw ArgumentError.value(
        tabIndex,
        'tabIndex',
        'El índice de pestaña no puede ser negativo.',
      );
    }
  }

  StudioDropTargetDescriptor copyWith({
    String? targetId,
    StudioDropTargetZone? zone,
    String? label,
    Set<StudioDragPayloadKind>? acceptedKinds,
    bool? supportsBatch,
    Object? tabIndex = _unset,
    Map<String, Object?>? metadata,
  }) {
    return StudioDropTargetDescriptor(
      targetId: targetId ?? this.targetId,
      zone: zone ?? this.zone,
      label: label ?? this.label,
      acceptedKinds: acceptedKinds ?? this.acceptedKinds,
      supportsBatch: supportsBatch ?? this.supportsBatch,
      tabIndex: identical(tabIndex, _unset) ? this.tabIndex : tabIndex as int?,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StudioDropTargetDescriptor) return false;
    return targetId == other.targetId &&
        zone == other.zone &&
        label == other.label &&
        _setsEqual(acceptedKinds, other.acceptedKinds) &&
        supportsBatch == other.supportsBatch &&
        tabIndex == other.tabIndex &&
        _mapsEqual(metadata, other.metadata);
  }

  @override
  int get hashCode => Object.hash(
    targetId,
    zone,
    label,
    Object.hashAllUnordered(acceptedKinds),
    supportsBatch,
    tabIndex,
    _mapHash(metadata),
  );

  @override
  String toString() =>
      'StudioDropTargetDescriptor(targetId: $targetId, zone: ${zone.name}, '
      'label: "$label", supportsBatch: $supportsBatch)';

  static String _requireNonEmpty(String value, String name, String label) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, name, '$label no puede estar vacío.');
    }
    return trimmed;
  }

  static bool _setsEqual<T>(Set<T> a, Set<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    return a.containsAll(b);
  }

  static bool _mapsEqual(Map<String, Object?> a, Map<String, Object?> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  static int _mapHash(Map<String, Object?> map) {
    final keys = map.keys.toList()..sort();
    return Object.hashAll(keys.map((key) => Object.hash(key, map[key])));
  }
}
