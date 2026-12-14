part of 'song_decomposer_modal.dart';

mixin _SongDecomposerTemplates
    on _SongDecomposerStateBase, _SongDecomposerControls {
  StudioDragPayload _buildTemplatePayload(SongDecompositionTemplate tpl) {
    final normalizedId = tpl.title.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '_',
    );
    return StudioDragPayload(
      id: 'template_$normalizedId',
      kind: StudioDragPayloadKind.alexandriaSong,
      title: tpl.title,
      subtitle:
          '${tpl.composer} • ${tpl.bpm} BPM • ${tpl.timeSignature.numerator}/${tpl.timeSignature.denominator}',
      extension: 'tunner.seq',
      bpm: tpl.bpm > 0 ? tpl.bpm.toDouble() : null,
      metadata: <String, Object?>{
        'source': 'song_decomposer_templates',
        'composer': tpl.composer,
        'bpm': tpl.bpm,
      },
    );
  }

  StudioDragPayload _resolveTemplateDragPayload(
    SongDecompositionTemplate tpl,
    List<SongDecompositionTemplate> templates,
  ) {
    if (_selectedTemplateTitles.contains(tpl.title) &&
        _selectedTemplateTitles.length > 1) {
      final batchItems = templates
          .where((item) => _selectedTemplateTitles.contains(item.title))
          .map(_buildTemplatePayload)
          .toList(growable: false);
      if (batchItems.length > 1) {
        return StudioDragPayload.batch(
          id: 'song_templates_batch_${batchItems.length}',
          items: batchItems,
          title: '${batchItems.length} obras seleccionadas',
          subtitle: 'Plantillas de Alejandría',
        );
      }
    }
    return _buildTemplatePayload(tpl);
  }

  StudioDragPayload _buildPrerecordedPayload(SongPackage pkg) {
    return StudioDragPayload(
      id: pkg.id,
      kind: StudioDragPayloadKind.scoreFile,
      title: pkg.title,
      subtitle: '${pkg.defaultBpm} BPM • ${pkg.initialTimeSignature}',
      filePath: '/library/${pkg.id}.musicxml',
      extension: 'musicxml',
      bpm: pkg.defaultBpm > 0 ? pkg.defaultBpm.toDouble() : null,
      metadata: <String, Object?>{
        'source': 'prerecorded_rhythm_bass',
        'packageId': pkg.id,
        'bpm': pkg.defaultBpm,
      },
    );
  }

  StudioDragPayload _resolvePrerecordedDragPayload(
    SongPackage pkg,
    List<SongPackage> packages,
  ) {
    if (_selectedPrerecordedIds.contains(pkg.id) &&
        _selectedPrerecordedIds.length > 1) {
      final batchItems = packages
          .where((item) => _selectedPrerecordedIds.contains(item.id))
          .map(_buildPrerecordedPayload)
          .toList(growable: false);
      if (batchItems.length > 1) {
        return StudioDragPayload.batch(
          id: 'prerecorded_batch_${batchItems.length}',
          items: batchItems,
          title: '${batchItems.length} partituras seleccionadas',
          subtitle: 'Beats de Bajo y Ritmos',
        );
      }
    }
    return _buildPrerecordedPayload(pkg);
  }

  Widget _buildTemplatesTab(TunnerThemePalette palette, bool isDark) {
    final templates = SongDecomposerService.getDecompositionTemplates();
    final prerecorded = SongDecomposerService.getPrerecordedRhythmBassLibrary();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Selecciona una obra curada para cargarla instantáneamente con todas sus capas:",
          style: TextStyle(color: palette.textMutedColor, fontSize: 12),
        ),
        const SizedBox(height: 12),
        ...templates.map((tpl) {
          final isSelected = _selectedTemplateTitles.contains(tpl.title);
          final dragPayload = _resolveTemplateDragPayload(tpl, templates);
          return StudioDraggableCard(
            key: ValueKey<String>('template_draggable_${tpl.title}'),
            payload: dragPayload,
            child: Card(
              margin: const EdgeInsets.only(bottom: 10),
              color: palette.scaffoldBackground,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isSelected
                      ? palette.primaryAccent
                      : palette.surfaceBorderColor,
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              elevation: 0,
              child: InkWell(
                onTap: () => _applyTemplate(tpl),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        key: ValueKey<String>(
                          'template_select_toggle_${tpl.title}',
                        ),
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedTemplateTitles.remove(tpl.title);
                            } else {
                              _selectedTemplateTitles.add(tpl.title);
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: 20,
                          height: 20,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? palette.primaryAccent
                                : palette.cardBackground,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isSelected
                                  ? palette.primaryAccent
                                  : palette.surfaceBorderColor,
                            ),
                          ),
                          child: isSelected
                              ? StudioIcon(
                                  StudioIconId.uiCloseConfirm,
                                  size: 13,
                                  color: isDark ? Colors.black : Colors.white,
                                  tintCustomAsset: true,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: palette.primaryAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: StudioIcon(
                          StudioIconId.fileMusicXmlMidi,
                          tintCustomAsset: true,
                          color: palette.primaryAccent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tpl.title,
                              style: TextStyle(
                                color: palette.textColor,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              "${tpl.composer} • ${tpl.bpm} BPM • ${tpl.timeSignature.numerator}/${tpl.timeSignature.denominator}",
                              style: TextStyle(
                                color: palette.textMutedColor,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => _applyTemplate(tpl),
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
                        child: const Text(
                          "Cargar",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        Text(
          "Partituras Pregrabadas (Beats de Bajo y Ritmos)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        ...prerecorded.map((pkg) {
          final isSelected = _selectedPrerecordedIds.contains(pkg.id);
          final dragPayload = _resolvePrerecordedDragPayload(pkg, prerecorded);
          return StudioDraggableCard(
            key: ValueKey<String>('prerecorded_draggable_${pkg.id}'),
            payload: dragPayload,
            child: Card(
              margin: const EdgeInsets.only(bottom: 10),
              color: palette.scaffoldBackground,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isSelected
                      ? palette.primaryAccent
                      : palette.primaryAccent.withValues(alpha: 0.35),
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    InkWell(
                      key: ValueKey<String>(
                        'prerecorded_select_toggle_${pkg.id}',
                      ),
                      onTap: () {
                        setState(() {
                          if (isSelected) {
                            _selectedPrerecordedIds.remove(pkg.id);
                          } else {
                            _selectedPrerecordedIds.add(pkg.id);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? palette.primaryAccent
                              : palette.cardBackground,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isSelected
                                ? palette.primaryAccent
                                : palette.surfaceBorderColor,
                          ),
                        ),
                        child: isSelected
                            ? StudioIcon(
                                StudioIconId.uiCloseConfirm,
                                size: 13,
                                color: isDark ? Colors.black : Colors.white,
                                tintCustomAsset: true,
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.primaryAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: StudioIcon(
                        StudioIconId.moduleSpectrogram,
                        color: palette.primaryAccent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pkg.title,
                            style: TextStyle(
                              color: palette.textColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            "${pkg.defaultBpm} BPM • ${pkg.initialTimeSignature} • Bajo en Clave de Fa + Grand Staff",
                            style: TextStyle(
                              color: palette.textMutedColor,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      key: Key('prerecorded_load_${pkg.id}'),
                      onPressed: () {
                        widget.viewModel.addSongPackage(pkg);
                        widget.viewModel.loadSongPackage(pkg);
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primaryAccent,
                        foregroundColor: isDark ? Colors.black : Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        "Usar Beat",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        Text(
          "Catálogo Alejandría (Arrastrable y Selección en Lote)",
          style: TextStyle(
            color: palette.textColor,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        AlexandriaSongCatalogList(
          presets: AlexandriaLibraryCatalog.presets,
          onSelectPreset: (preset) {
            setState(() {
              _titleController.text = preset.title;
              _composerController.text = 'Alejandría • ${preset.genre}';
              _bpm = preset.bpm.round().clamp(40, 220);
              _selectedTab = 0;
            });
          },
        ),
      ],
    );
  }
}
