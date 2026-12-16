import 'dart:async';
import 'package:flutter/material.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/domain/theory/timing_constants.dart';
import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../../sheet_music/presentation/real_sheet_music_painter.dart';
import '../../../sheet_music/presentation/score_cursor_repaint.dart';
import '../../../sheet_music/presentation/score_accessible_notes.dart';
import '../../../metronome/presentation/tap_tempo_modal.dart';
import '../controllers/composition_workspace_controller.dart';
import 'composition_canvas_toolbar.dart';
import 'composition_dorico_bars.dart';
import 'composition_live_transcription_bar.dart';

class CompositionWorkspaceBody {
  final CompositionWorkspaceController ctrl;
  final CompositionCanvasToolbar toolbar;
  final CompositionDoricoBars doricoBars;

  CompositionWorkspaceBody(this.ctrl)
    : toolbar = CompositionCanvasToolbar(ctrl),
      doricoBars = CompositionDoricoBars(ctrl, CompositionCanvasToolbar(ctrl));

  Widget buildWorkspaceBody(BuildContext context) {
    final tokens = StudioThemeScope.of(context);
    return ListenableBuilder(
      listenable: ctrl.viewModel,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            Widget controls(Widget child, double fraction) => ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * fraction,
              ),
              child: SingleChildScrollView(child: child),
            );
            return Column(
              children: [
                controls(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Encabezado de la Obra y Navegación de Compases
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 4.0,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: InkWell(
                                key: const Key(
                                  'score_workspace_song_picker_btn',
                                ),
                                onTap: () => toolbar.openSongPickerSheet(
                                  context,
                                  tokens,
                                ),
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusMedium,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.panelBackground,
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusMedium,
                                    ),
                                    border: Border.all(
                                      color: tokens.borderHairline,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      StudioIcon(
                                        StudioIconId.moduleScoreSheet,
                                        size: 15,
                                        color: tokens.accentPrimary,
                                        tintCustomAsset: true,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          ctrl.viewModel.activePackage.title,
                                          style: TextStyle(
                                            color: tokens.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.keyboard_arrow_down,
                                        size: 16,
                                        color: tokens.textMuted,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Navegación de compases integrada
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: StudioIcon(
                                    StudioIconId.transportRewind,
                                    color: tokens.textSecondary,
                                    size: 15,
                                    tintCustomAsset: true,
                                  ),
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(4),
                                    minimumSize: const Size(24, 24),
                                  ),
                                  onPressed: () =>
                                      ctrl.viewModel.previousMeasure(),
                                  tooltip: "Compás Anterior",
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4.0,
                                  ),
                                  child: Text(
                                    "Compás ${ctrl.viewModel.currentMeasureIndex + 1} de ${ctrl.viewModel.totalMeasures}  (${ctrl.viewModel.currentMeasureTimeSignature})",
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: StudioIcon(
                                    StudioIconId.transportForward,
                                    color: tokens.textSecondary,
                                    size: 15,
                                    tintCustomAsset: true,
                                  ),
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(4),
                                    minimumSize: const Size(24, 24),
                                  ),
                                  onPressed: () => ctrl.viewModel.nextMeasure(),
                                  tooltip: "Siguiente Compás",
                                ),
                              ],
                            ),
                            const SizedBox(width: 10),
                            // Controles de tempo y reproducción
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: StudioIcon(
                                    ctrl.viewModel.isMetronomePlaying
                                        ? StudioIconId.transportStop
                                        : StudioIconId.transportPlay,
                                    color: ctrl.viewModel.isMetronomePlaying
                                        ? tokens.accentDanger
                                        : tokens.accentPrimary,
                                    size: 20,
                                    tintCustomAsset: true,
                                  ),
                                  onPressed: () {
                                    if (ctrl.viewModel.isMetronomePlaying) {
                                      ctrl.viewModel.stopSong();
                                    } else {
                                      unawaited(
                                        ctrl.viewModel.startSongWithCountIn(),
                                      );
                                    }
                                  },
                                  tooltip: ctrl.viewModel.isMetronomePlaying
                                      ? "Detener Partitura"
                                      : "Reproducir Obra",
                                ),
                                Text(
                                  "${ctrl.viewModel.bpm}",
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  "BPM",
                                  style: TextStyle(
                                    color: tokens.textMuted,
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  key: const Key('tap_tempo_comp_btn'),
                                  onTap: () => TapTempoModal.show(
                                    context,
                                    ctrl.viewModel,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusSmall,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.elevatedSurface,
                                      borderRadius: BorderRadius.circular(
                                        tokens.radiusSmall,
                                      ),
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                    ),
                                    child: Text(
                                      'TAP',
                                      style: TextStyle(
                                        color: tokens.accentPrimary,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Popover Rápido estilo Dorico (Shift+T / Shift+M)
                      if (ctrl.isDoricoPopoverOpen)
                        doricoBars.buildDoricoQuickPopoverBar(context, tokens),

                      // Selector segmentado de Modos de Flujo Musical estilo Steinberg Dorico 5 (US-UX-07)
                      doricoBars.buildDoricoWorkflowModeSelector(
                        context,
                        tokens,
                      ),

                      // Barra Interactiva de Edición Directa sobre el Lienzo del Pentagrama
                      if (ctrl.workflowTaskMode == ScoreWorkflowTaskMode.all ||
                          ctrl.workflowTaskMode == ScoreWorkflowTaskMode.write)
                        toolbar.buildDirectCanvasEditToolbar(context, tokens),

                      // Barra Rápida de Bucle de Práctica A-B por Compases (en modo Practicar)
                      if (ctrl.workflowTaskMode ==
                          ScoreWorkflowTaskMode.practice)
                        doricoBars.buildAbMeasureLoopBar(context, tokens),

                      // Selector de Particellas por Instrumento / Guion Completo
                      if (ctrl
                          .viewModel
                          .activePackage
                          .instrumentParts
                          .isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 3.0,
                          ),
                          child: SingleChildScrollView(
                            key: const Key('instrument_parts_selector_bar'),
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChoiceChip(
                                  key: const Key('part_chip_full_score'),
                                  label: const Text('Guion Completo'),
                                  selected:
                                      ctrl.viewModel.selectedPartId == null,
                                  selectedColor: tokens.accentPrimary,
                                  backgroundColor: tokens.inputSurface,
                                  labelStyle: TextStyle(
                                    color: ctrl.viewModel.selectedPartId == null
                                        ? tokens.textOnAccent
                                        : tokens.textPrimary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) =>
                                      ctrl.viewModel.selectInstrumentPart(null),
                                ),
                                for (final part
                                    in ctrl
                                        .viewModel
                                        .activePackage
                                        .instrumentParts) ...[
                                  const SizedBox(width: 6),
                                  ChoiceChip(
                                    key: Key('part_chip_${part.partId}'),
                                    label: Text(
                                      '${part.instrumentName} (${part.clef.displayName})',
                                    ),
                                    selected:
                                        ctrl.viewModel.selectedPartId ==
                                        part.partId,
                                    selectedColor: tokens.accentPrimary,
                                    backgroundColor: tokens.inputSurface,
                                    labelStyle: TextStyle(
                                      color:
                                          ctrl.viewModel.selectedPartId ==
                                              part.partId
                                          ? tokens.textOnAccent
                                          : tokens.textPrimary,
                                      fontSize: 11,
                                      fontWeight:
                                          ctrl.viewModel.selectedPartId ==
                                              part.partId
                                          ? FontWeight.bold
                                          : FontWeight.w600,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (_) => ctrl.viewModel
                                        .selectInstrumentPart(part.partId),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  0.55,
                ),

                // Lienzo del Pentagrama Tipográfico SMuFL (Edición Directa con Clic y Arrastre Vertical)
                if (ctrl.viewModel.workspaceConfiguration.showSheetMusicCanvas)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 4.0,
                      ),
                      child: StudioDropZoneOverlay(
                        key: const Key('sheet_music_viewer_drop_zone'),
                        borderRadius: BorderRadius.circular(
                          tokens.borderRadiusLarge,
                        ),
                        descriptor: StudioDropTargetDescriptor(
                          targetId: 'sheet_music_viewer',
                          zone: StudioDropTargetZone.sheetMusicViewer,
                          label: 'Visor de Partituras SMuFL',
                          acceptedKinds: const <StudioDragPayloadKind>{
                            StudioDragPayloadKind.scoreFile,
                            StudioDragPayloadKind.alexandriaSong,
                          },
                        ),
                        onDrop: (payload, action, modifier) async {
                          final result = await ctrl.viewModel
                              .handleNotationDrop(payload, action, modifier);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(result.message),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                          return result;
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: tokens.inputSurface,
                            borderRadius: BorderRadius.circular(
                              tokens.borderRadiusLarge,
                            ),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final canvasSize = Size(
                                constraints.maxWidth,
                                constraints.maxHeight,
                              );
                              final measures =
                                  ctrl.viewModel.activeDisplayScore.measures;
                              final measureIndex =
                                  ctrl.viewModel.currentMeasureIndex;
                              final clampedMeasureIndex = measures.isEmpty
                                  ? -1
                                  : measureIndex.clamp(0, measures.length - 1);
                              final currentMeasure = clampedMeasureIndex >= 0
                                  ? measures[clampedMeasureIndex]
                                  : null;
                              final ticksPerQuarter =
                                  currentMeasure?.ticksPerQuarter ??
                                  legacyTicksPerQuarter;
                              final keySignatureFifths =
                                  currentMeasure?.keySignatureFifths ?? 0;
                              final previousMeasureNotes =
                                  clampedMeasureIndex > 0
                                  ? measures[clampedMeasureIndex - 1].notes
                                  : const <HierarchicalNote>[];
                              final nextMeasureNotes =
                                  clampedMeasureIndex >= 0 &&
                                      clampedMeasureIndex < measures.length - 1
                                  ? measures[clampedMeasureIndex + 1].notes
                                  : const <HierarchicalNote>[];
                              final scaledGhostDurationTicks = ctrl
                                  .resolveDurationTicksForPpq(ticksPerQuarter);
                              final painter = RealSheetMusicPainter(
                                ticksPerQuarter: ticksPerQuarter,
                                currentSubTick: ctrl.viewModel.currentSubTick,
                                notes: ctrl.viewModel.currentMeasureNotes,
                                previousMeasureNotes: previousMeasureNotes,
                                nextMeasureNotes: nextMeasureNotes,
                                history: ctrl.viewModel.measureHistory,
                                liveNote: ctrl.viewModel.noteName,
                                liveCents: ctrl.viewModel.cents,
                                isCountingIn: ctrl.viewModel.isCountingIn,
                                countInBeat: ctrl.viewModel.countInBeat,
                                timeSignature:
                                    ctrl.viewModel.currentMeasureTimeSignature,
                                measureIndex:
                                    ctrl.viewModel.currentMeasureIndex,
                                totalMeasures: ctrl.viewModel.totalMeasures,
                                palette: ctrl.palette,
                                clef: ctrl.viewModel.activeScoreClef,
                                selectedNoteIndex:
                                    ctrl.viewModel.selectedScoreNoteIndex,
                                keySignatureFifths: keySignatureFifths,
                                loopStartMeasure: ctrl.isAbLoopActive
                                    ? (ctrl.loopMeasureA - 1)
                                    : null,
                                loopEndMeasure: ctrl.isAbLoopActive
                                    ? (ctrl.loopMeasureB - 1)
                                    : null,
                                ghostHoverTick:
                                    ctrl.editMode == ScoreCanvasEditMode.write
                                    ? ctrl.hoverGhostTick
                                    : null,
                                ghostHoverNoteName:
                                    ctrl.editMode == ScoreCanvasEditMode.write
                                    ? ctrl.hoverGhostNoteName
                                    : null,
                                ghostHoverDurationTicks:
                                    scaledGhostDurationTicks,
                                ghostHoverIsRest: ctrl.isRestMode,
                                paintDynamicLayer: false,
                              );
                              return MouseRegion(
                                cursor:
                                    ctrl.editMode == ScoreCanvasEditMode.erase
                                    ? SystemMouseCursors.precise
                                    : SystemMouseCursors.click,
                                onHover: (event) {
                                  if (ctrl.editMode !=
                                      ScoreCanvasEditMode.write) {
                                    if (ctrl.hoverGhostTick != null ||
                                        ctrl.hoverGhostNoteName != null) {
                                      ctrl.updateState(() {
                                        ctrl.hoverGhostTick = null;
                                        ctrl.hoverGhostNoteName = null;
                                      });
                                    }
                                    return;
                                  }
                                  final int nextTick = painter
                                      .resolveTickAtOffset(
                                        event.localPosition,
                                        canvasSize,
                                        quantizeTicks: ctrl
                                            .resolveQuantizeTicksForPpq(
                                              ticksPerQuarter,
                                            ),
                                      );
                                  final String nextNoteName = painter
                                      .resolveNoteNameAtOffset(
                                        event.localPosition,
                                        canvasSize,
                                        accidental: ctrl.selectedAccidental,
                                      );
                                  if (nextTick != ctrl.hoverGhostTick ||
                                      nextNoteName != ctrl.hoverGhostNoteName) {
                                    ctrl.updateState(() {
                                      ctrl.hoverGhostTick = nextTick;
                                      ctrl.hoverGhostNoteName = nextNoteName;
                                    });
                                  }
                                },
                                onExit: (_) {
                                  if (ctrl.hoverGhostTick != null ||
                                      ctrl.hoverGhostNoteName != null) {
                                    ctrl.updateState(() {
                                      ctrl.hoverGhostTick = null;
                                      ctrl.hoverGhostNoteName = null;
                                    });
                                  }
                                },
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    GestureDetector(
                                      key: const Key(
                                        'score_interactive_canvas_gesture',
                                      ),
                                      onTapDown: (details) =>
                                          ctrl.handleCanvasTapDown(
                                            details,
                                            painter,
                                            canvasSize,
                                          ),
                                      onSecondaryTapDown: (details) =>
                                          ctrl.handleCanvasSecondaryTapDown(
                                            details,
                                            painter,
                                            canvasSize,
                                          ),
                                      onVerticalDragStart: (details) =>
                                          ctrl.handleCanvasVerticalDragStart(
                                            details,
                                            painter,
                                            canvasSize,
                                          ),
                                      onVerticalDragUpdate: (details) =>
                                          ctrl.handleCanvasVerticalDragUpdate(
                                            details,
                                            painter,
                                            canvasSize,
                                          ),
                                      onVerticalDragEnd:
                                          ctrl.handleCanvasVerticalDragEnd,
                                      child: AccessibleScorePaint(
                                        painter: painter,
                                        size: canvasSize,
                                        onSelect: ctrl
                                            .viewModel
                                            .selectAndPreviewScoreNote,
                                      ),
                                    ),
                                    IgnorePointer(
                                      child: RepaintBoundary(
                                        child: ScoreCursorRepaint(
                                          coordinator: ctrl
                                              .viewModel
                                              .scorePlaybackCoordinator,
                                          builder: (context, repaint) => CustomPaint(
                                            painter: ScoreDynamicOverlayPainter(
                                              ticksPerQuarter: ticksPerQuarter,
                                              repaint: repaint,
                                              playhead: () =>
                                                  ctrl
                                                      .viewModel
                                                      .scorePlaybackCoordinator
                                                      .isPlaying
                                                  ? ctrl
                                                        .viewModel
                                                        .scorePlaybackCoordinator
                                                        .interpolatedSubTick
                                                  : ctrl
                                                        .viewModel
                                                        .currentSubTick
                                                        .toDouble(),
                                              currentSubTick:
                                                  ctrl.viewModel.currentSubTick,
                                              notes: ctrl
                                                  .viewModel
                                                  .currentMeasureNotes,
                                              history:
                                                  ctrl.viewModel.measureHistory,
                                              liveNote: ctrl.viewModel.noteName,
                                              liveCents: ctrl.viewModel.cents,
                                              isCountingIn:
                                                  ctrl.viewModel.isCountingIn,
                                              countInBeat:
                                                  ctrl.viewModel.countInBeat,
                                              timeSignature: ctrl
                                                  .viewModel
                                                  .currentMeasureTimeSignature,
                                              measureIndex: ctrl
                                                  .viewModel
                                                  .currentMeasureIndex,
                                              totalMeasures:
                                                  ctrl.viewModel.totalMeasures,
                                              palette: ctrl.palette,
                                              clef: ctrl
                                                  .viewModel
                                                  .activeScoreClef,
                                              selectedNoteIndex: ctrl
                                                  .viewModel
                                                  .selectedScoreNoteIndex,
                                              keySignatureFifths:
                                                  keySignatureFifths,
                                              enableSemanticNoteColoring: true,
                                              enableLivePitchTrail: true,
                                              loopStartMeasure:
                                                  ctrl.isAbLoopActive
                                                  ? (ctrl.loopMeasureA - 1)
                                                  : null,
                                              loopEndMeasure:
                                                  ctrl.isAbLoopActive
                                                  ? (ctrl.loopMeasureB - 1)
                                                  : null,
                                              ghostHoverTick:
                                                  ctrl.editMode ==
                                                      ScoreCanvasEditMode.write
                                                  ? ctrl.hoverGhostTick
                                                  : null,
                                              ghostHoverNoteName:
                                                  ctrl.editMode ==
                                                      ScoreCanvasEditMode.write
                                                  ? ctrl.hoverGhostNoteName
                                                  : null,
                                              ghostHoverDurationTicks:
                                                  scaledGhostDurationTicks,
                                              ghostHoverIsRest: ctrl.isRestMode,
                                            ),
                                            size: canvasSize,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (ctrl.hoverGhostNoteName != null &&
                                        ctrl.hoverGhostTick != null &&
                                        ctrl.editMode ==
                                            ScoreCanvasEditMode.write)
                                      Positioned(
                                        top: 8,
                                        left: 12,
                                        child: IgnorePointer(
                                          child: Container(
                                            key: const Key(
                                              'score_ghost_note_hover_badge',
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.panelBackground
                                                  .withValues(alpha: 0.92),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    tokens.radiusSmall,
                                                  ),
                                              border: Border.all(
                                                color: tokens.accentPrimary
                                                    .withValues(alpha: 0.65),
                                              ),
                                            ),
                                            child: Text(
                                              'Previsualización: ${ctrl.isRestMode ? "Silencio" : ctrl.hoverGhostNoteName} (Pulso ${CompositionWorkspaceController.resolveBeatNumberForTick(ctrl.hoverGhostTick!, ticksPerQuarter)})',
                                              style: TextStyle(
                                                color: tokens.accentPrimary,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),

                controls(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Barra de Transcripción de Audio en Vivo y Transformador de Archivos a Partitura
                      CompositionLiveTranscriptionBar(
                        ctrl: ctrl,
                        tokens: tokens,
                      ),

                      // Barra Integrada de 4 Stems y Minus-One (US-UX-01)
                      if (ctrl.viewModel.activePackage.tracks.isNotEmpty &&
                          (ctrl.workflowTaskMode == ScoreWorkflowTaskMode.all ||
                              ctrl.workflowTaskMode ==
                                  ScoreWorkflowTaskMode.mixStems ||
                              ctrl.workflowTaskMode ==
                                  ScoreWorkflowTaskMode.practice))
                        doricoBars.buildInlineStemsAndMinusOneBar(
                          context,
                          tokens,
                        ),

                      toolbar.buildCompositionExportBar(context, tokens),
                    ],
                  ),
                  0.25,
                ),
              ],
            );
          },
        );
      },
    );
  }
}
