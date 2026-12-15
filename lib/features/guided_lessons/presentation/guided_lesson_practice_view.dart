part of 'guided_lessons_modal.dart';

/// Vista interactiva para practicar la lección activa paso a paso.
class _ActiveLessonPracticeView extends StatelessWidget {
  final TunerViewModel viewModel;
  final GuidedLessonProgressEntity progress;
  final TunnerThemePalette palette;

  const _ActiveLessonPracticeView({
    required this.viewModel,
    required this.progress,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final step = progress.currentStep;
    final isListening = viewModel.isRecording;
    final detectedPitch = viewModel.frequency;
    final detectedCents = viewModel.cents;
    final targetHz = step.targetFrequencyHz;
    final tol = step.toleranceCents;

    final detectedFreq = NoteEntity.frequencyForNote(viewModel.noteName);
    final targetNoteFreq = NoteEntity.frequencyForNote(step.targetNoteName);
    final bool sameMidiPitch =
        detectedFreq > 0 &&
        targetNoteFreq > 0 &&
        (detectedFreq / targetNoteFreq - 1.0).abs() < 0.01;
    final bool noteMatches =
        detectedPitch > 20.0 &&
        (sameMidiPitch ||
            (detectedPitch / targetHz >= 0.95 &&
                detectedPitch / targetHz <= 1.05));
    final bool inTune = noteMatches && detectedCents.abs() <= tol;

    final progressRatio = progress.stepProgressRatio.clamp(0.0, 1.0);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Selector horizontal de pasos (Stepper)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: List.generate(progress.lesson.totalSteps, (index) {
              final isCurrent = index == progress.currentStepIndex;
              final isDone =
                  index < progress.currentStepIndex ||
                  (index == progress.currentStepIndex &&
                      progress.isStepComplete);

              Color dotColor;
              if (isDone) {
                dotColor = palette.correctPitchColor;
              } else if (isCurrent) {
                dotColor = palette.primaryAccent;
              } else {
                dotColor = palette.staffLinesColor.withValues(alpha: 0.3);
              }

              return InkWell(
                key: Key('lesson_step_dot_$index'),
                onTap: () => viewModel.jumpToLessonStep(index),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: dotColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: dotColor,
                      width: isCurrent ? 1.5 : 1.0,
                    ),
                  ),
                  child: Text(
                    'Paso ${index + 1}',
                    style: TextStyle(
                      color: dotColor,
                      fontSize: 11,
                      fontWeight: isCurrent
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 16),

          // Tarjeta Hero: Nota Objetivo y Estado de Afinación
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: palette.cardBackground,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: inTune
                    ? palette.correctPitchColor
                    : palette.staffLinesColor.withValues(alpha: 0.25),
                width: inTune ? 2.0 : 1.0,
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.primaryAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        step.writtenNoteName != null
                            ? 'Escrito: ${step.writtenNoteName} (Suena: ${step.targetNoteName})'
                            : 'Objetivo: ${step.targetNoteName}',
                        style: TextStyle(
                          color: palette.primaryAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      '${targetHz.toStringAsFixed(1)} Hz (±${tol.toStringAsFixed(1)} cents)',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Nota Gigante
                Text(
                  step.writtenNoteName ?? step.targetNoteName,
                  style: TextStyle(
                    color: inTune
                        ? palette.correctPitchColor
                        : palette.textColor,
                    fontSize: 52,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.0,
                  ),
                ),
                if (step.writtenNoteName != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Tono Real de Concierto: ${step.targetNoteName}',
                    style: TextStyle(
                      color: palette.secondaryAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 4),

                // Desviación en tiempo real
                if (detectedPitch > 20.0) ...[
                  Text(
                    'Detectado: ${viewModel.noteName} (${detectedPitch.toStringAsFixed(1)} Hz) • ${detectedCents >= 0 ? "+" : ""}${detectedCents.toStringAsFixed(1)} cents',
                    style: TextStyle(
                      color: inTune
                          ? palette.correctPitchColor
                          : (detectedCents.abs() <= tol * 1.5
                                ? palette.secondaryAccent
                                : palette.errorPitchColor),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ] else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        isListening
                            ? 'Esperando emisión sonora...'
                            : 'Micrófono inactivo.',
                        style: TextStyle(
                          color: palette.textMutedColor,
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      if (!isListening) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          key: const Key('lesson_toggle_mic_btn'),
                          onTap: () => viewModel.toggleRecording(),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StudioIcon(
                                  StudioIconId.audioMicOn,
                                  size: 14,
                                  color: palette.primaryAccent,
                                  tintCustomAsset: true,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Activar Micrófono',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: palette.primaryAccent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 10),

                // Barra de Progreso del Tiempo Sostenido
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    key: const Key('lesson_progress_bar'),
                    value: progressRatio,
                    minHeight: 12,
                    backgroundColor: palette.staffLinesColor.withValues(
                      alpha: 0.15,
                    ),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      progress.isStepComplete
                          ? palette.correctPitchColor
                          : palette.primaryAccent,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sostenido: ${progress.sustainedSeconds.toStringAsFixed(1)}s / ${step.targetDurationSeconds.toStringAsFixed(1)}s',
                      style: TextStyle(
                        color: palette.textColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${(progressRatio * 100).toInt()}%',
                      style: TextStyle(
                        color: progress.isStepComplete
                            ? palette.correctPitchColor
                            : palette.primaryAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Tarjeta de Consejo Biomecánico & Pedagógico
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.cardBackground,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: palette.staffLinesColor.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StudioIcon(
                  StudioIconId.modulePedagogy,
                  color: palette.secondaryAccent,
                  size: 20,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Consejo Pedagógico',
                        style: TextStyle(
                          color: palette.secondaryAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        step.feedbackTip,
                        style: TextStyle(
                          color: palette.textColor,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Botonera de Control: Tono Guía & Acciones
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('lesson_reference_tone_btn'),
                  onPressed: () {
                    viewModel.playReferenceTone(step.targetNoteName);
                  },
                  icon: StudioIcon(
                    StudioIconId.audioVolumeOn,
                    size: 16,
                    color: palette.primaryAccent,
                    tintCustomAsset: true,
                  ),
                  label: const Text('Escuchar Tono Guía'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.primaryAccent,
                    side: BorderSide(
                      color: palette.primaryAccent.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                key: const Key('switch_or_cancel_lesson_btn'),
                onPressed: () => viewModel.cancelGuidedLesson(),
                icon: StudioIcon(
                  StudioIconId.moduleScoreSheet,
                  size: 16,
                  color: palette.textColor,
                  tintCustomAsset: true,
                ),
                label: const Text('Cambiar Lección'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.textColor,
                  side: BorderSide(
                    color: palette.staffLinesColor.withValues(alpha: 0.3),
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),

          // Estado de Lección Completa
          if (progress.isLessonComplete) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.correctPitchColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.correctPitchColor),
              ),
              child: Column(
                children: [
                  Text(
                    'Lección Completada con Éxito',
                    style: TextStyle(
                      color: palette.correctPitchColor,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Has sostenido todas las notas con la tolerancia requerida. ¡Excelente control biomecánico!',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.textColor, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    key: const Key('lesson_restart_btn'),
                    onPressed: () =>
                        viewModel.startGuidedLesson(progress.lesson),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.correctPitchColor,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Repetir Lección',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Lista de catálogo de lecciones curadas disponibles.
