import '../../file_system/domain/studio_file_system_node.dart';
import '../../file_system/domain/studio_file_type.dart';
import 'studio_drag_payload.dart';

/// Mapeador puro de dominio que convierte nodos del sistema de archivos del
/// estudio ([StudioFileEntity] / [StudioFileType]) en payloads canónicos
/// [StudioDragPayload] para el bus universal de Drag & Drop.
class StudioFileDragPayloadMapper {
  const StudioFileDragPayloadMapper._();

  /// Mapea un [StudioFileType] a su [StudioDragPayloadKind] canónico.
  static StudioDragPayloadKind kindForFileType(StudioFileType fileType) {
    switch (fileType) {
      case StudioFileType.score:
        return StudioDragPayloadKind.scoreFile;
      case StudioFileType.audioWav:
        return StudioDragPayloadKind.audioFile;
      case StudioFileType.tuningPreset:
        return StudioDragPayloadKind.tuningPreset;
      case StudioFileType.rackTool:
        return StudioDragPayloadKind.rackTool;
      case StudioFileType.djBlueprint:
        return StudioDragPayloadKind.djBlueprint;
      case StudioFileType.project:
        return StudioDragPayloadKind.projectBundle;
      case StudioFileType.genericFile:
        return StudioDragPayloadKind.mediaClip;
    }
  }

  /// Construye un [StudioDragPayload] inmutable a partir de un [StudioFileEntity],
  /// preservando ruta, extensión, color y metadatos acústicos (`bpm`, `referenceHz`)
  /// cuando estén disponibles explícitamente o en [StudioFileEntity.payload].
  static StudioDragPayload fromFileEntity(
    StudioFileEntity file, {
    double? bpm,
    double? referenceHz,
    String? toolId,
    String? subtitle,
  }) {
    final kind = kindForFileType(file.fileType);
    final payloadMap = _extractMap(file.payload);

    final resolvedBpm =
        _positiveFiniteDouble(bpm) ??
        _positiveFiniteDouble(payloadMap?['bpm']) ??
        _positiveFiniteDouble(payloadMap?['defaultBpm']);

    final resolvedReferenceHz =
        _positiveFiniteDouble(referenceHz) ??
        _positiveFiniteDouble(payloadMap?['referenceHz']) ??
        _positiveFiniteDouble(payloadMap?['referencePitchHz']);

    final resolvedExtension = file.extension.trim().isNotEmpty
        ? file.extension
        : file.fileType.extension;

    final resolvedToolId =
        toolId ??
        (kind == StudioDragPayloadKind.rackTool
            ? (payloadMap?['toolId']?.toString() ?? file.id)
            : null);

    final metadata = <String, Object?>{
      'nodeId': file.id,
      'relativePath': file.relativePath,
      'sizeBytes': file.sizeBytes,
      'fileType': file.fileType.name,
      'bpm': ?resolvedBpm,
      'referenceHz': ?resolvedReferenceHz,
    };

    return StudioDragPayload(
      id: file.id,
      kind: kind,
      title: file.name,
      subtitle: subtitle ?? file.fileType.displayName,
      filePath: file.relativePath,
      extension: resolvedExtension,
      toolId: resolvedToolId,
      bpm: resolvedBpm,
      referenceHz: resolvedReferenceHz,
      colorHex: file.fileType.colorHex,
      metadata: metadata,
    );
  }

  static Map<Object?, Object?>? _extractMap(dynamic value) {
    if (value is Map<Object?, Object?>) {
      return value;
    }
    return null;
  }

  static double? _positiveFiniteDouble(Object? raw) {
    if (raw is num) {
      final d = raw.toDouble();
      if (d.isFinite && d > 0) return d;
    }
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      if (parsed != null && parsed.isFinite && parsed > 0) return parsed;
    }
    return null;
  }
}
