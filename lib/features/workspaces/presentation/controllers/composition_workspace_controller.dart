import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/music_domain/score_tree.dart';
import '../../../../core/channels/domain/i_studio_patchbay_routing_service.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/domain/theory/timing_constants.dart';
import '../../../tuner_viewmodel.dart';
import '../../../sheet_music/presentation/real_sheet_music_painter.dart';

enum ScoreCanvasEditMode { write, select, erase }

enum ScoreWorkflowTaskMode {
  all, // Vista completa por defecto (retrocompatible con todos los tests existentes)
  write, // Modo Steinberg Dorico 'Write': foco en edición de notas y pentagrama
  mixStems, // Modo Dorico/Moises 'Play & Mix': foco en barra 4-Stems, Minus-One y Síntesis
  practice, // Modo 'Practice & Loop': foco en pentagrama limpio, Bucle A-B y transcripción en vivo
}

class CompositionWorkspaceController {
  final TunerViewModel viewModel;
  final TunnerThemePalette palette;
  final VoidCallback onOpenLibraryModal;
  final VoidCallback onOpenMixerModal;
  final void Function(VoidCallback) updateState;

  ScoreWorkflowTaskMode workflowTaskMode = ScoreWorkflowTaskMode.all;
  ScoreCanvasEditMode editMode = ScoreCanvasEditMode.write;
  int selectedDurationTicks = 4;
  String selectedAccidental = '';
  bool isRestMode = false;
  int? draggingTick;
  String? lastDraggedNoteName;
  int? hoverGhostTick;
  String? hoverGhostNoteName;
  int loopMeasureA = 1;
  int loopMeasureB = 1;
  bool isAbLoopActive = false;
  bool isDoricoPopoverOpen = false;
  final TextEditingController doricoPopoverController = TextEditingController();

  CompositionWorkspaceController({
    required this.viewModel,
    required this.palette,
    required this.onOpenLibraryModal,
    required this.onOpenMixerModal,
    required this.updateState,
  });

  /// Convierte [selectedDurationTicks] (en rejilla legacy de 1/16, 4 ticks/negra)
  /// a ticks reales escalados a [ticksPerQuarter].
  int resolveDurationTicksForPpq(int ticksPerQuarter) {
    final safeTpq = ticksPerQuarter > 0
        ? ticksPerQuarter
        : legacyTicksPerQuarter;
    final safeLegacy = math.max(1, selectedDurationTicks);
    if (safeTpq == legacyTicksPerQuarter) return safeLegacy;
    return math.max(
      1,
      ((safeLegacy * safeTpq) / legacyTicksPerQuarter).round(),
    );
  }

  /// Paso de cuantizacion en ticks reales para [ticksPerQuarter], acotado a un pulso de negra.
  int resolveQuantizeTicksForPpq(int ticksPerQuarter) {
    final safeTpq = ticksPerQuarter > 0
        ? ticksPerQuarter
        : legacyTicksPerQuarter;
    final scaledDuration = resolveDurationTicksForPpq(safeTpq);
    return math.min(scaledDuration, safeTpq);
  }

  /// Calcula el numero de pulso (1-based) correspondiente a [tick] segun [ticksPerQuarter].
  static int resolveBeatNumberForTick(int tick, int ticksPerQuarter) {
    final safeTpq = ticksPerQuarter > 0
        ? ticksPerQuarter
        : legacyTicksPerQuarter;
    return (math.max(0, tick) ~/ safeTpq) + 1;
  }

  ({
    int ticksPerQuarter,
    int keySignatureFifths,
    List<HierarchicalNote> previousNotes,
    List<HierarchicalNote> nextNotes,
    int ghostDurationTicks,
  })
  get activeMeasureRenderContext {
    final measures = viewModel.activeDisplayScore.measures;
    final idx = measures.isEmpty
        ? -1
        : viewModel.currentMeasureIndex.clamp(0, measures.length - 1);
    final current = idx >= 0 ? measures[idx] : null;
    final tpq = current?.ticksPerQuarter ?? legacyTicksPerQuarter;
    return (
      ticksPerQuarter: tpq,
      keySignatureFifths: current?.keySignatureFifths ?? 0,
      previousNotes: idx > 0
          ? measures[idx - 1].notes
          : const <HierarchicalNote>[],
      nextNotes: idx >= 0 && idx < measures.length - 1
          ? measures[idx + 1].notes
          : const <HierarchicalNote>[],
      ghostDurationTicks: resolveDurationTicksForPpq(tpq),
    );
  }

