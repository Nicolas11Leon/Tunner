part of 'score_editor_modal.dart';

extension _ScoreEditorNoteControls on _ScoreEditorModalState {
  List<Widget> _noteControls(
    TunerViewModel vm,
    TunnerThemePalette palette,
    int safeMeasureIndex,
    int totalTicks,
    int totalMeasures,
    MeasureRhythmValidation rhythm,
  ) => [
    // 1. Selector de Compás
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.cardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: palette.staffLinesColor.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const StudioIcon(
              StudioIconId.transportRewind,
              size: 16,
              tintCustomAsset: true,
            ),
            color: safeMeasureIndex > 0
                ? palette.primaryAccent
                : palette.textMutedColor.withValues(alpha: 0.3),
            onPressed: safeMeasureIndex > 0
                ? () => _update(
                    () => _selectedMeasureIndex = safeMeasureIndex - 1,
                  )
                : null,
          ),
          Expanded(
            child: Text(
              "Compás ${safeMeasureIndex + 1} de $totalMeasures",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textColor,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          IconButton(
            icon: const StudioIcon(
              StudioIconId.transportForward,
              size: 16,
              tintCustomAsset: true,
            ),
            color: safeMeasureIndex < totalMeasures - 1
                ? palette.primaryAccent
                : palette.textMutedColor.withValues(alpha: 0.3),
            onPressed: safeMeasureIndex < totalMeasures - 1
                ? () => _update(
                    () => _selectedMeasureIndex = safeMeasureIndex + 1,
                  )
                : null,
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            icon: StudioIcon(
              StudioIconId.uiSettings,
              color: palette.textColor,
              size: 20,
              tintCustomAsset: true,
            ),
            onSelected: (val) {
              if (val == 'add') {
                vm.addScoreMeasure();
                _update(() => _selectedMeasureIndex = totalMeasures);
              } else if (val == 'remove') {
                vm.removeScoreMeasure(safeMeasureIndex);
                _update(
                  () => _selectedMeasureIndex = (safeMeasureIndex - 1).clamp(
                    0,
                    totalMeasures,
                  ),
                );
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'add',
                child: Text('Añadir Compás al Final'),
              ),
              if (totalMeasures > 1)
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Eliminar Compás Actual'),
                ),
            ],
          ),
        ],
      ),
    ),

    const SizedBox(height: 12),

    if (!rhythm.isComplete) ...[
      Text(
        rhythm.hasInvalidEvents
            ? 'Compás con eventos inválidos o solapados'
            : 'Compás incompleto: ${rhythm.gaps.length} huecos',
        key: const Key('measure_rhythm_warning'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      if (!rhythm.hasInvalidEvents)
        TextButton(
          key: const Key('fill_measure_rests'),
          onPressed: () => vm.fillScoreMeasureRests(safeMeasureIndex),
          child: const Text('Completar con silencios'),
        ),
      const SizedBox(height: 12),
    ],

    // 2. Paleta de Duraciones Rítmicas
    Text(
      "FIGURA RÍTMICA",
      style: TextStyle(
        color: palette.textMutedColor,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.1,
      ),
    ),
    const SizedBox(height: 6),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _durationChip(label: "Redonda", ticks: 16, palette: palette),
        _durationChip(
          label: "Blanca.",
          tooltip: "Blanca con puntillo (12 ticks)",
          ticks: 12,
          palette: palette,
        ),
        _durationChip(label: "Blanca", ticks: 8, palette: palette),
        _durationChip(
          label: "Negra.",
          tooltip: "Negra con puntillo (6 ticks)",
          ticks: 6,
          palette: palette,
        ),
        _durationChip(label: "Negra", ticks: 4, palette: palette),
        _durationChip(
          label: "Corchea.",
          tooltip: "Corchea con puntillo (3 ticks)",
          ticks: 3,
          palette: palette,
        ),
        _durationChip(label: "Corchea", ticks: 2, palette: palette),
        _durationChip(label: "Semicorchea", ticks: 1, palette: palette),
      ],
    ),

    const SizedBox(height: 8),

    // 3. Posición Temporal (Tick de Inicio)
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          "PULSO DE INICIO (TICK)",
          style: TextStyle(
            color: palette.textMutedColor,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.1,
          ),
        ),
        Text(
          "Tick $_selectedStartTick / $totalTicks",
          style: TextStyle(
            color: palette.primaryAccent,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
    SliderTheme(
      data: SliderThemeData(
        activeTrackColor: palette.primaryAccent,
        inactiveTrackColor: palette.staffLinesColor.withValues(alpha: 0.3),
        thumbColor: palette.primaryAccent,
        trackHeight: 3,
      ),
      child: Slider(
        value: _selectedStartTick
            .clamp(0, math.max(0, totalTicks - 1))
            .toDouble(),
        min: 0,
        max: math.max(0, totalTicks - 1).toDouble(),
        divisions: math.max(1, totalTicks - 1),
        onChanged: (val) => _update(() => _selectedStartTick = val.round()),
      ),
    ),

    // 4. Selector de Nota, Alteración y Octava
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            "ALTURA Y TONO",
            style: TextStyle(
              color: palette.textMutedColor,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.1,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilterChip(
              key: const Key('score_editor_chord_mode_toggle'),
              label: const Text("Acorde"),
              selected: _isChordMode,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              selectedColor: palette.primaryAccent.withValues(alpha: 0.3),
              labelStyle: TextStyle(
                color: _isChordMode ? palette.primaryAccent : palette.textColor,
                fontWeight: _isChordMode ? FontWeight.bold : FontWeight.normal,
                fontSize: 12,
              ),
              onSelected: (selected) => _update(() {
                _isChordMode = selected;
                if (_isChordMode) {
                  _isRestMode = false;
                }
              }),
            ),
            const SizedBox(width: 4),
            Checkbox(
              value: _isRestMode,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              activeColor: palette.secondaryAccent,
              onChanged: (val) => _update(() {
                _isRestMode = val ?? false;
                if (_isRestMode) _isChordMode = false;
              }),
            ),
            Text(
              "Silencio",
              style: TextStyle(color: palette.textColor, fontSize: 12),
            ),
          ],
        ),
      ],
    ),

    if (!_isRestMode) ...[
      // Teclado diatónico
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: ["Do", "Re", "Mi", "Fa", "Sol", "La", "Si"].map((note) {
          final isSel = _selectedBaseNote == note;
          return ChoiceChip(
            label: Text(note),
            selected: isSel,
            selectedColor: palette.primaryAccent.withValues(alpha: 0.3),
            labelStyle: TextStyle(
              color: isSel ? palette.primaryAccent : palette.textColor,
              fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
            ),
            onSelected: (_) => _update(() => _selectedBaseNote = note),
          );
        }).toList(),
      ),
      const SizedBox(height: 8),

      // Alteraciones y Octava
      Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              children: [
                _accidentalChip(label: "♮ Natural", val: "", palette: palette),
                _accidentalChip(
                  label: "♯ Sostenido",
                  val: "#",
                  palette: palette,
                ),
                _accidentalChip(label: "♭ Bemol", val: "b", palette: palette),
              ],
            ),
          ),
          // Octava
          Row(
            children: [
              IconButton(
                key: const Key('score_editor_octave_down_btn'),
                icon: const StudioIcon(
                  StudioIconId.uiAddRemove,
                  size: 18,
                  tintCustomAsset: true,
                ),
                color: palette.textColor,
                onPressed: _selectedOctave > 0
                    ? () => _update(() => _selectedOctave--)
                    : null,
              ),
              Text(
                "Oct $_selectedOctave",
                style: TextStyle(
                  color: palette.primaryAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                key: const Key('score_editor_octave_up_btn'),
                icon: const StudioIcon(
                  StudioIconId.uiAddRemove,
                  size: 18,
                  tintCustomAsset: true,
                ),
                color: palette.textColor,
                onPressed: _selectedOctave < 8
                    ? () => _update(() => _selectedOctave++)
                    : null,
              ),
            ],
          ),
        ],
      ),

      if (_isChordMode) ...[
        const SizedBox(height: 10),
        Container(
          key: const Key('score_editor_chord_panel'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.cardBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: palette.secondaryAccent.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      "ACORDE POLIFÓNICO (${_chordNotes.length} notas)",
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('score_editor_add_chord_note_btn'),
                    onPressed: () {
                      final note = _currentFormattedNoteName;
                      if (!_chordNotes.contains(note)) {
                        _update(() => _chordNotes.add(note));
                      }
                    },
                    icon: StudioIcon(
                      StudioIconId.fileNew,
                      size: 16,
                      color: palette.primaryAccent,
                      tintCustomAsset: true,
                    ),
                    label: Text(
                      "Añadir $_currentFormattedNoteName",
                      style: TextStyle(
                        color: palette.primaryAccent,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (_chordNotes.isNotEmpty)
                    TextButton(
                      key: const Key('score_editor_clear_chord_btn'),
                      onPressed: () => _update(() => _chordNotes.clear()),
                      child: Text(
                        "Limpiar",
                        style: TextStyle(
                          color: palette.errorPitchColor,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
              if (_chordNotes.isEmpty)
                Text(
                  "Selecciona notas y pulsa Añadir para construir el acorde simultáneo.",
                  style: TextStyle(color: palette.textMutedColor, fontSize: 11),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _chordNotes.map((note) {
                    return InputChip(
                      key: Key('chord_note_chip_$note'),
                      label: Text(
                        note,
                        style: TextStyle(
                          color: palette.textColor,
                          fontSize: 12,
                        ),
                      ),
                      deleteIconColor: palette.errorPitchColor,
                      onDeleted: () => _update(() => _chordNotes.remove(note)),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    ],

    const SizedBox(height: 16),
  ];

  Widget _durationChip({
    required String label,
    required int ticks,
    required TunnerThemePalette palette,
    String? tooltip,
  }) {
    final isSel = _selectedDurationTicks == ticks;
    final chip = ChoiceChip(
      key: Key('duration_chip_$ticks'),
      label: Text(label),
      selected: isSel,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: palette.primaryAccent.withValues(alpha: 0.3),
      labelStyle: TextStyle(
        color: isSel ? palette.primaryAccent : palette.textColor,
        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      onSelected: (_) => _update(() => _selectedDurationTicks = ticks),
    );
    if (tooltip != null) {
      return Tooltip(message: tooltip, child: chip);
    }
    return chip;
  }

  Widget _accidentalChip({
    required String label,
    required String val,
    required TunnerThemePalette palette,
  }) {
    final isSel = _selectedAccidental == val;
    return ChoiceChip(
      label: Text(label),
      selected: isSel,
      selectedColor: palette.secondaryAccent.withValues(alpha: 0.3),
      labelStyle: TextStyle(
        color: isSel ? palette.secondaryAccent : palette.textColor,
        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      onSelected: (_) => _update(() => _selectedAccidental = val),
    );
  }
}
