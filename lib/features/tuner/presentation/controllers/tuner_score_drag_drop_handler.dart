import 'dart:typed_data';

import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../universal_importer/domain/parsed_score_result_entity.dart';
import 'tuner_vm_context.dart';

/// Coordinador cohesivo para operaciones Drag-and-Drop y anexado de compases
/// sobre el espacio de trabajo de partituras.
class TunerScoreDragDropHandler {
  final TunerVmContext _ctx;
  final void Function() _commitActiveScoreMutation;
  final void Function(SongPackage package) _loadSongPackage;
  final void Function(SongPackage package) _addSongPackage;
  final Future<ParsedScoreResult?> Function(Uint8List bytes, String fileName)
  _importScoreFromBytes;

  TunerScoreDragDropHandler({
    required TunerVmContext context,
    required void Function() commitActiveScoreMutation,
    required void Function(SongPackage package) loadSongPackage,
    required void Function(SongPackage package) addSongPackage,
    required Future<ParsedScoreResult?> Function(
      Uint8List bytes,
      String fileName,
    )
    importScoreFromBytes,
  }) : _ctx = context,
       _commitActiveScoreMutation = commitActiveScoreMutation,
       _loadSongPackage = loadSongPackage,
       _addSongPackage = addSongPackage,
       _importScoreFromBytes = importScoreFromBytes;

  /// Anexa todos los compases de [incomingScore] al final de la partitura activa,
  /// preservando el historial de deshacer y sincronizando con [ScoreSession].
  int appendMeasuresFromScore(HierarchicalScore incomingScore) {
    if (incomingScore.measures.isEmpty) return 0;
    _ctx.scoreEditorController.recordUndoSnapshot(_ctx.activePackage);

    final existingMeasures = _ctx.activePackage.score.measures;
    final startIndex = existingMeasures.length;
    final reindexedIncoming = <MeasureEntity>[
      for (var i = 0; i < incomingScore.measures.length; i++)
        incomingScore.measures[i].copyWith(index: startIndex + i),
    ];

    final updatedScore = _ctx.activePackage.score.copyWith(
      measures: <MeasureEntity>[...existingMeasures, ...reindexedIncoming],
    );
    _ctx.activePackage = _ctx.activePackage.copyWith(score: updatedScore);
    _commitActiveScoreMutation();
    _ctx.notifyListeners();
    return reindexedIncoming.length;
  }

  /// Decodifica (y transcodifica si es audio comprimido) [bytes] y anexa los
  /// compases resultantes al final de la partitura activa sin reemplazarla.
  Future<ParsedScoreResult?> parseAndAppendScoreFromBytes(
    Uint8List bytes,
    String fileName,
  ) async {
    _ctx.lastImportError = null;
    _ctx.isImportingFile = true;
    _ctx.notifyListeners();

    try {
      Uint8List effectiveBytes = bytes;
      String effectiveFileName = fileName;
      final dotIdx = fileName.lastIndexOf('.');
      final ext = dotIdx >= 0
          ? fileName.substring(dotIdx + 1).toLowerCase()
          : '';
      final isCompressedAudio = _ctx.audioTranscoder
          .isSupportedCompressedExtension(ext);
      if (isCompressedAudio) {
        final transcodedWav = await _ctx.audioTranscoder.transcodeToWav16BitPcm(
          bytes,
          fileExtension: ext,
        );
        if (transcodedWav == null || transcodedWav.isEmpty) {
          _ctx.lastImportError =
              'No se pudo decodificar el archivo de audio "$fileName" (.$ext).';
          return null;
        }
        effectiveBytes = transcodedWav;
        final baseTitle = dotIdx >= 0
            ? fileName.substring(0, dotIdx)
            : fileName;
        effectiveFileName = '$baseTitle.wav';
      }

      final result = await _ctx.scoreImporterService.parseScoreData(
        bytes: effectiveBytes,
        fileName: effectiveFileName,
      );
      appendMeasuresFromScore(result.package.score);
      return result;
    } catch (e) {
      _ctx.lastImportError = 'No se pudo anexar "$fileName": $e';
      _ctx.logger.warning('TunerViewModel', 'Error al anexar partitura: $e');
      return null;
    } finally {
      _ctx.isImportingFile = false;
      _ctx.notifyListeners();
    }
  }