  void setLoopPointA() {
    updateState(() {
      loopMeasureA = viewModel.currentMeasureIndex + 1;
      if (loopMeasureB < loopMeasureA) {
        loopMeasureB = loopMeasureA;
      }
      if (isAbLoopActive) {
        viewModel.scorePlaybackCoordinator.setMeasureLoopRange(
          loopMeasureA - 1,
          loopMeasureB - 1,
        );
      }
    });
  }

  void setLoopPointB() {
    updateState(() {
      loopMeasureB = viewModel.currentMeasureIndex + 1;
      if (loopMeasureB < loopMeasureA) {
        loopMeasureA = loopMeasureB;
      }
      isAbLoopActive = true;
      viewModel.scorePlaybackCoordinator.setMeasureLoopRange(
        loopMeasureA - 1,
        loopMeasureB - 1,
      );
    });
  }

  void clearAbLoop() {
    updateState(() {
      isAbLoopActive = false;
      viewModel.scorePlaybackCoordinator.clearMeasureLoop();
    });
  }

  void sendActiveScoreToPatchbayChannelA(BuildContext context) {
    final title = viewModel.activePackage.title;
    final bpm = viewModel.bpm;
    IStudioPatchbayRoutingService? patchbay;
    try {
      patchbay = context.read<IStudioPatchbayRoutingService>();
    } on ProviderNotFoundException {
      patchbay = null;
    }
    patchbay?.publishChannelParameters(
      'canal_a',
      title: 'Partitura: $title',
      bpm: bpm.toDouble(),
      isPlaying: viewModel.isMetronomePlaying,
    );
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Partitura "$title" publicada en Canal A del Patchbay ($bpm BPM).',
          ),
        ),
      );
  }

  void handleCanvasTapDown(
    TapDownDetails details,
    RealSheetMusicPainter painter,
    Size canvasSize,
  ) {
    final tappedIndex = painter.findNoteIndexAtOffset(
      details.localPosition,
      canvasSize,
    );

    if (editMode == ScoreCanvasEditMode.erase) {
      if (tappedIndex != null &&
          tappedIndex >= 0 &&
          tappedIndex < viewModel.currentMeasureNotes.length) {
        final targetNote = viewModel.currentMeasureNotes[tappedIndex];
        viewModel.deleteScoreNote(
          measureIndex: viewModel.currentMeasureIndex,
          startTick: targetNote.startTick,
        );
      }
      return;
    }

    if (editMode == ScoreCanvasEditMode.select) {
      if (tappedIndex != null) {
        viewModel.selectAndPreviewScoreNote(tappedIndex);
      } else {
        viewModel.clearSelectedScoreNote();
      }
      return;
    }

    // Modo Escritura Directa en el Lienzo (ScoreCanvasEditMode.write)
    if (details.localPosition.dx < 68.0) {
      if (tappedIndex != null) {
        viewModel.selectAndPreviewScoreNote(tappedIndex);
      }
      return;
    }

    final int targetTick;
    final int targetDuration = resolveDurationTicksForPpq(
      painter.ticksPerQuarter,
    );
    if (tappedIndex != null &&
        tappedIndex >= 0 &&
        tappedIndex < viewModel.currentMeasureNotes.length) {
      final existing = viewModel.currentMeasureNotes[tappedIndex];
      targetTick = existing.startTick;
    } else {
      final quantize = resolveQuantizeTicksForPpq(painter.ticksPerQuarter);
      targetTick = painter.resolveTickAtOffset(
        details.localPosition,
        canvasSize,
        quantizeTicks: quantize,
      );
    }

    final String noteName = isRestMode
        ? '--'
        : painter.resolveNoteNameAtOffset(
            details.localPosition,
            canvasSize,
            accidental: selectedAccidental,
          );

    viewModel.insertOrUpdateScoreNote(
      measureIndex: viewModel.currentMeasureIndex,
      startTick: targetTick,
      durationTicks: targetDuration,
      noteName: noteName,
      playAudibleFeedback: true,
    );

    final updatedIdx = viewModel.currentMeasureNotes.indexWhere(
      (n) => n.startTick == targetTick,
    );
    if (updatedIdx >= 0) {
      viewModel.selectAndPreviewScoreNote(updatedIdx);
    }
  }

  void handleCanvasSecondaryTapDown(
    TapDownDetails details,
    RealSheetMusicPainter painter,
    Size canvasSize,
  ) {
    final tappedIndex = painter.findNoteIndexAtOffset(
      details.localPosition,
      canvasSize,
    );
    if (tappedIndex != null &&
        tappedIndex >= 0 &&
        tappedIndex < viewModel.currentMeasureNotes.length) {
      final targetNote = viewModel.currentMeasureNotes[tappedIndex];
      viewModel.deleteScoreNote(
        measureIndex: viewModel.currentMeasureIndex,
        startTick: targetNote.startTick,
      );
    }
  }

  void handleCanvasVerticalDragStart(
    DragStartDetails details,
    RealSheetMusicPainter painter,
    Size canvasSize,
  ) {
    final tappedIndex = painter.findNoteIndexAtOffset(
      details.localPosition,
      canvasSize,
    );
    if (tappedIndex != null &&
        tappedIndex >= 0 &&
        tappedIndex < viewModel.currentMeasureNotes.length) {
      final note = viewModel.currentMeasureNotes[tappedIndex];
      draggingTick = note.startTick;
      lastDraggedNoteName = note.noteName;
      viewModel.selectAndPreviewScoreNote(tappedIndex);
    } else if (editMode == ScoreCanvasEditMode.write &&
        details.localPosition.dx >= 68.0) {
      final quantize = resolveQuantizeTicksForPpq(painter.ticksPerQuarter);
      draggingTick = painter.resolveTickAtOffset(
        details.localPosition,
        canvasSize,
        quantizeTicks: quantize,
      );
      lastDraggedNoteName = null;
    }
  }

  void handleCanvasVerticalDragUpdate(
    DragUpdateDetails details,
    RealSheetMusicPainter painter,
    Size canvasSize,
  ) {
    final tick = draggingTick;
    if (tick == null) return;

    final newNoteName = painter.resolveNoteNameAtOffset(
      details.localPosition,
      canvasSize,
      accidental: selectedAccidental,
    );
    if (newNoteName == lastDraggedNoteName) return;
    lastDraggedNoteName = newNoteName;

    final existingIdx = viewModel.currentMeasureNotes.indexWhere(
      (n) => n.startTick == tick,
    );
    final duration = existingIdx >= 0
        ? viewModel.currentMeasureNotes[existingIdx].durationTicks
        : resolveDurationTicksForPpq(painter.ticksPerQuarter);

    viewModel.insertOrUpdateScoreNote(
      measureIndex: viewModel.currentMeasureIndex,
      startTick: tick,
      durationTicks: duration,
      noteName: newNoteName,
      playAudibleFeedback: true,
    );
  }

  void handleCanvasVerticalDragEnd(DragEndDetails _) {
    draggingTick = null;
    lastDraggedNoteName = null;
  }

  void applyDoricoQuickCommand() {
    final raw = doricoPopoverController.text.trim().toLowerCase();
    if (raw.isEmpty) return;

    final measureMatch = RegExp(r'^(?:m|comp[aá]s)\s*(\d+)$').firstMatch(raw);
    if (measureMatch != null) {
      final measureNumber = int.tryParse(measureMatch.group(1) ?? '');
      if (measureNumber != null) {
        final targetIndex = (measureNumber - 1)
            .clamp(0, math.max(0, viewModel.totalMeasures - 1))
            .toInt();
        viewModel.selectMeasure(targetIndex);
        updateState(() {
          isDoricoPopoverOpen = false;
          doricoPopoverController.clear();
        });
        return;
      }
    }

    final bpmValue = int.tryParse(raw.replaceAll(RegExp(r'\s*bpm$'), ''));
    if (bpmValue != null) {
      viewModel.updateBpm(bpmValue);
      updateState(() {
        isDoricoPopoverOpen = false;
        doricoPopoverController.clear();
      });
    }
  }
}
