part of 'song_decomposer_modal.dart';

mixin _SongDecomposerControls on _SongDecomposerStateBase {
  Widget _buildAudioSourceIngestPanel(
    TunnerThemePalette palette,
    bool isDark,
    List<PracticeRecordingEntity> recordings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Panel de Ingesta Directa de Audio Real (WAV / MIDI / Obra Actual / Tomas del Estudio)
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.scaffoldBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: palette.primaryAccent.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StudioIcon(
                    StudioIconId.moduleSpectrogram,
                    tintCustomAsset: true,
                    size: 16,
                    color: palette.primaryAccent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "Fuente de Audio o Partitura para Descomponer en 4 Stems",
                      style: TextStyle(
                        color: palette.textColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ElevatedButton.icon(
                    key: const Key('decomposer_pick_audio_file_btn'),
                    onPressed: _importAudioOrScoreFile,
                    icon: const StudioIcon(
                      StudioIconId.fileWavAudio,
                      size: 14,
                      tintCustomAsset: true,
                    ),
                    label: const Text(
                      "Cargar Audio WAV / MIDI / XML...",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.primaryAccent,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      elevation: 0,
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('decomposer_from_active_score_btn'),
                    onPressed: () {
                      final active = widget.viewModel.activePackage;
                      _loadFromHierarchicalScore(
                        active.score,
                        customTitle: "${active.title} (Stems)",
                        customComposer: active.composer,
                        customBpm: active.score.baseBpm,
                      );
                    },
                    icon: StudioIcon(
                      StudioIconId.fileFolder,
                      tintCustomAsset: true,
                      size: 14,
                      color: palette.primaryAccent,
                    ),
                    label: Text(
                      "Extraer de Obra Actual (${widget.viewModel.activePackage.title})",
                      style: TextStyle(fontSize: 11, color: palette.textColor),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: palette.surfaceBorderColor),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  for (final entry
                      in recordings.take(3).toList().asMap().entries)
                    ActionChip(
                      avatar: StudioIcon(
                        StudioIconId.audioMicOn,
                        tintCustomAsset: true,
                        size: 13,
                        color: palette.secondaryAccent,
                      ),
                      label: Text(
                        "Toma: ${entry.value.songTitle}",
                        style: TextStyle(
                          fontSize: 10.5,
                          color: palette.textColor,
                        ),
                      ),
                      backgroundColor: palette.cardBackground,
                      side: BorderSide(color: palette.surfaceBorderColor),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onPressed: () {
                        final rec = entry.value;
                        final pitchTrack = _resolvePitchTrackForRecording(
                          rec,
                          entry.key,
                          recordings,
                        );
                        final notation = _extractNotationFromPitchTrack(
                          pitchTrack,
                        );
                        setState(() {
                          _titleController.text = "${rec.songTitle} (Stems)";
                          _bpm = rec.bpm.clamp(40, 220);
                          _notationController.text = notation;
                        });
                      },
                    ),
                  if (recordings.isEmpty)
                    for (final take
                        in widget.viewModel.multiTrackSession.takes.reversed
                            .take(3))
                      ActionChip(
                        avatar: StudioIcon(
                          StudioIconId.audioMicOn,
                          tintCustomAsset: true,
                          size: 13,
                          color: palette.secondaryAccent,
                        ),
                        label: Text(
                          "Toma: ${take.name}",
                          style: TextStyle(
                            fontSize: 10.5,
                            color: palette.textColor,
                          ),
                        ),
                        backgroundColor: palette.cardBackground,
                        side: BorderSide(color: palette.surfaceBorderColor),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onPressed: () {
                          final notation = _extractNotationFromPitchTrack(
                            take.pitchTrack,
                          );
                          setState(() {
                            _titleController.text = "${take.name} (Stems)";
                            _bpm = widget.viewModel.multiTrackSession.bpm.clamp(
                              40,
                              220,
                            );
                            _notationController.text = notation;
                          });
                        },
                      ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildQuickNoteKeypad(TunnerThemePalette palette) {
    final notes = ['Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Si', 'R'];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.scaffoldBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.surfaceBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Selectores de Octava, Alteración y Duración
          Row(
            children: [
              // Octava (rango completo 0..8)
              Text(
                "Octava:",
                style: TextStyle(color: palette.textMutedColor, fontSize: 11),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final oct in [0, 1, 2, 3, 4, 5, 6, 7, 8])
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ChoiceChip(
                            label: Text(
                              "$oct",
                              style: const TextStyle(fontSize: 10),
                            ),
                            selected: _selectedOctave == oct,
                            onSelected: (_) =>
                                setState(() => _selectedOctave = oct),
                            selectedColor: palette.primaryAccent,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Alteración
              for (final acc in ['', '#', 'b'])
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: ChoiceChip(
                    label: Text(
                      acc.isEmpty ? "Natural" : acc,
                      style: const TextStyle(fontSize: 10),
                    ),
                    selected: _selectedAccidental == acc,
                    onSelected: (_) =>
                        setState(() => _selectedAccidental = acc),
                    selectedColor: palette.primaryAccent,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),

          // Duraciones (Figuras)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              Text(
                "Figura:",
                style: TextStyle(color: palette.textMutedColor, fontSize: 11),
              ),
              const SizedBox(width: 4),
              _buildDurationChip("Negra (1/4)", 4, palette),
              const SizedBox(width: 4),
              _buildDurationChip("Blanca (1/2)", 8, palette),
              const SizedBox(width: 4),
              _buildDurationChip("Corchea (1/8)", 2, palette),
              const SizedBox(width: 4),
              _buildDurationChip("Redonda (1)", 16, palette),
            ],
          ),
          const SizedBox(height: 8),

          // Teclado de notas
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final n in notes)
                ElevatedButton(
                  onPressed: () => _appendNote(n),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: n == 'R'
                        ? palette.surfaceBorderColor
                        : palette.cardBackground,
                    foregroundColor: palette.textColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    elevation: 0,
                    side: BorderSide(color: palette.surfaceBorderColor),
                  ),
                  child: Text(
                    n == 'R' ? 'Silencio' : n,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: n == 'R'
                          ? palette.textMutedColor
                          : palette.textColor,
                    ),
                  ),
                ),
              ElevatedButton.icon(
                onPressed: _appendBar,
                icon: const StudioIcon(
                  StudioIconId.moduleScoreEditor,
                  size: 14,
                  tintCustomAsset: true,
                ),
                label: const Text("| Compás", style: TextStyle(fontSize: 11)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.cardBackground,
                  foregroundColor: palette.primaryAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: BorderSide(color: palette.surfaceBorderColor),
                  elevation: 0,
                ),
              ),
              IconButton(
                icon: StudioIcon(
                  StudioIconId.uiCloseConfirm,
                  tintCustomAsset: true,
                  size: 16,
                  color: palette.textMutedColor,
                ),
                onPressed: _backspaceNote,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDurationChip(
    String label,
    int ticks,
    TunnerThemePalette palette,
  ) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 10)),
      selected: _selectedDuration == ticks,
      onSelected: (_) => setState(() => _selectedDuration = ticks),
      selectedColor: palette.primaryAccent,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildLayerFilterChip(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
    TunnerThemePalette palette,
  ) {
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: value,
      onSelected: onChanged,
      selectedColor: palette.primaryAccent.withValues(alpha: 0.25),
      checkmarkColor: palette.primaryAccent,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: value ? palette.primaryAccent : palette.surfaceBorderColor,
        ),
      ),
    );
  }

  Widget _buildStatMetric(
    String label,
    String value,
    TunnerThemePalette palette,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: palette.primaryAccent,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(color: palette.textMutedColor, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required TunnerThemePalette palette,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textMutedColor, fontSize: 11),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          style: TextStyle(color: palette.textColor, fontSize: 12),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: palette.textMutedColor.withValues(alpha: 0.6),
              fontSize: 12,
            ),
            filled: true,
            fillColor: palette.scaffoldBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.primaryAccent),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
          ),
        ),
      ],
    );
  }
}
