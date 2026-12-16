part of 'rack_unit_card.dart';

extension _RackUnitCardScoreTools on RackUnitCard {
  Widget _buildScoreNotationContent(
    TunerViewModel tuner,
    BuildContext context,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final title = tuner.activePackage.title;
    final currentMeasure = tuner.currentMeasureIndex + 1;
    final totalMeasures = tuner.totalMeasures;

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '𝄞',
                style: TextStyle(fontSize: 28, color: tokens.accentWarning),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isNotEmpty ? title : 'Partitura de Estudio',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Compás $currentMeasure de $totalMeasures • Clave de Sol',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Editar en Editor Canónico SMuFL',
                icon: StudioIcon(
                  StudioIconId.moduleScoreEditor,
                  color: tokens.textSecondary,
                  size: 20,
                  tintCustomAsset: true,
                ),
                onPressed: () => ScoreEditorModal.show(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  side: const BorderSide(color: Colors.white24),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: StudioIcon(
                  StudioIconId.uiAddRemove,
                  size: 14,
                  color: tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                label: Text(
                  'NUEVA',
                  style: TextStyle(color: Colors.white70, fontSize: 10),
                ),
                onPressed: () => StudioAssetsModals.showNewScoreDialog(
                  context: context,
                  viewModel: tuner,
                  onNavigateToTab: (_) {},
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  side: const BorderSide(color: Colors.white24),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: StudioIcon(
                  StudioIconId.fileOpen,
                  size: 14,
                  color: tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                label: const Text(
                  'IMPORTAR',
                  style: TextStyle(color: Colors.white70, fontSize: 10),
                ),
                onPressed: () => StudioAssetsModals.showImportScoreDialog(
                  context: context,
                  viewModel: tuner,
                  onNavigateToTab: (_) {},
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _buildRecorderContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final isRecording = tuner.isAudioRecording;
    final hasHistory = tuner.recordingHistory.isNotEmpty;
    final lastRecording = hasHistory ? tuner.recordingHistory.last : null;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            StudioIcon(
              isRecording
                  ? StudioIconId.transportRecord
                  : StudioIconId.moduleSpectrogram,
              color: isRecording ? tokens.accentDanger : tokens.accentPrimary,
              size: 28,
              tintCustomAsset: true,
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRecording
                      ? 'GRABANDO: ${_formatDuration(tuner.recordingDuration)}'
                      : (lastRecording != null
                            ? '${lastRecording.songTitle} (${_formatDuration(lastRecording.duration)})'
                            : 'GRABADOR DE ESTUDIO EN ESPERA'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  isRecording
                      ? '44.1 kHz • 24-bit PCM Flotante'
                      : '${tuner.recordingHistory.length} tomas en sesión',
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ],
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: isRecording
                  ? 'Detener Grabación'
                  : 'Iniciar Grabación de Práctica',
              icon: StudioIcon(
                isRecording
                    ? StudioIconId.transportStop
                    : StudioIconId.transportRecord,
                color: tokens.accentDanger,
                size: 24,
                tintCustomAsset: true,
              ),
              onPressed: () {
                if (isRecording) {
                  unawaited(tuner.stopPracticeRecording());
                } else {
                  unawaited(tuner.startPracticeRecording());
                }
              },
            ),
            IconButton(
              tooltip: hasHistory
                  ? 'Abrir Reproductor de Auto-Escucha'
                  : 'Sin grabaciones en sesión',
              icon: StudioIcon(
                StudioIconId.transportPlay,
                color: hasHistory ? tokens.textPrimary : tokens.textMuted,
                size: 24,
                tintCustomAsset: true,
              ),
              onPressed: hasHistory
                  ? () => PracticeRecordingPlayerModal.show(context)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAutoTuneContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final config = tuner.autoTuneConfig;
    final isActive = tuner.isAutoTuneActive;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'VELOCIDAD: ${config.retuneSpeedMs.toStringAsFixed(0)} ms',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            Text(
              'ESCALA: ${config.scaleType.displayName.toUpperCase()}',
              style: TextStyle(
                color: tokens.accentPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: tokens.accentPrimary),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
                icon: StudioIcon(
                  StudioIconId.moduleAutotune,
                  size: 14,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                label: Text(
                  'CONFIGURAR AUTOTUNE',
                  style: TextStyle(color: tokens.accentPrimary, fontSize: 11),
                ),
                onPressed: () => VocalAutoTuneModal.show(context, tuner),
              ),
            ),
            const SizedBox(width: 10),
            Switch(
              value: isActive,
              activeThumbColor: tokens.accentPrimary,
              onChanged: (_) => tuner.toggleAutoTune(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDroneContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final cfg = tuner.droneConfig;
    final rootName = HarmonicDroneConfig.chromaticNoteNames[cfg.rootNoteIndex];
    final isPlaying = tuner.isDronePlaying;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'FUNDAMENTAL: $rootName${cfg.octave}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              cfg.includeFifth
                  ? '+ Quinta Justa • Timbre ${cfg.timbre.name}'
                  : 'Tono simple • Timbre ${cfg.timbre.name}',
              style: TextStyle(color: tokens.accentSecondary, fontSize: 10),
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: isPlaying ? 'Detener Tono Pedal' : 'Activar Tono Pedal',
              icon: StudioIcon(
                isPlaying
                    ? StudioIconId.transportPause
                    : StudioIconId.transportPlay,
                color: isPlaying ? tokens.accentDanger : tokens.accentSecondary,
                size: 26,
                tintCustomAsset: true,
              ),
              onPressed: () => tuner.toggleDrone(),
            ),
            IconButton(
              tooltip: 'Configuración Avanzada de Dron',
              icon: StudioIcon(
                StudioIconId.uiSettings,
                color: tokens.textSecondary,
                size: 20,
                tintCustomAsset: true,
              ),
              onPressed: () => HarmonicDroneModal.show(context, tuner),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSpectrogramContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return ValueListenableBuilder<AcousticSpectrumTelemetry>(
      valueListenable: tuner.telemetryBus.spectrum,
      builder: (context, spectrum, _) {
        final hasSignal =
            tuner.frequency > 20.0 ||
            spectrum.timbreAnalysis.harmonics.isNotEmpty;
        final hasSpectrumChroma = spectrum.chromaVector.any((e) => e > 0.0);
        final chroma = hasSpectrumChroma
            ? spectrum.chromaVector
            : tuner.activeChromaVector;

        return InkWell(
          onTap: () => HarmonicSpectrogramModal.show(context),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(12, (i) {
                    final energy = hasSignal && chroma.length > i
                        ? chroma[i]
                        : 0.05;
                    final barHeight = (8.0 + (energy * 42.0)).clamp(6.0, 50.0);
                    return Container(
                      width: 8,
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: hasSignal
                            ? tokens.accentPrimary.withValues(
                                alpha: (0.4 + energy * 0.6).clamp(0.2, 1.0),
                              )
                            : Colors.white12,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Toca para abrir Laboratorio Acústico y Análisis de Armónicos',
                  style: TextStyle(color: Colors.white38, fontSize: 9),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildChordAnalyzerContent(
    TunerViewModel tuner,
    BuildContext context,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    return ValueListenableBuilder<AcousticChordTelemetry>(
      valueListenable: tuner.telemetryBus.chord,
      builder: (context, chordTelemetry, _) {
        final isActive = tuner.isChordRecognitionActive;
        final chord = isActive && chordTelemetry.chord.isRecognized
            ? chordTelemetry.chord
            : tuner.recognizedChord;
        final chordName = chord.displayName.isNotEmpty
            ? chord.displayName
            : 'Sin acordes detectados';

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ACORDE: $chordName',
                    style: TextStyle(
                      color: tokens.accentWarning,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    isActive
                        ? 'Escuchando polifonía en vivo'
                        : 'Detector en standby',
                    style: const TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: isActive
                      ? 'Pausar Reconocimiento'
                      : 'Activar Reconocimiento',
                  icon: StudioIcon(
                    isActive
                        ? StudioIconId.moduleSpectrogram
                        : StudioIconId.audioMicOff,
                    color: isActive ? tokens.accentWarning : tokens.textMuted,
                    size: 22,
                    tintCustomAsset: true,
                  ),
                  onPressed: tuner.toggleChordRecognition,
                ),
                IconButton(
                  tooltip: 'Abrir Radar y Voicing Polifónico',
                  icon: StudioIcon(
                    StudioIconId.uiWorkspaceLayout,
                    color: tokens.textSecondary,
                    size: 20,
                    tintCustomAsset: true,
                  ),
                  onPressed: () => ChordAnalyzerModal.show(context, tuner),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildGuidedLessonsContent(
    TunerViewModel tuner,
    BuildContext context,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final hasLesson = tuner.hasActiveGuidedLesson;
    final progress = tuner.activeLessonProgress;
    final lessonTitle = hasLesson && progress != null
        ? progress.lesson.title
        : 'SIN LECCIÓN ACTIVA';
    final accuracy = hasLesson && progress != null
        ? '${(progress.totalAccumulatedAccuracy * 100).toStringAsFixed(0)}%'
        : '--%';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lessonTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                'PRECISIÓN ACÚSTICA: $accuracy',
                style: TextStyle(
                  color: tokens.accentSuccess,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: tokens.accentSuccess),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: StudioIcon(
            StudioIconId.modulePedagogy,
            size: 14,
            color: tokens.accentSuccess,
            tintCustomAsset: true,
          ),
          label: Text(
            hasLesson ? 'VER GUÍA' : 'ELEGIR',
            style: TextStyle(
              color: tokens.accentSuccess,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          onPressed: () => GuidedLessonsModal.show(context, tuner),
        ),
      ],
    );
  }

  Widget _buildEarTrainerContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ENTRENAMIENTO A CIEGAS',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Identificación de intervalos auditivos',
              style: TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ],
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: tokens.accentSecondary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const StudioIcon(
            StudioIconId.modulePedagogy,
            size: 14,
            tintCustomAsset: true,
          ),
          label: const Text(
            'ENTRENAR',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
          onPressed: () => BlindEarTrainerModal.show(context, tuner),
        ),
      ],
    );
  }
}
