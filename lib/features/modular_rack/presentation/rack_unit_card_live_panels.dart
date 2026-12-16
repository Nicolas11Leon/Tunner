part of 'rack_unit_card.dart';

extension _RackUnitCardLivePanels on RackUnitCard {
  Widget _buildModuleContent(BuildContext context) {
    final tunerViewModel = _resolveTunerViewModel(context);
    final tokens = StudioThemeScope.tokensOf(context);
    switch (module.moduleType) {
      case RackModuleType.strobeTuner:
        return _buildStrobeTunerContent(tunerViewModel, tokens);
      case RackModuleType.metronome:
        return _buildMetronomeContent(tunerViewModel, context);
      case RackModuleType.scoreNotation:
        return _buildScoreNotationContent(tunerViewModel, context);
      case RackModuleType.practiceRecorder:
        return _buildRecorderContent(tunerViewModel, context);
      case RackModuleType.vocalAutoTune:
        return _buildAutoTuneContent(tunerViewModel, context);
      case RackModuleType.harmonicDrone:
        return _buildDroneContent(tunerViewModel, context);
      case RackModuleType.spectrogram:
        return _buildSpectrogramContent(tunerViewModel, context);
      case RackModuleType.chordAnalyzer:
        return _buildChordAnalyzerContent(tunerViewModel, context);
      case RackModuleType.guidedLessons:
        return _buildGuidedLessonsContent(tunerViewModel, context);
      case RackModuleType.earTrainer:
        return _buildEarTrainerContent(tunerViewModel, context);
      case RackModuleType.djConsole:
        return _buildLiveDjConsoleRackPanel(context, module, tunerViewModel);
      case RackModuleType.stemMixer:
        return _buildLiveStemMixerRackPanel(context, module, tunerViewModel);
    }
  }

