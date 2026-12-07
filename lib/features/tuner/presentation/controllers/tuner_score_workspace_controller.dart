import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../../core/file_system/domain/studio_file_type.dart';
import '../../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../audio_synthesizer/domain/stem_export_entity.dart';
import '../../../exercise_generator/domain/algorithmic_exercise_generator.dart';
import '../../../instrument/domain/instrument_profile_entity.dart';
import '../../../pedagogy_report/domain/pedagogical_report_models.dart';
import '../../../universal_importer/domain/parsed_score_result_entity.dart';
import '../../domain/tuning_preset_entity.dart';
import 'tuner_vm_context.dart';

/// Controlador cohesivo responsable del espacio de trabajo de partituras,
/// biblioteca curada, presets de afinación, importación de archivos
/// y delegación de edición de partitura hacia [ScoreEditorController].
class TunerScoreWorkspaceController {
  final TunerVmContext _ctx;

  TunerScoreWorkspaceController(this._ctx);

  void selectAndPreviewScoreNote(int noteIndex) {
    final notes = _ctx.currentMeasureNotes;
    if (noteIndex < 0 || noteIndex >= notes.length) return;
    _ctx.selectedScoreNoteIndex = noteIndex;
    _ctx.scorePlaybackCoordinator.previewNote(notes[noteIndex]);
    _ctx.notifyListeners();
  }

  void clearSelectedScoreNote() {
    _ctx.selectedScoreNoteIndex = null;
    _ctx.notifyListeners();
  }