  /// Resuelve los bytes binarios de un [StudioDragPayload] revisando primero
  /// [StudioDragPayload.bytes], luego [workspaceFileSystem] y finalmente
  /// [IStudioFileBytesReader] sobre [platformFileGateway].
  Future<Uint8List?> resolveDropPayloadBytes(StudioDragPayload payload) async {
    if (payload.hasBinaryContent) {
      return payload.bytes;
    }

    final fs = _ctx.workspaceFileSystem;
    if (fs != null) {
      final relativePath =
          (payload.metadata['relativePath'] as String?)?.trim() ??
          payload.filePath;
      if (relativePath != null && relativePath.isNotEmpty) {
        try {
          final fsBytes = await fs.fileSystemRepository.readFile(relativePath);
          if (fsBytes.isNotEmpty) {
            return fsBytes;
          }
        } catch (_) {
          // Continuar con platformFileGateway si no existe en el FS virtual
        }
      }
    }

    final filePath = payload.filePath;
    if (filePath != null &&
        filePath.isNotEmpty &&
        _ctx.platformFileGateway is IStudioFileBytesReader) {
      try {
        final reader = _ctx.platformFileGateway as IStudioFileBytesReader;
        final diskBytes = await reader.readFileBytes(filePath);
        if (diskBytes != null && diskBytes.isNotEmpty) {
          return diskBytes;
        }
      } catch (e) {
        _ctx.logger.warning(
          'TunerViewModel',
          'No se pudieron leer bytes desde "$filePath": $e',
        );
      }
    }
    return null;
  }

  /// Busca un [SongPackage] correspondiente a [payload] en metadatos,
  /// [curatedLibrary] o [workspaceScores].
  SongPackage? resolveSongPackageFromPayload(StudioDragPayload payload) {
    final directPkg = payload.metadata['songPackage'];
    if (directPkg is SongPackage) {
      return directPkg;
    }

    final candidateIds = <String>{
      payload.id,
      if (payload.metadata['songId'] is String)
        (payload.metadata['songId'] as String).trim(),
      if (payload.metadata['packageId'] is String)
        (payload.metadata['packageId'] as String).trim(),
    }..removeWhere((s) => s.isEmpty);

    final allPackages = <SongPackage>[
      ..._ctx.workspaceScores,
      ..._ctx.curatedLibrary,
    ];
    for (final pkg in allPackages) {
      if (candidateIds.contains(pkg.id)) {
        return pkg;
      }
    }

    final normalizedTitle = payload.title.trim().toLowerCase();
    for (final pkg in allPackages) {
      if (pkg.title.trim().toLowerCase() == normalizedTitle) {
        return pkg;
      }
    }
    return null;
  }