  Widget _buildLiveDjConsoleRackPanel(
    BuildContext context,
    RackModuleEntity mod,
    TunerViewModel tunerVm,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final telemetryText =
        'SYNC TEMPO: ${tunerVm.bpm} BPM • A4: ${tunerVm.referencePitch.toStringAsFixed(1)} Hz';

    return Container(
      key: const Key('rack_unit_dj_console_live_panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.moduleDjConsole,
                color: tokens.accentPrimary,
                size: 18,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  telemetryText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${mod.inputPorts.length}IN/${mod.outputPorts.length}OUT',
                style: const TextStyle(color: Colors.white38, fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                key: const Key('rack_dj_nudge_minus_btn'),
                label: Text('-2 BPM'),
                labelStyle: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                backgroundColor: Colors.white12,
                side: const BorderSide(color: Colors.white24),
                onPressed: () => tunerVm.updateBpm(tunerVm.bpm - 2),
              ),
              ActionChip(
                key: const Key('rack_dj_nudge_plus_btn'),
                label: const Text('+2 BPM'),
                labelStyle: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                backgroundColor: Colors.white12,
                side: const BorderSide(color: Colors.white24),
                onPressed: () => tunerVm.updateBpm(tunerVm.bpm + 2),
              ),
              ElevatedButton.icon(
                key: const Key('rack_dj_open_modal_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accentPrimary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const StudioIcon(
                  StudioIconId.uiWorkspaceLayout,
                  size: 14,
                  tintCustomAsset: true,
                ),
                label: const Text(
                  'ABRIR CONSOLA DJ',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  DjConsoleViewModel? providedDjVm;
                  try {
                    providedDjVm = context.read<DjConsoleViewModel>();
                  } on ProviderNotFoundException {
                    providedDjVm = null;
                  }
                  final djVm = providedDjVm ?? DjConsoleViewModel();
                  unawaited(
                    DjConsoleModal.show(
                      context,
                      djVm,
                      tunerVm.currentPalette,
                    ).whenComplete(() {
                      if (providedDjVm == null) djVm.dispose();
                    }),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLiveStemMixerRackPanel(
    BuildContext context,
    RackModuleEntity mod,
    TunerViewModel tunerVm,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final mixer = tunerVm.mixerConsole;
    final tracks = mixer.stems.isNotEmpty
        ? <AudioTrack>[mixer.metronomeTrack, ...mixer.stems]
        : <AudioTrack>[
            mixer.metronomeTrack,
            ...MixerConsoleEntity.defaultSetup().stems,
          ];
    final isMinusOneActive = tunerVm.isMinusOneActive;

    return Container(
      key: const Key('rack_unit_stem_mixer_live_panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: tracks.map((track) {
              final isMuted = track.isMuted;
              return ActionChip(
                key: Key('rack_stem_mute_${track.id}'),
                avatar: StudioIcon(
                  isMuted
                      ? StudioIconId.audioMicOff
                      : StudioIconId.audioVolumeOn,
                  size: 14,
                  color: isMuted ? tokens.accentDanger : tokens.accentSuccess,
                  tintCustomAsset: true,
                ),
                label: Text(
                  isMuted ? '${track.title} (M)' : track.title,
                  style: TextStyle(
                    color: isMuted ? tokens.accentDanger : Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                backgroundColor: isMuted
                    ? tokens.accentDanger.withValues(alpha: 0.16)
                    : Colors.white12,
                side: BorderSide(
                  color: isMuted ? tokens.accentDanger : Colors.white24,
                ),
                onPressed: () => tunerVm.toggleTrackMute(track.id),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                key: const Key('rack_stem_minus_one_btn'),
                selected: isMinusOneActive,
                label: Text(
                  'Minus-One',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                ),
                labelStyle: TextStyle(
                  color: isMinusOneActive ? Colors.black : Colors.white,
                ),
                selectedColor: tokens.accentSuccess,
                backgroundColor: Colors.white12,
                checkmarkColor: Colors.black,
                side: BorderSide(
                  color: isMinusOneActive
                      ? tokens.accentSuccess
                      : Colors.white24,
                ),
                onSelected: (_) => tunerVm.toggleMinusOneMode(),
              ),
              OutlinedButton.icon(
                key: const Key('rack_stem_open_mixer_modal_btn'),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: tokens.accentSecondary),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: StudioIcon(
                  StudioIconId.moduleSpectrogram,
                  size: 14,
                  color: tokens.accentSecondary,
                  tintCustomAsset: true,
                ),
                label: Text(
                  'MEZCLADOR',
                  style: TextStyle(
                    color: tokens.accentSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () => StemMixerModal.show(context, tunerVm),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- SUB-VISTAS INTERACTIVAS POR MÓDULO ---

  Widget _buildStrobeTunerContent(
    TunerViewModel tuner,
    StudioDesignTokens tokens,
  ) {
    final instrument = viewModel.activeInstrument;
    final hasPitch = tuner.frequency > 20.0;
    final displayNote = hasPitch
        ? tuner.writtenNoteName
        : (instrument.acousticRange.standardTuningNoteNames.isNotEmpty
              ? instrument.acousticRange.standardTuningNoteNames.first
              : 'A4');
    final cents = tuner.cents;
    final isInTune = hasPitch && cents.abs() <= tuner.centsTolerance;
    final deviationText = hasPitch
        ? '${cents >= 0 ? "+" : ""}${cents.toStringAsFixed(1)} ¢ (${isInTune ? "EN TONO" : (cents > 0 ? "ALTO" : "BAJO")})'
        : 'EN ESPERA DE SEÑAL';
    final deviationColor = hasPitch
        ? (isInTune
              ? tokens.accentSuccess
              : (cents.abs() < 15 ? tokens.accentWarning : tokens.accentDanger))
        : Colors.white38;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Column(
              children: [
                const Text(
                  'NOTA ACTIVA',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 9,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  displayNote,
                  style: TextStyle(
                    color: instrument.visualProfile.primaryAccentColor,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Column(
              children: [
                const Text(
                  'DESVIACIÓN EN CENTS',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 9,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  deviationText,
                  style: TextStyle(
                    color: deviationColor,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  hasPitch
                      ? '${tuner.frequency.toStringAsFixed(1)} Hz'
                      : '${instrument.acousticRange.minFrequencyHz.toStringAsFixed(1)} Hz (Ref Min)',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        InstrumentEmulationSurfaceWidget(
          instrument: instrument,
          onFrequencyTriggered: (freq) {
            if (freq > 20.0) {
              unawaited(
                tuner.audioSynthesizer.playNoteTone(
                  frequency: freq,
                  duration: const Duration(milliseconds: 350),
                  volume: 0.7,
                ),
              );
            }
          },
          onDrumHitTriggered: (padIndex) {
            unawaited(
              tuner.audioSynthesizer.playMetronomeClick(
                isDownbeat: padIndex == 0,
                volume: 0.8,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMetronomeContent(TunerViewModel tuner, BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final sig = tuner.currentMeasureTimeSignature;
    final isPlaying = tuner.isMetronomePlaying;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'TEMPO: ${tuner.bpm} BPM • ${sig.numerator}/${sig.denominator}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            Row(
              children: [
                ActionChip(
                  label: Text('TAP TEMPO'),
                  labelStyle: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  backgroundColor: Colors.white12,
                  onPressed: () => TapTempoModal.show(context, tuner),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: isPlaying ? 'Pausar Metrónomo' : 'Iniciar Metrónomo',
                  icon: StudioIcon(
                    isPlaying
                        ? StudioIconId.transportPause
                        : StudioIconId.transportPlay,
                    color: isPlaying
                        ? tokens.accentDanger
                        : tokens.accentSuccess,
                    size: 24,
                    tintCustomAsset: true,
                  ),
                  onPressed: tuner.toggleMetronome,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: tuner.bpm.clamp(40, 240).toDouble(),
            min: 40,
            max: 240,
            activeColor: tokens.accentSuccess,
            inactiveColor: Colors.white12,
            onChanged: (val) => tuner.updateBpm(val.round()),
          ),
        ),
      ],
    );
  }
}