  Future<ParsedScoreResult?> importScoreFromBytes(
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
              'No se pudo decodificar el archivo de audio "$fileName" (.$ext). Verifique que sea un archivo de audio válido.';
          _ctx.logger.warning(
            'TunerViewModel',
            'No se pudo decodificar el audio comprimido "$fileName" (.$ext).',
          );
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
      addSongPackage(result.package);
      _ctx.workspaceScores.removeWhere((p) => p.id == result.package.id);
      _ctx.workspaceScores.insert(0, result.package);

      if (_ctx.workspaceFileSystem != null) {
        try {
          final isAudioFile =
              isCompressedAudio ||
              ext == 'wav' ||
              ext == 'pcm' ||
              ext == 'aif' ||
              ext == 'aiff';
          final folderName = isAudioFile
              ? 'Tomas de Audio & WAV'
              : 'Partituras & Notación';
          final targetFolder = '/$folderName';
          final fileType = isAudioFile
              ? StudioFileType.audioWav
              : StudioFileType.score;

          String? targetFolderId;
          for (final node in _ctx.workspaceFileSystem!.rootFolder.children) {
            if (node.relativePath == targetFolder || node.name == folderName) {
              targetFolderId = node.id;
              break;
            }
          }
          targetFolderId ??= _ctx.workspaceFileSystem!
              .createFolder(
                name: folderName,
                parentFolderId: _ctx.workspaceFileSystem!.rootFolder.id,
              )
              .id;

          _ctx.workspaceFileSystem!.createFile(
            name: effectiveFileName,
            parentFolderId: targetFolderId,
            fileType: fileType,
            sizeBytes: effectiveBytes.length,
            initialBytes: effectiveBytes,
          );
        } catch (fsError) {
          _ctx.logger.warning(
            'TunerViewModel',
            'No se pudo persistir copia de "$effectiveFileName" en el proyecto: $fsError',
          );
        }
      }

      await _ctx.triggerAutoSave();
      return result;
    } catch (e) {
      _ctx.lastImportError = 'No se pudo importar "$fileName": $e';
      _ctx.logger.warning('TunerViewModel', 'Error al importar partitura: $e');
      return null;
    } finally {
      _ctx.isImportingFile = false;
      _ctx.notifyListeners();
    }
  }

  SongPackage createWorkspaceScore({
    required String title,
    required int bpm,
    required TimeSignature timeSignature,
    int initialMeasures = 4,
  }) {
    final validMeasures = List.generate(
      math.max(1, initialMeasures),
      (idx) => MeasureEntity(
        index: idx,
        timeSignature: timeSignature,
        notes: [
          HierarchicalNote.rest(
            startTick: 0,
            durationTicks: timeSignature.totalTicks,
          ),
        ],
      ),
    );

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: validMeasures,
    );

    final pkg = SongPackage(
      id: 'pkg_${DateTime.now().microsecondsSinceEpoch}_${++_ctx.workspaceIdSequence}',
      title: title,
      composer: 'Compositor Tunner',
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.beginner,
      defaultBpm: bpm,
      score: score,
      tracks: const [],
    );

    _ctx.workspaceScores.removeWhere((s) => s.id == pkg.id);
    _ctx.workspaceScores.insert(0, pkg);
    addSongPackage(pkg);
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
    return pkg;
  }

  SongPackage importPresetToWorkspace(SongPackage preset) {
    final cloned = preset.copyWith(
      id: 'score_${DateTime.now().microsecondsSinceEpoch}_${++_ctx.workspaceIdSequence}',
    );
    _ctx.workspaceScores.removeWhere((s) => s.id == cloned.id);
    _ctx.workspaceScores.insert(0, cloned);
    addSongPackage(cloned);
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
    return cloned;
  }

  void deleteWorkspaceScore(String id) {
    _ctx.workspaceScores.removeWhere((s) => s.id == id);
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  Future<ParsedScoreResult?> importScoreFromFilePicker() async {
    _ctx.lastImportError = null;
    try {
      final picked = await _ctx.platformFileGateway.pickFile(
        allowedExtensions: const [
          'mp3',
          'wav',
          'flac',
          'ogg',
          'm4a',
          'aac',
          'opus',
          'musicxml',
          'xml',
          'mxl',
          'mid',
          'midi',
          'abc',
          'pdf',
        ],
      );

      if (picked == null) {
        _ctx.lastImportError = null;
        return null;
      }

      if (picked.bytes == null || picked.bytes!.isEmpty) {
        _ctx.lastImportError =
            'El archivo seleccionado "${picked.name}" está vacío o no pudo leerse.';
        _ctx.notifyListeners();
        return null;
      }

      return await importScoreFromBytes(picked.bytes!, picked.name);
    } catch (e) {
      _ctx.lastImportError = 'Error al seleccionar archivo: $e';
      _ctx.logger.warning(
        'TunerViewModel',
        'Error al seleccionar archivo en FilePicker: $e',
      );
      _ctx.notifyListeners();
      return null;
    }
  }

  void saveCustomTuningPreset(TuningPresetEntity preset) {
    _ctx.tuningPresets.removeWhere((p) => p.id == preset.id);
    _ctx.tuningPresets.insert(0, preset);
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  void deleteCustomTuningPreset(String id) {
    _ctx.tuningPresets.removeWhere((p) => p.id == id);
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  void addSongPackage(SongPackage package) {
    _ctx.curatedLibrary.removeWhere((p) => p.id == package.id);
    _ctx.curatedLibrary.insert(0, package);
    loadSongPackage(package);
  }

  void loadSongPackage(SongPackage package) {
    _ctx.activePackage = package;
    _ctx.bpm = package.defaultBpm;
    _ctx.customTimeSignatureOverride = null;

    _ctx.mixerConsole = MixerConsoleEntity(
      metronomeTrack: _ctx.mixerConsole.metronomeTrack,
      stems: package.tracks,
    );

    if (_ctx.vocalPedagogyController.isMinusOneActive) {
      _ctx.mixerConsole = _ctx.vocalPedagogyController.setMinusOneUserTrack(
        activePackage: package,
        mixerConsole: _ctx.mixerConsole,
        trackId:
            _ctx.vocalPedagogyController.activeMinusOneSession!.userTrackId,
      );
    }

    _ctx.isCountingIn = false;
    _ctx.countInBeat = 0;
    _ctx.currentSubTick = -1;
    _ctx.currentMeasureIndex = 0;
    _ctx.measureHistory.clear();
    _ctx.lastEvaluatedNote = null;
    _ctx.activeEvaluations.clear();
    syncActivePackageToScoreSession();
    _ctx.notifyListeners();
  }

  void commitActiveScoreMutation() {
    final workspaceIdx = _ctx.workspaceScores.indexWhere(
      (s) => s.id == _ctx.activePackage.id,
    );
    if (workspaceIdx >= 0) {
      _ctx.workspaceScores[workspaceIdx] = _ctx.activePackage;
    } else {
      _ctx.workspaceScores.insert(0, _ctx.activePackage);
    }
    final curatedIdx = _ctx.curatedLibrary.indexWhere(
      (s) => s.id == _ctx.activePackage.id,
    );
    if (curatedIdx >= 0) {
      _ctx.curatedLibrary[curatedIdx] = _ctx.activePackage;
    }
    unawaited(_ctx.triggerAutoSave());
    syncActivePackageToScoreSession();
  }

  void syncActivePackageToScoreSession() {
    if (_ctx.isApplyingRemoteScoreSync) return;
    final callback = _ctx.onScoreSessionUpdated;
    if (callback != null) {
      callback(
        _ctx.activePackage.score,
        scoreId: _ctx.activePackage.id,
        composer: _ctx.activePackage.composer,
      );
    } else if (_ctx.activePackage.id == _ctx.scoreSession.activeScoreId) {
      _ctx.scoreSession.updateActiveScore(
        _ctx.activePackage.score,
        composer: _ctx.activePackage.composer,
        songPackage: _ctx.activePackage,
      );
    } else {
      _ctx.scoreSession.setActiveScore(
        _ctx.activePackage.score,
        scoreId: _ctx.activePackage.id,
        composer: _ctx.activePackage.composer,
        songPackage: _ctx.activePackage,
      );
    }
  }

  void insertOrUpdateScoreNote({
    required int measureIndex,
    required int startTick,
    required int durationTicks,
    required String noteName,
    bool playAudibleFeedback = true,
  }) {
    _ctx.activePackage = _ctx.scoreEditorController.insertOrUpdateScoreNote(
      activePackage: _ctx.activePackage,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: noteName,
      referencePitch: _ctx.referencePitch,
      bpm: _ctx.bpm,
      playAudibleFeedback: playAudibleFeedback,
    );
    _ctx.onValidatePerformance?.call();
    commitActiveScoreMutation();
    _ctx.notifyListeners();
  }

  void insertScoreChordNotes({
    required int measureIndex,
    required int startTick,
    required int durationTicks,
    required List<String> noteNames,
    bool playAudibleFeedback = true,
  }) {
    _ctx.activePackage = _ctx.scoreEditorController.insertScoreChordNotes(
      activePackage: _ctx.activePackage,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteNames: noteNames,
      referencePitch: _ctx.referencePitch,
      bpm: _ctx.bpm,
      playAudibleFeedback: playAudibleFeedback,
    );
    _ctx.onValidatePerformance?.call();
    commitActiveScoreMutation();
    _ctx.notifyListeners();
  }

  void deleteScoreNote({required int measureIndex, required int startTick}) {
    _ctx.activePackage = _ctx.scoreEditorController.deleteScoreNote(
      activePackage: _ctx.activePackage,
      measureIndex: measureIndex,
      startTick: startTick,
    );
    commitActiveScoreMutation();
    _ctx.notifyListeners();
  }

  void undoScoreEdit() {
    final prev = _ctx.scoreEditorController.undoScoreEdit(_ctx.activePackage);
    if (prev != null) {
      _ctx.activePackage = prev;
      commitActiveScoreMutation();
      _ctx.notifyListeners();
    }
  }

  void redoScoreEdit() {
    final next = _ctx.scoreEditorController.redoScoreEdit(_ctx.activePackage);
    if (next != null) {
      _ctx.activePackage = next;
      commitActiveScoreMutation();
      _ctx.notifyListeners();
    }
  }

  void addScoreMeasure() {
    _ctx.activePackage = _ctx.scoreEditorController.addScoreMeasure(
      _ctx.activePackage,
    );
    commitActiveScoreMutation();
    _ctx.notifyListeners();
  }

  void removeScoreMeasure(int measureIndex) {
    _ctx.activePackage = _ctx.scoreEditorController.removeScoreMeasure(
      _ctx.activePackage,
      measureIndex,
    );
    if (_ctx.currentMeasureIndex >= _ctx.activePackage.totalMeasures) {
      _ctx.currentMeasureIndex = _ctx.activePackage.totalMeasures - 1;
    }
    commitActiveScoreMutation();
    _ctx.notifyListeners();
  }

  void transposeActiveScore(int semitones) {
    final transposed = _ctx.scoreEditorController.transposeActiveScore(
      _ctx.activePackage,
      semitones,
    );
    if (transposed != null) {
      _ctx.activePackage = transposed;
      commitActiveScoreMutation();
      _ctx.notifyListeners();
    }
  }

  void transposeActiveScoreForInstrument(
    InstrumentProfileEntity targetInstrument,
  ) {
    final transposed = _ctx.scoreEditorController
        .transposeActiveScoreForInstrument(
          _ctx.activePackage,
          targetInstrument,
        );
    if (transposed != null) {
      _ctx.activePackage = transposed;
      commitActiveScoreMutation();
      _ctx.notifyListeners();
    }
  }

  PedagogicalSessionData get currentPedagogicalSessionData {
    final TimbreAnalysisResult timbre =
        (_ctx.activeTimbreAnalysis.harmonics.isNotEmpty &&
            (_ctx.activeTimbreAnalysis.fundamentalHz - _ctx.frequency).abs() <
                2.0)
        ? _ctx.activeTimbreAnalysis
        : ((_ctx.frequency > 20.0 && _ctx.latestAudioSamples != null)
              ? _ctx.harmonicAnalyzer.analyze(
                  fundamentalHz: _ctx.frequency,
                  samples: _ctx.latestAudioSamples,
                  sampleRate: _ctx.effectiveSampleRateHzValue,
                )
              : TimbreAnalysisResult.empty);
    return _ctx.scoreEditorController.buildPedagogicalSessionData(
      activePackage: _ctx.activePackage,
      sessionHistory: _ctx.sessionHistory,
      multiTrackSession: _ctx.recorderController.multiTrackSession,
      cents: _ctx.cents,
      bpm: _ctx.bpm,
      lastTapTempoResult: _ctx.lastTapTempoResult,
      timbreAnalysis: timbre,
      activeEvaluations: _ctx.activeEvaluations,
    );
  }

  void toggleLiveTranscription() {
    final finalPkg = _ctx.scoreEditorController.toggleLiveTranscription(
      activePackage: _ctx.activePackage,
      currentMeasureIndex: _ctx.currentMeasureIndex,
      currentSubTick: _ctx.currentSubTick,
      bpm: _ctx.bpm,
    );
    if (finalPkg != null) {
      _ctx.activePackage = finalPkg;
    } else if (_ctx.scoreEditorController.isLiveTranscriptionActive &&
        !_ctx.isRecording) {
      unawaited(_ctx.onToggleRecording?.call() ?? Future<void>.value());
    }
    _ctx.notifyListeners();
  }

  void togglePolyphonicLiveTranscription() {
    final finalPkg = _ctx.scoreEditorController
        .togglePolyphonicLiveTranscription(
          activePackage: _ctx.activePackage,
          currentMeasureIndex: _ctx.currentMeasureIndex,
          currentSubTick: _ctx.currentSubTick,
          bpm: _ctx.bpm,
          ensureChordRecognitionActive: () {
            if (!_ctx.isChordRecognitionActive) {
              _ctx.isChordRecognitionActive = true;
              _ctx.pitchService.setChordRecognitionEnabled(true);
            }
          },
        );
    if (finalPkg != null) {
      _ctx.activePackage = finalPkg;
    } else if (_ctx.scoreEditorController.isPolyphonicTranscriptionActive &&
        !_ctx.isRecording) {
      unawaited(_ctx.onToggleRecording?.call() ?? Future<void>.value());
    }
    _ctx.notifyListeners();
  }

  void processPolyphonicTranscriptionFrame({
    required List<String> noteNames,
    double energyRms = 0.1,
  }) {
    final updatedPkg = _ctx.scoreEditorController
        .processPolyphonicTranscriptionFrame(
          activePackage: _ctx.activePackage,
          noteNames: noteNames,
          energyRms: energyRms,
        );
    if (updatedPkg != null) {
      _ctx.activePackage = updatedPkg;
      _ctx.notifyListeners();
    }
  }

  void generateAndLoadExercise({
    required String rootNote,
    required ExerciseType type,
    ExerciseRhythm rhythm = ExerciseRhythm.quarter,
    int bpm = 80,
  }) {
    _ctx.activePackage = _ctx.scoreEditorController.generateExercise(
      activePackage: _ctx.activePackage,
      rootNote: rootNote,
      type: type,
      rhythm: rhythm,
      bpm: bpm,
    );
    _ctx.bpm = bpm;
    _ctx.currentMeasureIndex = 0;
    _ctx.currentSubTick = -1;
    _ctx.measureHistory.clear();
    _ctx.mixerConsole = MixerConsoleEntity(
      metronomeTrack: _ctx.mixerConsole.metronomeTrack,
      stems: _ctx.activePackage.tracks,
    );
    _ctx.workspaceScores.removeWhere((s) => s.id == _ctx.activePackage.id);
    _ctx.workspaceScores.insert(0, _ctx.activePackage);
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  Future<ExportBundleResult> exportStemsAndMidi({
    StemExportConfig config = const StemExportConfig(),
  }) async {
    final activeTake = _ctx.recorderController.activeRecording;
    Uint8List? takeWavBytes;
    if (config.includeRecordedTake && activeTake != null) {
      takeWavBytes = await _ctx.recorderController.readRecordingWavBytes(
        activeTake,
      );
    }
    return _ctx.scoreEditorController.exportStemsAndMidi(
      activePackage: _ctx.activePackage,
      mixerConsole: _ctx.mixerConsole,
      bpm: _ctx.bpm,
      recordedTake: activeTake,
      recordedTakeWavBytes: takeWavBytes,
      config: config,
    );
  }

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
    commitActiveScoreMutation();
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
        loadSongPackage(pkg);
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
        loadSongPackage(fallbackPkg);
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
        : await importScoreFromBytes(bytes, fileName);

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
        loadSongPackage(pkg);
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
          addSongPackage(conversion.package);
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
    final parsed = await importScoreFromBytes(bytes, fileName);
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