  /// Procesa un soltado de partitura u obra de Alejandría sobre el visor SMuFL
  /// o el editor de partituras (con soporte de apertura o anexado de compases).
  Future<StudioDropExecutionResult> handleNotationDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier, {
    bool forceAppend = false,
  }) async {
    final shouldAppend =
        forceAppend ||
        modifier == StudioDropModifier.shiftAppend ||
        action.actionId == 'append_score_editor';

    if (payload.kind == StudioDragPayloadKind.alexandriaSong) {
      final pkg = resolveSongPackageFromPayload(payload);
      if (pkg != null) {
        if (shouldAppend) {
          final added = appendMeasuresFromScore(pkg.score);
          return StudioDropExecutionResult.ok(
            'Anexados $added compases de "${pkg.title}" a la partitura activa.',
            undoLabel: 'Deshacer anexado',
          );
        }
        _loadSongPackage(pkg);
        return StudioDropExecutionResult.ok(
          'Partitura "${pkg.title}" cargada en el visor.',
          undoLabel: 'Deshacer carga',
        );
      }
    }

    final bytes = await resolveDropPayloadBytes(payload);
    if (bytes == null || bytes.isEmpty) {
      final fallbackPkg = resolveSongPackageFromPayload(payload);
      if (fallbackPkg != null) {
        if (shouldAppend) {
          final added = appendMeasuresFromScore(fallbackPkg.score);
          return StudioDropExecutionResult.ok(
            'Anexados $added compases de "${fallbackPkg.title}".',
            undoLabel: 'Deshacer anexado',
          );
        }
        _loadSongPackage(fallbackPkg);
        return StudioDropExecutionResult.ok(
          'Partitura "${fallbackPkg.title}" cargada.',
          undoLabel: 'Deshacer carga',
        );
      }
      return StudioDropExecutionResult.failure(
        'No se encontró contenido binario o partitura válida para "${payload.title}".',
      );
    }

    final fileName = _resolveDropFileName(payload, defaultExt: 'musicxml');
    final parsed = shouldAppend
        ? await parseAndAppendScoreFromBytes(bytes, fileName)
        : await _importScoreFromBytes(bytes, fileName);

    if (parsed == null) {
      return StudioDropExecutionResult.failure(
        _ctx.lastImportError ??
            'No se pudo decodificar la partitura "${payload.title}".',
      );
    }

    if (shouldAppend) {
      return StudioDropExecutionResult.ok(
        'Anexados ${parsed.totalMeasures} compases desde "${parsed.package.title}".',
        undoLabel: 'Deshacer anexado',
      );
    }

    return StudioDropExecutionResult.ok(
      'Partitura "${parsed.package.title}" abierta (${parsed.totalMeasures} compases).',
      undoLabel: 'Deshacer apertura',
    );
  }

  /// Procesa un soltado de audio o clip para transcripción FFT / Audio-to-Score
  /// sin bloquear el hilo UI.
  Future<StudioDropExecutionResult> handleAudioTranscriptionDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    if (payload.kind == StudioDragPayloadKind.alexandriaSong) {
      final pkg = resolveSongPackageFromPayload(payload);
      if (pkg != null) {
        _loadSongPackage(pkg);
        return StudioDropExecutionResult.ok(
          'Obra "${pkg.title}" cargada para descomposición y transcripción.',
          undoLabel: 'Deshacer carga',
        );
      }
    }

    final bytes = await resolveDropPayloadBytes(payload);
    if (bytes == null || bytes.isEmpty) {
      final takeId = payload.metadata['takeId'] as String? ?? payload.id;
      final hasTake = _ctx.recorderController.multiTrackSession.takes.any(
        (t) => t.id == takeId,
      );
      if (hasTake) {
        final conversion = _ctx.vocalPedagogyController
            .convertActiveRecordingToScorePackage(
              session: _ctx.recorderController.multiTrackSession,
              currentPitchTrack: _ctx.recorderController.rawCurrentPitchTrack,
              bpm: _ctx.bpm,
              timeSignature: _ctx.currentMeasureTimeSignature,
              takeId: takeId,
            );
        if (conversion != null) {
          _addSongPackage(conversion.package);
          return StudioDropExecutionResult.ok(
            'Toma "${payload.title}" transcrita al pentagrama (${conversion.totalNotes} notas).',
            undoLabel: 'Deshacer transcripción',
          );
        }
      }
      return StudioDropExecutionResult.failure(
        'No se pudo leer el audio de "${payload.title}" para transcripción FFT.',
      );
    }

    final fileName = _resolveDropFileName(payload, defaultExt: 'wav');
    final parsed = await _importScoreFromBytes(bytes, fileName);
    if (parsed == null) {
      return StudioDropExecutionResult.failure(
        _ctx.lastImportError ??
            'No se pudo transcribir el audio "${payload.title}".',
      );
    }

    return StudioDropExecutionResult.ok(
      'Audio "${payload.title}" transcrito (${parsed.totalMeasures} compases, ${parsed.totalNotes} notas).',
      undoLabel: 'Deshacer transcripción',
    );
  }

  static String _resolveDropFileName(
    StudioDragPayload payload, {
    required String defaultExt,
  }) {
    final path = payload.filePath;
    if (path != null && path.isNotEmpty) {
      final normalized = path.replaceAll('\\', '/');
      final base = normalized.split('/').last.trim();
      if (base.isNotEmpty) {
        return base;
      }
    }
    final ext = payload.resolvedExtension ?? defaultExt;
    final cleanTitle = payload.title.trim();
    if (cleanTitle.toLowerCase().endsWith('.$ext')) {
      return cleanTitle;
    }
    return '$cleanTitle.$ext';
  }
}
