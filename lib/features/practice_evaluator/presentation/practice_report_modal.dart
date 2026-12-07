import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:provider/provider.dart';
import '../../exercise_generator/domain/algorithmic_exercise_generator.dart';
import '../../practice_recorder/domain/offline_practice_take_analyzer.dart';
import '../../practice_recorder/presentation/practice_recording_player_modal.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../tuner/presentation/tuner_viewmodel.dart';
import '../domain/note_evaluation_entity.dart';
import '../domain/practice_evaluator_service.dart';
import '../domain/practice_report_entity.dart';

/// Modal analítico de alta fidelidad que presenta el reporte de desempeño
/// multidimensional y la tendencia histórica de progreso pedagógico.
class PracticeReportModal extends StatefulWidget {
  final PracticeReportEntity report;
  final TunnerThemePalette palette;
  final VoidCallback onRetry;
  final VoidCallback onClose;
  final ValueChanged<SongPackage>? onLoadRemedialDrill;
  final ValueChanged<String>? onLockDroneToCriticalNote;

  const PracticeReportModal({
    super.key,
    required this.report,
    required this.palette,
    required this.onRetry,
    required this.onClose,
    this.onLoadRemedialDrill,
    this.onLockDroneToCriticalNote,
  });

  static Future<void> show({
    required BuildContext context,
    required PracticeReportEntity report,
    required TunnerThemePalette palette,
    required VoidCallback onRetry,
    ValueChanged<SongPackage>? onLoadRemedialDrill,
    ValueChanged<String>? onLockDroneToCriticalNote,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => PracticeReportModal(
        report: report,
        palette: palette,
        onRetry: () {
          Navigator.of(ctx).pop();
          onRetry();
        },
        onClose: () => Navigator.of(ctx).pop(),
        onLoadRemedialDrill: onLoadRemedialDrill,
        onLockDroneToCriticalNote: onLockDroneToCriticalNote,
      ),
    );
  }

  @override
  State<PracticeReportModal> createState() => _PracticeReportModalState();
}

class _PracticeReportModalState extends State<PracticeReportModal> {
  late PracticeReportEntity _currentReport;

  @override
  void initState() {
    super.initState();
    _currentReport = widget.report;
  }

