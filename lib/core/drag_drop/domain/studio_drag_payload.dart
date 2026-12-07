import 'dart:typed_data';

/// Clasificación canónica de los datos transferibles mediante Drag & Drop
/// dentro de Tunner Studio.
enum StudioDragPayloadKind {
  audioFile,
  scoreFile,
  alexandriaSong,
  tuningPreset,
  rackTool,
  djBlueprint,
  dockPanel,
  mediaClip,
  projectBundle,
  multiItemBatch,
}

const Object _unset = Object();

/// Entidad inmutable de dominio puro que representa un elemento o lote
/// arrastrado dentro de Tunner Studio.
class StudioDragPayload {
  final String id;
  final StudioDragPayloadKind kind;
  final String title;
  final String? subtitle;
  final String? filePath;
  final Uint8List? bytes;
  final String? extension;
  final String? toolId;
  final String? panelId;
  final double? bpm;
  final String? musicalKey;
  final double? referenceHz;
  final int? colorHex;
  final Map<String, Object?> metadata;
  final List<StudioDragPayload> batchItems;

  StudioDragPayload({
    required String id,
    required this.kind,
    required String title,
    String? subtitle,
    String? filePath,
    Uint8List? bytes,
    String? extension,
    String? toolId,
    String? panelId,
    this.bpm,
    String? musicalKey,
    this.referenceHz,
    this.colorHex,
    Map<String, Object?> metadata = const <String, Object?>{},
    List<StudioDragPayload> batchItems = const <StudioDragPayload>[],
  }) : id = _requireNonEmpty(id, 'id', 'El identificador del payload'),
       title = _requireNonEmpty(title, 'title', 'El título del payload'),
       subtitle = _normalizeOptionalString(subtitle),
       filePath = _normalizeOptionalString(filePath),
       bytes = bytes == null ? null : Uint8List.fromList(bytes),
       extension = _normalizeExtension(extension),
       toolId = _normalizeOptionalString(toolId),
       panelId = _normalizeOptionalString(panelId),
       musicalKey = _normalizeOptionalString(musicalKey),
       metadata = Map<String, Object?>.unmodifiable(
         Map<String, Object?>.from(metadata),
       ),
       batchItems = List<StudioDragPayload>.unmodifiable(batchItems) {
    if (bpm != null && (!bpm!.isFinite || bpm! <= 0)) {
      throw ArgumentError.value(
        bpm,
        'bpm',
        'El BPM debe ser un número finito mayor a cero.',
      );
    }
    if (referenceHz != null && (!referenceHz!.isFinite || referenceHz! <= 0)) {
      throw ArgumentError.value(
        referenceHz,
        'referenceHz',
        'La frecuencia de referencia debe ser un número finito mayor a cero.',
      );
    }
    if (kind == StudioDragPayloadKind.multiItemBatch) {
      if (this.batchItems.isEmpty) {
        throw ArgumentError.value(
          batchItems,
          'batchItems',
          'Un payload multiItemBatch requiere al menos un elemento.',
        );
      }
      for (final item in this.batchItems) {
        if (item.kind == StudioDragPayloadKind.multiItemBatch) {
          throw ArgumentError.value(
            batchItems,
            'batchItems',
            'Un lote multiItemBatch no puede contener lotes anidados sin aplanar.',
          );
        }
      }
    } else if (this.batchItems.isNotEmpty) {
      throw ArgumentError.value(
        batchItems,
        'batchItems',
        'Solo los payloads de tipo multiItemBatch pueden contener batchItems.',
      );
    }
  }

  /// Construye un payload compuesto a partir de múltiples elementos,
  /// aplanando cualquier lote anidado de forma determinista.
  factory StudioDragPayload.batch({
    required String id,
    required List<StudioDragPayload> items,
    String? title,
    String? subtitle,
    int? colorHex,
    Map<String, Object?> metadata = const <String, Object?>{},
  }) {
    if (items.isEmpty) {
      throw ArgumentError.value(
        items,
        'items',
        'No se puede crear un lote vacío.',
      );
    }
    final flattened = <StudioDragPayload>[];
    for (final item in items) {
      if (item.kind == StudioDragPayloadKind.multiItemBatch) {
        flattened.addAll(item.batchItems);
      } else {
        flattened.add(item);
      }
    }
    if (flattened.isEmpty) {
      throw ArgumentError.value(
        items,
        'items',
        'No se encontraron elementos válidos para el lote.',
      );
    }
    final resolvedTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : '${flattened.length} elementos';

    return StudioDragPayload(
      id: id,
      kind: StudioDragPayloadKind.multiItemBatch,
      title: resolvedTitle,
      subtitle: subtitle,
      colorHex: colorHex,
      metadata: metadata,
      batchItems: flattened,
    );
  }

