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
    final tokens = StudioThemeScope.tokensOf(context);
    final activePalette = context.select(
      (TunerViewModel v) => v.currentPalette,
    );
    final selectedProgress = context.select(
      (TunerViewModel v) => v.activeLessonProgress,
    );
    final selectedIsRecording = context.select(
      (TunerViewModel v) => v.isRecording,
    );
    final selectedFrequency = context.select((TunerViewModel v) => v.frequency);
    final selectedCents = context.select((TunerViewModel v) => v.cents);
    final selectedNoteName = context.select((TunerViewModel v) => v.noteName);
    final captureError = context.select(
      (TunerViewModel v) => v.lastCaptureErrorMessage,
    );

    return ValueListenableBuilder<TunerAcousticTelemetry>(
      valueListenable: viewModel.telemetryListenable,
      builder: (context, telemetry, _) {
        final activeProgress =
            viewModel.activeLessonProgress ?? selectedProgress ?? progress;
        final step = activeProgress.currentStep;
        final isListening = selectedIsRecording || telemetry.isRecording;
        final hasLivePitch = telemetry.frequency > 0 || viewModel.frequency > 0;
        final detectedPitch = telemetry.frequency > 0
            ? telemetry.frequency
            : (hasLivePitch ? selectedFrequency : 0.0);
        final detectedCents = telemetry.frequency > 0
            ? telemetry.cents
            : (hasLivePitch ? selectedCents : 0.0);
        final detectedNoteName =
            telemetry.noteName.isNotEmpty && telemetry.noteName != '--'
            ? telemetry.noteName
            : (hasLivePitch ? selectedNoteName : '--');
        final targetHz = step.targetFrequencyHz;
        final tol = step.toleranceCents;

        final detectedFreq = NoteEntity.frequencyForNote(detectedNoteName);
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

        final progressRatio = activeProgress.stepProgressRatio.clamp(0.0, 1.0);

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
                children: List.generate(activeProgress.lesson.totalSteps, (
                  index,
                ) {
                  final isCurrent = index == activeProgress.currentStepIndex;
                  final isDone =
                      index < activeProgress.currentStepIndex ||
                      (index == activeProgress.currentStepIndex &&
                          activeProgress.isStepComplete);

                  Color dotColor;
                  if (isDone) {
                    dotColor = activePalette.correctPitchColor;
                  } else if (isCurrent) {
                    dotColor = activePalette.primaryAccent;
                  } else {
                    dotColor = activePalette.staffLinesColor.withValues(
                      alpha: 0.3,
                    );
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
                  color: activePalette.cardBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: inTune
                        ? activePalette.correctPitchColor
                        : activePalette.staffLinesColor.withValues(alpha: 0.25),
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
                            color: activePalette.primaryAccent.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            step.writtenNoteName != null
                                ? 'Escrito: ${step.writtenNoteName} (Suena: ${step.targetNoteName})'
                                : 'Objetivo: ${step.targetNoteName}',
                            style: TextStyle(
                              color: activePalette.primaryAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Text(
                          '${targetHz.toStringAsFixed(1)} Hz (±${tol.toStringAsFixed(1)} cents)',
                          style: TextStyle(
                            color: activePalette.textMutedColor,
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
                            ? activePalette.correctPitchColor
                            : activePalette.textColor,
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
                          color: activePalette.secondaryAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),

                    // Desviación en tiempo real
                    if (detectedPitch > 20.0) ...[
                      Text(
                        'Detectado: $detectedNoteName (${detectedPitch.toStringAsFixed(1)} Hz) • ${detectedCents >= 0 ? "+" : ""}${detectedCents.toStringAsFixed(1)} cents',
                        key: const Key('lesson_live_pitch_feedback'),
                        style: TextStyle(
                          color: inTune
                              ? activePalette.correctPitchColor
                              : (detectedCents.abs() <= tol * 1.5
                                    ? activePalette.secondaryAccent
                                    : activePalette.errorPitchColor),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _LiveCentsGauge(
                        detectedCents: detectedCents,
                        toleranceCents: tol,
                        inTune: inTune,
                        noteMatches: noteMatches,
                        detectedPitchHz: detectedPitch,
                        targetHz: targetHz,
                        targetNoteName: step.targetNoteName,
                        palette: activePalette,
                        tokens: tokens,
                      ),
                    ] else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          StudioStatusLed(
                            key: const Key('lesson_mic_status_led'),
                            state: captureError != null
                                ? StudioLedState.danger
                                : (isListening
                                      ? StudioLedState.success
                                      : StudioLedState.off),
                            size: 6.0,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isListening
                                ? 'Esperando emisión sonora...'
                                : (captureError != null
                                      ? 'Error de captura de micrófono.'
                                      : 'Micrófono inactivo.'),
                            key: const Key('lesson_mic_status_text'),
                            style: TextStyle(
                              color: captureError != null && !isListening
                                  ? tokens.accentDanger
                                  : activePalette.textMutedColor,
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
                                      color: activePalette.primaryAccent,
                                      tintCustomAsset: true,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Activar Micrófono',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: activePalette.primaryAccent,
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
                        backgroundColor: activePalette.staffLinesColor
                            .withValues(alpha: 0.15),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          activeProgress.isStepComplete
                              ? activePalette.correctPitchColor
                              : activePalette.primaryAccent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Sostenido: ${activeProgress.sustainedSeconds.toStringAsFixed(1)}s / ${step.targetDurationSeconds.toStringAsFixed(1)}s',
                          style: TextStyle(
                            color: activePalette.textColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${(progressRatio * 100).toInt()}%',
                          style: TextStyle(
                            color: activeProgress.isStepComplete
                                ? activePalette.correctPitchColor
                                : activePalette.primaryAccent,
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
                  color: activePalette.cardBackground,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: activePalette.staffLinesColor.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StudioIcon(
                      StudioIconId.modulePedagogy,
                      color: activePalette.secondaryAccent,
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
                              color: activePalette.secondaryAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            step.feedbackTip,
                            style: TextStyle(
                              color: activePalette.textColor,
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
                        color: activePalette.primaryAccent,
                        tintCustomAsset: true,
                      ),
                      label: const Text('Escuchar Tono Guía'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: activePalette.primaryAccent,
                        side: BorderSide(
                          color: activePalette.primaryAccent.withValues(
                            alpha: 0.4,
                          ),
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
                      color: activePalette.textColor,
                      tintCustomAsset: true,
                    ),
                    label: const Text('Cambiar Lección'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: activePalette.textColor,
                      side: BorderSide(
                        color: activePalette.staffLinesColor.withValues(
                          alpha: 0.3,
                        ),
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
              if (activeProgress.isLessonComplete) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: activePalette.correctPitchColor.withValues(
                      alpha: 0.15,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: activePalette.correctPitchColor),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Lección Completada con Éxito',
                        style: TextStyle(
                          color: activePalette.correctPitchColor,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Has sostenido todas las notas con la tolerancia requerida. ¡Excelente control biomecánico!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: activePalette.textColor,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        key: const Key('lesson_restart_btn'),
                        onPressed: () =>
                            viewModel.startGuidedLesson(activeProgress.lesson),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: activePalette.correctPitchColor,
                          foregroundColor: tokens.textOnAccent,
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
      },
    );
  }
}

class _LiveCentsGauge extends StatelessWidget {
  final double detectedCents;
  final double toleranceCents;
  final bool inTune;
  final bool noteMatches;
  final double detectedPitchHz;
  final double targetHz;
  final String targetNoteName;
  final TunnerThemePalette palette;
  final StudioDesignTokens tokens;

  const _LiveCentsGauge({
    required this.detectedCents,
    required this.toleranceCents,
    required this.inTune,
    required this.noteMatches,
    required this.detectedPitchHz,
    required this.targetHz,
    required this.targetNoteName,
    required this.palette,
    required this.tokens,
  });

  @override
  Widget build(BuildContext context) {
    final double normalized = (detectedCents.clamp(-50.0, 50.0) / 50.0);
    final Color statusColor = inTune
        ? palette.correctPitchColor
        : (noteMatches && detectedCents.abs() <= toleranceCents * 1.5
              ? palette.secondaryAccent
              : palette.errorPitchColor);

    final String directionLabel;
    if (inTune) {
      directionLabel = 'En tono';
    } else if (!noteMatches) {
      directionLabel = detectedPitchHz < targetHz
          ? 'Nota grave · sube hacia $targetNoteName'
          : 'Nota aguda · baja hacia $targetNoteName';
    } else {
      directionLabel = detectedCents < 0
          ? 'Bajo · sube afinación'
          : 'Alto · baja afinación';
    }

    return Column(
      key: const Key('lesson_live_cents_gauge'),
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 14,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: palette.staffLinesColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(tokens.radiusSmall),
                ),
              ),
              Container(
                width: 2,
                height: 12,
                color: palette.correctPitchColor.withValues(alpha: 0.6),
              ),
              Align(
                key: const Key('lesson_live_cents_indicator'),
                alignment: Alignment(normalized, 0),
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: tokens.textOnAccent, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          directionLabel,
          key: const Key('lesson_live_direction_label'),
          style: TextStyle(
            color: statusColor,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Lista de catálogo de lecciones curadas disponibles.
