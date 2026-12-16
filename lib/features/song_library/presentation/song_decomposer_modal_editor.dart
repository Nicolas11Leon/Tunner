part of 'song_decomposer_modal.dart';

mixin _SongDecomposerEditor
    on _SongDecomposerStateBase, _SongDecomposerControls {
  Widget _buildEditorTab(
    TunnerThemePalette palette,
    bool isDark,
    List<MeasureEntity> parsedPreview,
    int totalNotes,
  ) {
    final recordings = widget.viewModel.recordingHistory;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAudioSourceIngestPanel(palette, isDark, recordings),

        // Fila de Título y Compositor
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _buildTextField(
                controller: _titleController,
                label: "Título de la Obra",
                hint: "Ej. Canon Didáctico",
                palette: palette,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _buildTextField(
                controller: _composerController,
                label: "Compositor",
                hint: "Tu nombre / Autor",
                palette: palette,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Fila de Métricas: BPM y Compás
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.scaffoldBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.surfaceBorderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Tempo (BPM)",
                          style: TextStyle(
                            color: palette.textMutedColor,
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          "$_bpm BPM",
                          style: TextStyle(
                            color: palette.textColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 3,
                        activeTrackColor: palette.primaryAccent,
                        thumbColor: palette.primaryAccent,
                        inactiveTrackColor: palette.surfaceBorderColor,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                      ),
                      child: Slider(
                        value: _bpm.toDouble(),
                        min: 40,
                        max: 220,
                        divisions: 90,
                        onChanged: (val) => setState(() => _bpm = val.round()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.scaffoldBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.surfaceBorderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Métrica",
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 4),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<TimeSignature>(
                        value: _timeSignature,
                        isDense: true,
                        dropdownColor: palette.cardBackground,
                        icon: StudioIcon(
                          StudioIconId.uiAddRemove,
                          tintCustomAsset: true,
                          color: palette.primaryAccent,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: TimeSignature.commonTime44,
                            child: Text(
                              "4/4 (Común)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          DropdownMenuItem(
                            value: TimeSignature.waltzTime34,
                            child: Text(
                              "3/4 (Vals)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          DropdownMenuItem(
                            value: TimeSignature(2, 4),
                            child: Text(
                              "2/4 (Binario)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          DropdownMenuItem(
                            value: TimeSignature(6, 8),
                            child: Text(
                              "6/8 (Compuesto)",
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                        onChanged: (newVal) {
                          if (newVal != null) {
                            setState(() => _timeSignature = newVal);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Campo de Notación Textual
        Text(
          "Notación Melódica (Sintaxis Libre)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          "Formato: Nota + Octava:Duración (ej. Do4:4 Re4:4 | Sol4:8) o letras (C4 D4 E4)",
          style: TextStyle(color: palette.textMutedColor, fontSize: 10),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _notationController,
          maxLines: 2,
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontFamily: 'monospace',
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: palette.scaffoldBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.surfaceBorderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: palette.primaryAccent),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),

        // Teclado interactivo de notas y modificadores
        _buildQuickNoteKeypad(palette),
        const SizedBox(height: 14),

        // Selector de Ensamble Multi-Instrumento
        Text(
          "Ensamble Multi-Instrumento (Particellas y Claves)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              key: const Key('ensemble_preset_standard'),
              label: const Text(
                "Capas Estandar",
                style: TextStyle(fontSize: 11),
              ),
              selected:
                  _selectedEnsemblePresetId == null &&
                  _selectedCustomInstruments.isEmpty,
              onSelected: (_) => setState(() {
                _selectedEnsemblePresetId = null;
                _selectedCustomInstruments.clear();
              }),
            ),
            for (final preset in EnsemblePresetEntity.standardPresets)
              ChoiceChip(
                key: Key('ensemble_preset_${preset.id}'),
                label: Text(preset.name, style: const TextStyle(fontSize: 11)),
                selected:
                    _selectedEnsemblePresetId == preset.id &&
                    _selectedCustomInstruments.isEmpty,
                onSelected: (_) => setState(() {
                  _selectedEnsemblePresetId = preset.id;
                  _selectedCustomInstruments.clear();
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          "Biblioteca de Instrumentos (${_selectedCustomInstruments.length} seleccionados)",
          style: TextStyle(
            color: palette.textMutedColor,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                key: const Key('instrument_family_all'),
                label: const Text('Todos', style: TextStyle(fontSize: 10)),
                selected: _selectedInstrumentFamilyFilter == null,
                visualDensity: VisualDensity.compact,
                onSelected: (_) =>
                    setState(() => _selectedInstrumentFamilyFilter = null),
              ),
              for (final family in InstrumentFamily.values) ...[
                const SizedBox(width: 4),
                ChoiceChip(
                  key: Key('instrument_family_${family.name}'),
                  label: Text(
                    family.displayName,
                    style: const TextStyle(fontSize: 10),
                  ),
                  selected: _selectedInstrumentFamilyFilter == family,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      setState(() => _selectedInstrumentFamilyFilter = family),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final inst
                    in InstrumentProfileEntity.standardInstruments.where(
                      (i) =>
                          _selectedInstrumentFamilyFilter == null ||
                          i.family == _selectedInstrumentFamilyFilter,
                    ))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      key: Key('custom_instrument_${inst.id}'),
                      label: Text(
                        '${inst.name} (${inst.clef.symbol})',
                        style: const TextStyle(fontSize: 10),
                      ),
                      selected: _selectedCustomInstruments.any(
                        (s) => s.id == inst.id,
                      ),
                      visualDensity: VisualDensity.compact,
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            if (!_selectedCustomInstruments.any(
                              (s) => s.id == inst.id,
                            )) {
                              _selectedCustomInstruments.add(inst);
                            }
                            _selectedEnsemblePresetId = null;
                          } else {
                            _selectedCustomInstruments.removeWhere(
                              (s) => s.id == inst.id,
                            );
                          }
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Opciones de descomposición de capas (Stems)
        Text(
          "Capas a Generar en la Descomposición",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildLayerFilterChip(
              "Voz / Lead",
              _includeLead,
              (v) => setState(() => _includeLead = v),
              palette,
            ),
            _buildLayerFilterChip(
              "Armonía / Piano",
              _includePiano,
              (v) => setState(() => _includePiano = v),
              palette,
            ),
            _buildLayerFilterChip(
              "Bajo / Cello",
              _includeBass,
              (v) => setState(() => _includeBass = v),
              palette,
            ),
            _buildLayerFilterChip(
              "Ritmo / Batería",
              _includeRhythm,
              (v) => setState(() => _includeRhythm = v),
              palette,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (_includeLead)
              ActionChip(
                key: const Key('decomposer_audition_lead_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Lead ($totalNotes notas)",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('lead', parsedPreview),
              ),
            if (_includePiano)
              ActionChip(
                key: const Key('decomposer_audition_harmony_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Armonía",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('harmony', parsedPreview),
              ),
            if (_includeBass)
              ActionChip(
                key: const Key('decomposer_audition_bass_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Bajo",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('bass', parsedPreview),
              ),
            if (_includeRhythm)
              ActionChip(
                key: const Key('decomposer_audition_rhythm_btn'),
                avatar: StudioIcon(
                  StudioIconId.audioVolumeOn,
                  tintCustomAsset: true,
                  size: 13,
                  color: palette.primaryAccent,
                ),
                label: Text(
                  "Escuchar Ritmo",
                  style: TextStyle(fontSize: 10, color: palette.textColor),
                ),
                backgroundColor: palette.scaffoldBackground,
                side: BorderSide(color: palette.surfaceBorderColor),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _auditionStemPreview('rhythm', parsedPreview),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Tarjeta de Previsualización en Vivo
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.primaryAccent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: palette.primaryAccent.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatMetric("Compases", "${parsedPreview.length}", palette),
              _buildStatMetric("Notas Melódicas", "$totalNotes", palette),
              _buildStatMetric(
                "Capas Activas",
                "${[_includeLead, _includePiano, _includeBass, _includeRhythm].where((b) => b).length}",
                palette,
              ),
              _buildStatMetric(
                "Ticks/Compás",
                "${_timeSignature.totalTicks}",
                palette,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
