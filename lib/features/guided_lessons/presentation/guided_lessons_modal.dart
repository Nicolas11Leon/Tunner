import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/application/studio_drag_drop_router.dart';
import '../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import '../../tuner/presentation/tuner_acoustic_telemetry.dart';
import '../../tuner_viewmodel.dart';
import '../domain/guided_lesson_entity.dart';
import 'study_plan_controls.dart';

part 'guided_lesson_practice_view.dart';
part 'guided_lesson_catalog_view.dart';

/// Modal interactivo de Lecciones Guiadas con Validación Acústica Paso a Paso.
/// Permite al instrumentista elegir rutinas estructuradas, observar la nota objetivo
/// con micro-afinación en cents, acumular tiempo de sostenimiento y recibir consejos biomecánicos.
class GuidedLessonsModal extends StatelessWidget {
  static const String dropTargetId = 'guided_lessons_drop_target';

  final StudioDragDropRouter? dropRouter;
  final StudioDragSessionController? dragSessionController;
  final ValueChanged<StudioDragPayload>? onPayloadDropped;

  const GuidedLessonsModal({
    super.key,
    this.dropRouter,
    this.dragSessionController,
    this.onPayloadDropped,
  });

  /// Muestra el modal en un bottom sheet responsivo.
  static Future<void> show(
    BuildContext context,
    TunerViewModel viewModel, {
    StudioDragDropRouter? dropRouter,
    StudioDragSessionController? dragSessionController,
    ValueChanged<StudioDragPayload>? onPayloadDropped,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) => ChangeNotifierProvider<TunerViewModel>.value(
        value: viewModel,
        child: GuidedLessonsModal(
          dropRouter: dropRouter,
          dragSessionController: dragSessionController,
          onPayloadDropped: onPayloadDropped,
        ),
      ),
    );
  }

  static GuidedLessonEntity buildLessonFromPayload(StudioDragPayload payload) {
    final notes = _extractTargetNotes(payload);
    final keyHint = payload.musicalKey != null
        ? ' · Tonalidad ${payload.musicalKey}'
        : '';
    final bpmHint = payload.bpm != null ? ' · ${payload.bpm!.round()} BPM' : '';

    final steps = <GuidedLessonStepEntity>[];
    for (var i = 0; i < notes.length; i++) {
      final noteName = notes[i];
      final resolvedFreq = NoteEntity.frequencyForNote(noteName);
      final targetHz = resolvedFreq > 20.0
          ? resolvedFreq
          : (payload.referenceHz ?? 440.0);
      steps.add(
        GuidedLessonStepEntity(
          stepIndex: i,
          instruction:
              'Paso ${i + 1}: Sostén $noteName de "${payload.title}" con afinación estable.',
          targetNoteName: noteName,
          targetFrequencyHz: targetHz,
          targetDurationSeconds: 2.0,
          toleranceCents: 10.0,
          feedbackTip:
              'Mantén la columna de aire o arco uniforme en $noteName$keyHint$bpmHint.',
        ),
      );
    }

    return GuidedLessonEntity(
      id: 'dropped_${payload.id}',
      title: payload.title,
      description:
          'Lección adaptativa paso a paso generada desde "${payload.title}"$keyHint$bpmHint.',
      category: GuidedLessonCategory.intonation,
      difficulty: 'Adaptativa',
      steps: steps,
    );
  }

  static List<String> _extractTargetNotes(StudioDragPayload payload) {
    final rawNotes = payload.metadata['notes'];
    if (rawNotes is List) {
      final parsed = rawNotes
          .whereType<String>()
          .map((n) => n.trim())
          .where((n) => n.isNotEmpty)
          .toList(growable: false);
      if (parsed.isNotEmpty) {
        return payload.kind == StudioDragPayloadKind.scoreFile
            ? parsed
            : parsed.take(8).toList(growable: false);
      }
    }

    final key = (payload.musicalKey ?? '').trim().toUpperCase();
    final isMinor =
        key.endsWith('M') && !key.endsWith('MAJ') ||
        key.contains('MINOR') ||
        key.contains('MENOR');

    const rootTable = <String, List<String>>{
      'C': <String>['C4', 'E4', 'G4', 'C5'],
      'D': <String>['D4', 'F#4', 'A4', 'D5'],
      'E': <String>['E4', 'G#4', 'B4', 'E5'],
      'F': <String>['F4', 'A4', 'C5', 'F5'],
      'G': <String>['G3', 'B3', 'D4', 'G4'],
      'A': <String>['A3', 'C#4', 'E4', 'A4'],
      'B': <String>['B3', 'D#4', 'F#4', 'B4'],
    };
    const minorTable = <String, List<String>>{
      'C': <String>['C4', 'Eb4', 'G4', 'C5'],
      'D': <String>['D4', 'F4', 'A4', 'D5'],
      'E': <String>['E4', 'G4', 'B4', 'E5'],
      'F': <String>['F4', 'Ab4', 'C5', 'F5'],
      'G': <String>['G3', 'Bb3', 'D4', 'G4'],
      'A': <String>['A3', 'C4', 'E4', 'A4'],
      'B': <String>['B3', 'D4', 'F#4', 'B4'],
    };

    if (key.isNotEmpty) {
      final letter = key[0];
      final table = isMinor ? minorTable : rootTable;
      final matched = table[letter];
      if (matched != null) {
        return matched;
      }
    }

    return const <String>['C4', 'E4', 'G4', 'C5'];
  }

  Future<StudioDropExecutionResult> _handleDrop(
    TunerViewModel viewModel,
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    if (payload.kind == StudioDragPayloadKind.scoreFile) {
      final rawNotes = payload.metadata['notes'];
      if (rawNotes is! List ||
          rawNotes.isEmpty ||
          rawNotes.any(
            (note) =>
                note is! String ||
                note.trim().isEmpty ||
                NoteEntity.frequencyForNote(note.trim()) <= 20.0,
          )) {
        return const StudioDropExecutionResult.failure(
          'No se pudo cargar la partitura: faltan notas válidas. '
          'La lectura directa de MusicXML aún no está disponible.',
        );
      }
    }
    final lesson = buildLessonFromPayload(payload);
    viewModel.startGuidedLesson(lesson);
    onPayloadDropped?.call(payload);
    final verb = action.actionId == 'queue_guided_lesson'
        ? 'añadida a la cola y preparada'
        : 'cargada paso a paso';
    return StudioDropExecutionResult.ok(
      'Obra "${payload.title}" $verb en Lecciones Guiadas (${lesson.totalSteps} pasos).',
      undoLabel: 'Deshacer carga de lección',
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<TunerViewModel>();
    final tokens = StudioThemeScope.tokensOf(context);
    final palette = context.select((TunerViewModel v) => v.currentPalette);
    final hasActive = context.select(
      (TunerViewModel v) => v.hasActiveGuidedLesson,
    );
    final progress = context.select(
      (TunerViewModel v) => v.activeLessonProgress,
    );
    final isRecording = context.select((TunerViewModel v) => v.isRecording);
    final activeInstrument = context.select(
      (TunerViewModel v) => v.activeInstrument,
    );
    final captureError = context.select(
      (TunerViewModel v) => v.lastCaptureErrorMessage,
    );

    final dropDescriptor = StudioDropTargetDescriptor(
      targetId: dropTargetId,
      zone: StudioDropTargetZone.guidedLessons,
      label: 'Lecciones Guiadas',
      acceptedKinds: const <StudioDragPayloadKind>{
        StudioDragPayloadKind.scoreFile,
        StudioDragPayloadKind.alexandriaSong,
        StudioDragPayloadKind.tuningPreset,
      },
    );

    return StudioDropZoneOverlay(
      descriptor: dropDescriptor,
      router: dropRouter,
      sessionController: dragSessionController,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      onDrop: (payload, action, modifier) =>
          _handleDrop(viewModel, payload, action, modifier),
      child: Container(
        key: const Key('guided_lessons_modal'),
        height: MediaQuery.of(context).size.height * 0.90,
        decoration: BoxDecoration(
          color: palette.scaffoldBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(
            color: palette.staffLinesColor.withValues(alpha: 0.2),
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 20,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            // Barra de agarre superior
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: palette.staffLinesColor.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),

            // Barra de encabezado
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: palette.primaryAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: StudioIcon(
                      StudioIconId.moduleScoreSheet,
                      color: palette.primaryAccent,
                      size: 22,
                      tintCustomAsset: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ValueListenableBuilder<TunerAcousticTelemetry>(
                      valueListenable: viewModel.telemetryListenable,
                      builder: (context, _, _) {
                        final liveProgress =
                            viewModel.activeLessonProgress ?? progress;
                        final liveActive =
                            hasActive || viewModel.hasActiveGuidedLesson;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              liveActive && liveProgress != null
                                  ? liveProgress.lesson.title
                                  : 'Lecciones Guiadas de Afinación',
                              style: TextStyle(
                                color: palette.textColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              liveActive && liveProgress != null
                                  ? 'Paso ${liveProgress.currentStepIndex + 1} de ${liveProgress.lesson.totalSteps}: ${liveProgress.currentStep.targetNoteName}'
                                  : 'Práctica estructurada con validación acústica continua',
                              style: TextStyle(
                                color: palette.textMutedColor,
                                fontSize: 12,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.secondaryAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: palette.secondaryAccent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          activeInstrument.clef.symbol,
                          style: TextStyle(
                            color: palette.secondaryAccent,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          activeInstrument.name,
                          style: TextStyle(
                            color: palette.secondaryAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  ValueListenableBuilder<TunerAcousticTelemetry>(
                    valueListenable: viewModel.telemetryListenable,
                    builder: (context, telemetry, _) {
                      final liveRecording =
                          isRecording || telemetry.isRecording;
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StudioStatusLed(
                            key: const Key('guided_lessons_mic_status_led'),
                            state: captureError != null
                                ? StudioLedState.danger
                                : (liveRecording
                                      ? StudioLedState.success
                                      : StudioLedState.off),
                            size: 7.0,
                          ),
                          IconButton(
                            key: const Key('header_toggle_mic_btn'),
                            tooltip: liveRecording
                                ? 'Apagar Micrófono'
                                : 'Activar Micrófono',
                            icon: StudioIcon(
                              liveRecording
                                  ? StudioIconId.audioMicOn
                                  : StudioIconId.audioMicOff,
                              color: liveRecording
                                  ? palette.primaryAccent
                                  : palette.textMutedColor,
                              tintCustomAsset: true,
                            ),
                            onPressed: () => viewModel.toggleRecording(),
                          ),
                        ],
                      );
                    },
                  ),
                  IconButton(
                    key: const Key('close_guided_lessons_btn'),
                    icon: StudioIcon(
                      StudioIconId.uiCloseConfirm,
                      color: palette.textColor,
                      tintCustomAsset: true,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Divider(
              color: palette.staffLinesColor.withValues(alpha: 0.2),
              height: 1,
            ),
            if (captureError != null && captureError.trim().isNotEmpty)
              Container(
                key: const Key('guided_lessons_capture_error_banner'),
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(20, 10, 20, 2),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: tokens.accentDanger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(tokens.radiusMedium),
                  border: Border.all(
                    color: tokens.accentDanger.withValues(alpha: 0.5),
                    width: tokens.borderWidth,
                  ),
                ),
                child: Row(
                  children: [
                    StudioIcon(
                      StudioIconId.uiPower,
                      size: 16,
                      color: tokens.accentDanger,
                      tintCustomAsset: true,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        captureError,
                        style: TextStyle(
                          color: tokens.accentDanger,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key(
                        'guided_lessons_capture_error_dismiss_btn',
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: StudioIcon(
                        StudioIconId.uiCloseConfirm,
                        size: 16,
                        color: tokens.accentDanger,
                        tintCustomAsset: true,
                      ),
                      onPressed: viewModel.clearCaptureErrorMessage,
                    ),
                  ],
                ),
              ),

            // Cuerpo dinámico: Vista Activa (incluye pantalla de completado) vs. Catálogo de Lecciones
            Expanded(
              child: progress != null
                  ? _ActiveLessonPracticeView(
                      viewModel: viewModel,
                      progress: progress,
                      palette: palette,
                    )
                  : _LessonCatalogListView(
                      viewModel: viewModel,
                      palette: palette,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