  bool get isBatch => kind == StudioDragPayloadKind.multiItemBatch;

  int get itemCount => isBatch ? batchItems.length : 1;

  bool get hasBinaryContent => bytes != null && bytes!.isNotEmpty;

  bool get hasFilePath => filePath != null && filePath!.isNotEmpty;

  /// Retorna la extensión explícita o la deduce desde [filePath] en minúsculas
  /// sin punto inicial.
  String? get resolvedExtension {
    if (extension != null) return extension;
    final path = filePath;
    if (path == null) return null;
    final normalizedPath = path.replaceAll('\\', '/');
    final fileName = normalizedPath.split('/').last;
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex >= fileName.length - 1) {
      return null;
    }
    return _normalizeExtension(fileName.substring(dotIndex + 1));
  }

  StudioDragPayload copyWith({
    String? id,
    StudioDragPayloadKind? kind,
    String? title,
    Object? subtitle = _unset,
    Object? filePath = _unset,
    Object? bytes = _unset,
    Object? extension = _unset,
    Object? toolId = _unset,
    Object? panelId = _unset,
    Object? bpm = _unset,
    Object? musicalKey = _unset,
    Object? referenceHz = _unset,
    Object? colorHex = _unset,
    Map<String, Object?>? metadata,
    List<StudioDragPayload>? batchItems,
  }) {
    return StudioDragPayload(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      subtitle: identical(subtitle, _unset)
          ? this.subtitle
          : subtitle as String?,
      filePath: identical(filePath, _unset)
          ? this.filePath
          : filePath as String?,
      bytes: identical(bytes, _unset) ? this.bytes : bytes as Uint8List?,
      extension: identical(extension, _unset)
          ? this.extension
          : extension as String?,
      toolId: identical(toolId, _unset) ? this.toolId : toolId as String?,
      panelId: identical(panelId, _unset) ? this.panelId : panelId as String?,
      bpm: identical(bpm, _unset) ? this.bpm : bpm as double?,
      musicalKey: identical(musicalKey, _unset)
          ? this.musicalKey
          : musicalKey as String?,
      referenceHz: identical(referenceHz, _unset)
          ? this.referenceHz
          : referenceHz as double?,
      colorHex: identical(colorHex, _unset) ? this.colorHex : colorHex as int?,
      metadata: metadata ?? this.metadata,
      batchItems: batchItems ?? this.batchItems,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StudioDragPayload) return false;
    return id == other.id &&
        kind == other.kind &&
        title == other.title &&
        subtitle == other.subtitle &&
        filePath == other.filePath &&
        _bytesEqual(bytes, other.bytes) &&
        extension == other.extension &&
        toolId == other.toolId &&
        panelId == other.panelId &&
        bpm == other.bpm &&
        musicalKey == other.musicalKey &&
        referenceHz == other.referenceHz &&
        colorHex == other.colorHex &&
        _mapsEqual(metadata, other.metadata) &&
        _listsEqual(batchItems, other.batchItems);
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    title,
    subtitle,
    filePath,
    bytes == null ? null : Object.hashAll(bytes!),
    extension,
    toolId,
    panelId,
    bpm,
    musicalKey,
    referenceHz,
    colorHex,
    _mapHash(metadata),
    Object.hashAll(batchItems),
  );

  @override
  String toString() =>
      'StudioDragPayload(id: $id, kind: ${kind.name}, title: "$title", '
      'extension: $resolvedExtension, itemCount: $itemCount)';

  static String _requireNonEmpty(String value, String name, String label) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, name, '$label no puede estar vacío.');
    }
    return trimmed;
  }

  static String? _normalizeOptionalString(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _normalizeExtension(String? raw) {
    if (raw == null) return null;
    var normalized = raw.trim().toLowerCase();
    while (normalized.startsWith('.')) {
      normalized = normalized.substring(1);
    }
    return normalized.isEmpty ? null : normalized;
  }

  static bool _bytesEqual(Uint8List? a, Uint8List? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _listsEqual<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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