  @override
  void didUpdateWidget(covariant PracticeReportModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report != widget.report) {
      _currentReport = widget.report;
    }
  }

  PracticeReportEntity get report => _currentReport;
  TunnerThemePalette get palette => widget.palette;
  VoidCallback get onRetry => widget.onRetry;
  VoidCallback get onClose => widget.onClose;
  ValueChanged<SongPackage>? get onLoadRemedialDrill =>
      widget.onLoadRemedialDrill;
  ValueChanged<String>? get onLockDroneToCriticalNote =>
      widget.onLockDroneToCriticalNote;

  Future<StudioDropExecutionResult> _handlePracticeDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    TunerViewModel? vm;
    try {
      vm = Provider.of<TunerViewModel>(context, listen: false);
    } on ProviderNotFoundException {
      vm = null;
    }

    if (payload.kind == StudioDragPayloadKind.scoreFile ||
        payload.kind == StudioDragPayloadKind.alexandriaSong) {
      if (vm != null) {
        final result = await vm.handleNotationDrop(payload, action, modifier);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message),
              duration: const Duration(seconds: 2),
            ),
          );
        }
        return result;
      }
      return const StudioDropExecutionResult.failure(
        'No se encontró un espacio de trabajo activo para cargar la partitura.',
      );
    }

    if (vm != null) {
      final evaluated = await vm.handlePracticeEvaluatorDrop(
        payload,
        action,
        modifier,
      );
      if (mounted) {
        if (evaluated.report != null) {
          setState(() => _currentReport = evaluated.report!);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(evaluated.result.message),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return evaluated.result;
    }

    // Fallback offline autónomo cuando el modal se monta sin TunerViewModel.
    final evaluations = <NoteEvaluationEntity>[];
    if (payload.hasBinaryContent) {
      try {
        final take = const OfflinePracticeTakeAnalyzer().analyzeWavBytes(
          payload.bytes!,
          takeId: 'take_eval_${payload.id}',
          takeName: payload.title,
          filePath: payload.filePath ?? '',
        );
        const evaluator = PracticeEvaluatorService();
        final voiced = take.pitchTrack
            .where((s) => !s.isSilent && s.frequencyHz > 0.0)
            .toList(growable: false);
        for (var i = 0; i < voiced.length; i++) {
          final sample = voiced[i];
          evaluations.add(
            evaluator.evaluateNote(
              expectedNote: HierarchicalNote(
                startTick: i * 4,
                durationTicks: 4,
                noteName: sample.targetNoteName,
              ),
              detectedNoteName: sample.targetNoteName,
              detectedFrequency: sample.frequencyHz,
              detectedCents: sample.centsDeviation,
              timingDeltaMs: 0,
            ),
          );
        }
      } catch (_) {
        // Fallback con lista vacía si el buffer no es WAV PCM.
      }
    }

    final evaluatedReport = const PracticeEvaluatorService().generateReport(
      songTitle: payload.title,
      instrumentName: report.instrumentName,
      evaluations: evaluations,
      previousSession: report,
    );
    if (mounted) {
      setState(() => _currentReport = evaluatedReport);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Toma "${payload.title}" evaluada: ${evaluatedReport.overallScore.toStringAsFixed(1)}%.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    return StudioDropExecutionResult.ok(
      'Toma "${payload.title}" evaluada (${evaluatedReport.overallScore.toStringAsFixed(1)}%).',
      undoLabel: 'Deshacer evaluación',
    );
  }

  Color _getGradeColor(PerformanceGrade grade, StudioDesignTokens tokens) {
    switch (grade) {
      case PerformanceGrade.s:
        return tokens.accentWarning; // Gold
      case PerformanceGrade.a:
        return tokens.accentSuccess; // Emerald
      case PerformanceGrade.b:
        return tokens.accentPrimary; // Cyan
      case PerformanceGrade.c:
        return tokens.accentWarning; // Amber
      case PerformanceGrade.d:
        return tokens.accentDanger; // Red
    }
  }

  @override
  Widget build(BuildContext context) {
    final gradeColor = _getGradeColor(
      report.grade,
      StudioThemeScope.tokensOf(context),
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: StudioDropZoneOverlay(
        key: const Key('practice_evaluator_drop_zone'),
        borderRadius: BorderRadius.circular(24),
        descriptor: StudioDropTargetDescriptor(
          targetId: 'practice_evaluator_modal',
          zone: StudioDropTargetZone.practiceEvaluator,
          label: 'Evaluador de Práctica Vocal',
          acceptedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
          },
        ),
        onDrop: _handlePracticeDrop,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 580),
          decoration: BoxDecoration(
            color: palette.cardBackground,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: gradeColor.withValues(alpha: 0.35),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: gradeColor.withValues(alpha: 0.15),
                blurRadius: 32,
                spreadRadius: 2,
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header con Badge de Grado, Título e Instrumento
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            gradeColor,
                            gradeColor.withValues(alpha: 0.4),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: gradeColor.withValues(alpha: 0.4),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        report.grade.letter,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: gradeColor.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: gradeColor.withValues(
                                          alpha: 0.4,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      report.grade.title.toUpperCase(),
                                      style: TextStyle(
                                        color: gradeColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      report.instrumentName,
                                      style: TextStyle(
                                        color: palette.textMutedColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '${report.overallScore.toStringAsFixed(1)}%',
                                style: TextStyle(
                                  color: palette.textColor,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            report.songTitle,
                            style: TextStyle(
                              color: palette.textColor,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            report.grade.description,
                            style: TextStyle(
                              color: palette.textMutedColor,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // Banner de Análisis de Tendencia (Mejora o Declive)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: report.trendDeltaPercentage >= 0
                        ? palette.correctPitchColor.withValues(alpha: 0.12)
                        : palette.warningPitchColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: report.trendDeltaPercentage >= 0
                          ? palette.correctPitchColor.withValues(alpha: 0.3)
                          : palette.warningPitchColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      StudioIcon(
                        report.trendDeltaPercentage >= 0
                            ? StudioIconId.transportForward
                            : StudioIconId.transportRewind,
                        color: report.trendDeltaPercentage >= 0
                            ? palette.correctPitchColor
                            : palette.warningPitchColor,
                        size: 24,
                        tintCustomAsset: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ANALÍTICA DE PROGRESO',
                              style: TextStyle(
                                color: palette.textMutedColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              report.trendAnalysisText,
                              style: TextStyle(
                                color: palette.textColor,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Telemetría Cuatridimensional: 4 Cards (Afinación, Tempo, Sostenimiento, Aciertos)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final tilePitch = _buildMetricTile(
                      title: 'AFINACIÓN',
                      value: '${report.pitchAccuracyPercentage}%',
                      subtitle: '±${report.averageCentsDeviation} cents',
                      color: palette.correctPitchColor,
                    );
                    final tileTempo = _buildMetricTile(
                      title: 'TEMPO & ATAQUE',
                      value: '${report.rhythmAccuracyPercentage}%',
                      subtitle:
                          '${report.averageTimingDeltaMs >= 0 ? '+' : ''}${report.averageTimingDeltaMs} ms',
                      color: palette.primaryAccent,
                    );
                    final tileSustain = _buildMetricTile(
                      title: 'SOSTENIMIENTO',
                      value: '${report.sustainAccuracyPercentage}%',
                      subtitle: 'duración nota',
                      color: palette.secondaryAccent,
                    );
                    final tileHits = _buildMetricTile(
                      title: 'ACIERTOS',
                      value: '${report.hitNotes}/${report.totalNotes}',
                      subtitle:
                          '${((report.hitNotes / (report.totalNotes > 0 ? report.totalNotes : 1)) * 100).round()}% total',
                      color: gradeColor,
                    );

                    if (constraints.maxWidth < 460) {
                      return Column(
                        children: [
                          Row(
                            children: [
                              tilePitch,
                              const SizedBox(width: 8),
                              tileTempo,
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              tileSustain,
                              const SizedBox(width: 8),
                              tileHits,
                            ],
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        tilePitch,
                        const SizedBox(width: 8),
                        tileTempo,
                        const SizedBox(width: 8),
                        tileSustain,
                        const SizedBox(width: 8),
                        tileHits,
                      ],
                    );
                  },
                ),

                const SizedBox(height: 14),

                // Tarjeta de Tendencia de Tempo (Rushing vs Dragging)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.scaffoldBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: report.rhythmTendency == RhythmTendency.stable
                          ? palette.correctPitchColor.withValues(alpha: 0.3)
                          : palette.warningPitchColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      StudioIcon(
                        report.rhythmTendency == RhythmTendency.rushing
                            ? StudioIconId.transportForward
                            : (report.rhythmTendency == RhythmTendency.dragging
                                  ? StudioIconId.transportRewind
                                  : StudioIconId.uiLock),
                        color: report.rhythmTendency == RhythmTendency.stable
                            ? palette.correctPitchColor
                            : palette.warningPitchColor,
                        size: 20,
                        tintCustomAsset: true,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PULSO TEMPORAL: ${report.rhythmTendency.title.toUpperCase()}',
                              style: TextStyle(
                                color:
                                    report.rhythmTendency ==
                                        RhythmTendency.stable
                                    ? palette.correctPitchColor
                                    : palette.warningPitchColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              report.rhythmTendencyDescription,
                              style: TextStyle(
                                color: palette.textColor,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Desglose de Notas: Dominadas vs Críticas (Mapa de Calor Pedagógico)
                if (report.masteredNotes.isNotEmpty ||
                    report.criticalNotes.isNotEmpty) ...[
                  Text(
                    'DESGLOSE PEDAGÓGICO DE DIGITACIÓN',
                    style: TextStyle(
                      color: palette.textMutedColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ...report.masteredNotes.map(
                        (note) => _buildNoteChip(
                          note: note,
                          accuracy: report.noteAccuracyMap[note] ?? 100.0,
                          isCritical: false,
                        ),
                      ),
                      ...report.criticalNotes.map(
                        (note) => _buildNoteChip(
                          note: note,
                          accuracy: report.noteAccuracyMap[note] ?? 50.0,
                          isCritical: true,
                        ),
                      ),
                    ],
                  ),
                  if (report.criticalNotes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ElevatedButton(
                          key: const Key(
                            'btn_generate_remedial_drill_from_report',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.warningPitchColor,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () {
                            final drillPackage =
                                AlgorithmicExerciseGenerator.generateRemedialDrillFromCriticalNotes(
                                  criticalNotes: report.criticalNotes,
                                );
                            onLoadRemedialDrill?.call(drillPackage);
                            TunerViewModel? vm;
                            try {
                              vm = Provider.of<TunerViewModel>(
                                context,
                                listen: false,
                              );
                            } on ProviderNotFoundException {
                              // TunerViewModel es opcional en contextos aislados sin Provider.
                            }
                            vm?.addSongPackage(drillPackage);
                            vm?.loadSongPackage(drillPackage);
                            final messenger = ScaffoldMessenger.maybeOf(
                              context,
                            );
                            onClose();
                            messenger?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Estudio correctivo cargado: ${drillPackage.title}',
                                ),
                              ),
                            );
                          },
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              StudioIcon(
                                StudioIconId.moduleAutotune,
                                size: 18,
                                tintCustomAsset: true,
                              ),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Generar Estudio sobre Notas Críticas',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key(
                            'btn_lock_drone_on_first_critical_note',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.textColor,
                            side: BorderSide(
                              color: palette.primaryAccent.withValues(
                                alpha: 0.55,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            onLockDroneToCriticalNote?.call(
                              report.criticalNotes.first,
                            );
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              StudioIcon(
                                StudioIconId.moduleSpectrogram,
                                size: 18,
                                color: palette.primaryAccent,
                                tintCustomAsset: true,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Fijar Dron en ${report.criticalNotes.first}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                ],

                // Tarjeta de Auto-Escucha de la Toma Grabada (si estuvo activa)
                if (report.recording != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 20),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: palette.scaffoldBackground,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: palette.primaryAccent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: palette.primaryAccent.withValues(
                              alpha: 0.15,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: StudioIcon(
                            StudioIconId.audioHeadphones,
                            color: palette.primaryAccent,
                            size: 20,
                            tintCustomAsset: true,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Toma Grabada (${report.recording!.formattedDuration})',
                                style: TextStyle(
                                  color: palette.textColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Auto-escucha sincronizada para evaluar afinación',
                                style: TextStyle(
                                  color: palette.textMutedColor,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          key: const Key('report_listen_take_button'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.primaryAccent,
                            foregroundColor:
                                palette.brightness == Brightness.dark
                                ? Colors.black
                                : Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () {
                            unawaited(
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) =>
                                    const PracticeRecordingPlayerModal(),
                              ),
                            );
                          },
                          icon: const StudioIcon(
                            StudioIconId.transportPlay,
                            size: 16,
                            tintCustomAsset: true,
                          ),
                          label: const Text(
                            'Escuchar',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Botones de Acción
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.textColor,
                          side: BorderSide(
                            color: palette.textMutedColor.withValues(
                              alpha: 0.3,
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: onClose,
                        child: const Text('Cerrar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.primaryAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 4,
                        ),
                        onPressed: onRetry,
                        icon: const StudioIcon(
                          StudioIconId.uiPower,
                          size: 20,
                          tintCustomAsset: true,
                        ),
                        label: const Text(
                          'Repetir Práctica',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required String subtitle,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: palette.scaffoldBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Text(
              title,
              style: TextStyle(
                color: palette.textMutedColor,
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(color: palette.textMutedColor, fontSize: 9.5),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoteChip({
    required String note,
    required double accuracy,
    required bool isCritical,
  }) {
    final chipColor = isCritical
        ? palette.warningPitchColor
        : palette.correctPitchColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: chipColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: chipColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StudioIcon(
            isCritical ? StudioIconId.uiPower : StudioIconId.uiLock,
            color: chipColor,
            size: 14,
            tintCustomAsset: true,
          ),
          const SizedBox(width: 6),
          Text(
            '$note: ${accuracy.round()}%',
            style: TextStyle(
              color: palette.textColor,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
