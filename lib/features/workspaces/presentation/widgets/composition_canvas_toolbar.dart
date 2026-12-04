import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../song_library/domain/song_package_entity.dart';
import '../polyphonic_synth_modal.dart';
import '../../../score_editor/presentation/score_editor_modal.dart';
import '../../../song_library/presentation/song_decomposer_modal.dart';
import '../../../audio_synthesizer/presentation/audio_midi_export_modal.dart';
import '../controllers/composition_workspace_controller.dart';

class CompositionCanvasToolbar {
  final CompositionWorkspaceController ctrl;

  const CompositionCanvasToolbar(this.ctrl);

  Widget buildDirectCanvasEditToolbar(
    BuildContext context,
    StudioDesignTokens tokens,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 3.0),
      child: Container(
        key: const Key('direct_canvas_edit_toolbar'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: tokens.panelBackground,
          borderRadius: BorderRadius.circular(tokens.radiusMedium),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // 1. Modo de Herramienta (Escribir / Seleccionar / Borrar)
            buildToolChip(
              key: const Key('score_tool_write_btn'),
              tokens: tokens,
              icon: StudioIconId.moduleScoreEditor,
              label: 'Escribir',
              isSelected: ctrl.editMode == ScoreCanvasEditMode.write,
              onTap: () => ctrl.updateState(
                () => ctrl.editMode = ScoreCanvasEditMode.write,
              ),
            ),
            buildToolChip(
              key: const Key('score_tool_select_btn'),
              tokens: tokens,
              icon: StudioIconId.uiSearch,
              label: 'Seleccionar',
              isSelected: ctrl.editMode == ScoreCanvasEditMode.select,
              onTap: () => ctrl.updateState(
                () => ctrl.editMode = ScoreCanvasEditMode.select,
              ),
            ),
            buildToolChip(
              key: const Key('score_tool_erase_btn'),
              tokens: tokens,
              icon: StudioIconId.uiCloseConfirm,
              label: 'Borrador',
              isSelected: ctrl.editMode == ScoreCanvasEditMode.erase,
              activeColor: tokens.accentDanger,
              onTap: () => ctrl.updateState(
                () => ctrl.editMode = ScoreCanvasEditMode.erase,
              ),
            ),
            buildToolbarDivider(tokens),

            // 2. Figuras Musicales (1/1, 1/2, 1/4, 1/8, 1/16, Silencio)
            buildDurationChip(tokens, 16, '1/1 Redonda'),
            buildDurationChip(tokens, 8, '1/2 Blanca'),
            buildDurationChip(tokens, 4, '1/4 Negra'),
            buildDurationChip(tokens, 2, '1/8 Corchea'),
            buildDurationChip(tokens, 1, '1/16 Semic.'),
            buildToolChip(
              key: const Key('score_tool_rest_toggle'),
              tokens: tokens,
              icon: StudioIconId.transportPause,
              label: 'Silencio',
              isSelected: ctrl.isRestMode,
              onTap: () => ctrl.updateState(() {
                ctrl.isRestMode = !ctrl.isRestMode;
                ctrl.editMode = ScoreCanvasEditMode.write;
              }),
            ),
            buildToolbarDivider(tokens),

            // 3. Alteraciones (Natural, Sostenido #, Bemol b)
            buildAccidentalChip(tokens, '', '♮'),
            buildAccidentalChip(tokens, '#', '♯'),
            buildAccidentalChip(tokens, 'b', '♭'),
            buildToolbarDivider(tokens),

            // 4. Deshacer / Rehacer / Compases
            IconButton(
              key: const Key('score_canvas_undo_btn'),
              tooltip: 'Deshacer cambio en partitura',
              icon: StudioIcon(
                StudioIconId.transportRewind,
                size: 15,
                color: ctrl.viewModel.canUndoScoreEdit
                    ? tokens.textPrimary
                    : tokens.textMuted,
                tintCustomAsset: true,
              ),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(4),
                minimumSize: const Size(24, 24),
              ),
              onPressed: ctrl.viewModel.canUndoScoreEdit
                  ? ctrl.viewModel.undoScoreEdit
                  : null,
            ),
            IconButton(
              key: const Key('score_canvas_redo_btn'),
              tooltip: 'Rehacer cambio en partitura',
              icon: StudioIcon(
                StudioIconId.transportForward,
                size: 15,
                color: ctrl.viewModel.canRedoScoreEdit
                    ? tokens.textPrimary
                    : tokens.textMuted,
                tintCustomAsset: true,
              ),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(4),
                minimumSize: const Size(24, 24),
              ),
              onPressed: ctrl.viewModel.canRedoScoreEdit
                  ? ctrl.viewModel.redoScoreEdit
                  : null,
            ),
            buildToolChip(
              key: const Key('score_add_measure_btn'),
              tokens: tokens,
              icon: StudioIconId.uiAddRemove,
              label: '+ Compás',
              isSelected: false,
              onTap: () {
                ctrl.viewModel.addScoreMeasure();
                ctrl.viewModel.selectMeasure(ctrl.viewModel.totalMeasures - 1);
              },
            ),
            if (ctrl.viewModel.totalMeasures > 1)
              buildToolChip(
                key: const Key('score_remove_measure_btn'),
                tokens: tokens,
                icon: StudioIconId.uiAddRemove,
                label: '- Compás',
                isSelected: false,
                onTap: () => ctrl.viewModel.removeScoreMeasure(
                  ctrl.viewModel.currentMeasureIndex,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget buildToolbarDivider(StudioDesignTokens tokens) {
    return Container(
      height: 18,
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: tokens.borderHairline,
    );
  }

  Widget buildToolChip({
    Key? key,
    required StudioDesignTokens tokens,
    required StudioIconId icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    Color? activeColor,
  }) {
    final effectiveColor = activeColor ?? tokens.accentPrimary;
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? effectiveColor.withValues(alpha: 0.22)
              : tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: isSelected ? effectiveColor : tokens.borderHairline,
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StudioIcon(
              icon,
              size: 13,
              color: isSelected ? effectiveColor : tokens.textSecondary,
              tintCustomAsset: true,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? tokens.textPrimary : tokens.textSecondary,
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildDurationChip(StudioDesignTokens tokens, int ticks, String label) {
    final isSelected = !ctrl.isRestMode && ctrl.selectedDurationTicks == ticks;
    return InkWell(
      key: Key('score_duration_chip_$ticks'),
      onTap: () => ctrl.updateState(() {
        ctrl.selectedDurationTicks = ticks;
        ctrl.isRestMode = false;
        ctrl.editMode = ScoreCanvasEditMode.write;
      }),
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? tokens.accentPrimary.withValues(alpha: 0.22)
              : tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: isSelected ? tokens.accentPrimary : tokens.borderHairline,
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? tokens.textPrimary : tokens.textSecondary,
            fontSize: 10.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget buildAccidentalChip(
    StudioDesignTokens tokens,
    String accidental,
    String label,
  ) {
    final isSelected =
        !ctrl.isRestMode && ctrl.selectedAccidental == accidental;
    return InkWell(
      key: Key(
        'score_accidental_chip_${accidental.isEmpty ? "nat" : accidental}',
      ),
      onTap: () => ctrl.updateState(() {
        ctrl.selectedAccidental = accidental;
        ctrl.isRestMode = false;
        ctrl.editMode = ScoreCanvasEditMode.write;
      }),
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? tokens.accentSecondary.withValues(alpha: 0.22)
              : tokens.elevatedSurface,
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: isSelected ? tokens.accentSecondary : tokens.borderHairline,
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? tokens.textPrimary : tokens.textSecondary,
            fontSize: 10.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  void openSongPickerSheet(BuildContext context, StudioDesignTokens tokens) {
    final List<SongPackage> allSongs = [];
    final Set<String> seenIds = {};
    for (final pkg in [
      ...ctrl.viewModel.workspaceScores,
      ...ctrl.viewModel.curatedLibrary,
    ]) {
      if (seenIds.add(pkg.id)) {
        allSongs.add(pkg);
      }
    }

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: tokens.panelBackground,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) {
          final maxHeight = MediaQuery.of(sheetContext).size.height * 0.78;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: tokens.borderHairline,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              StudioIcon(
                                StudioIconId.moduleScoreSheet,
                                color: tokens.accentPrimary,
                                size: 20,
                                tintCustomAsset: true,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Repertorio & Obras del Proyecto',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar selector de obras',
                          icon: StudioIcon(
                            StudioIconId.uiCloseConfirm,
                            size: 18,
                            color: tokens.textMuted,
                            tintCustomAsset: true,
                          ),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      key: const Key('song_picker_import_from_disk_btn'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        ctrl.onOpenLibraryModal();
                      },
                      borderRadius: BorderRadius.circular(tokens.radiusMedium),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(
                            tokens.radiusMedium,
                          ),
                          border: Border.all(
                            color: tokens.accentPrimary.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          children: [
                            StudioIcon(
                              StudioIconId.fileOpen,
                              color: tokens.accentPrimary,
                              size: 18,
                              tintCustomAsset: true,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Importar Audio (MP3/WAV) o Partitura del Computador...',
                                style: TextStyle(
                                  color: tokens.accentPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            StudioIcon(
                              StudioIconId.transportForward,
                              size: 13,
                              color: tokens.accentPrimary,
                              tintCustomAsset: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Obras disponibles (${allSongs.length})',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: allSongs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final pkg = allSongs[index];
                          final isSelected =
                              pkg.id == ctrl.viewModel.activePackage.id;
                          return InkWell(
                            key: Key('song_picker_item_${pkg.id}'),
                            onTap: () {
                              ctrl.viewModel.loadSongPackage(pkg);
                              Navigator.of(sheetContext).pop();
                            },
                            borderRadius: BorderRadius.circular(
                              tokens.radiusMedium,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? tokens.accentPrimary.withValues(
                                        alpha: 0.14,
                                      )
                                    : tokens.elevatedSurface,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusMedium,
                                ),
                                border: Border.all(
                                  color: isSelected
                                      ? tokens.accentPrimary
                                      : tokens.borderHairline,
                                  width: isSelected ? 1.2 : 0.8,
                                ),
                              ),
                              child: Row(
                                children: [
                                  StudioIcon(
                                    isSelected
                                        ? StudioIconId.uiLock
                                        : StudioIconId.fileMusicXmlMidi,
                                    size: 18,
                                    color: isSelected
                                        ? tokens.accentPrimary
                                        : tokens.textSecondary,
                                    tintCustomAsset: true,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          pkg.title,
                                          style: TextStyle(
                                            color: tokens.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${pkg.composer} • ${pkg.defaultBpm} BPM • ${pkg.totalMeasures} compases • ${pkg.tracks.length} pistas',
                                          style: TextStyle(
                                            color: tokens.textMuted,
                                            fontSize: 11,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget buildCompositionExportBar(
    BuildContext context,
    StudioDesignTokens tokens,
  ) {
    return // Barra de Herramientas de Composición y Exportación
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ActionChip(
              key: const Key('poly_synth_settings_btn'),
              avatar: StudioIcon(
                StudioIconId.modulePianoRoll,
                size: 15,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              label: Text(
                'Sintetizador: ${ctrl.viewModel.polyphonicVoicePool.waveform.name.toUpperCase()}',
              ),
              backgroundColor: tokens.panelBackground,
              labelStyle: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              side: BorderSide(color: tokens.borderHairline),
              onPressed: () => PolyphonicSynthModal.show(
                context,
                ctrl.viewModel,
                ctrl.palette,
              ),
            ),
            const SizedBox(width: 8),
            ActionChip(
              avatar: StudioIcon(
                StudioIconId.moduleScoreEditor,
                size: 15,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              label: const Text('Editor de Partituras'),
              backgroundColor: tokens.panelBackground,
              labelStyle: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              side: BorderSide(color: tokens.borderHairline),
              onPressed: () => ScoreEditorModal.show(context),
            ),
            const SizedBox(width: 8),
            ActionChip(
              avatar: StudioIcon(
                StudioIconId.fileWavAudio,
                size: 15,
                color: tokens.accentSecondary,
                tintCustomAsset: true,
              ),
              label: const Text('Descomponer Audio'),
              backgroundColor: tokens.panelBackground,
              labelStyle: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              side: BorderSide(color: tokens.borderHairline),
              onPressed: () =>
                  SongDecomposerModal.show(context, ctrl.viewModel),
            ),
            const SizedBox(width: 8),
            ActionChip(
              avatar: StudioIcon(
                StudioIconId.moduleSpectrogram,
                size: 15,
                color: tokens.textPrimary,
                tintCustomAsset: true,
              ),
              label: const Text('Mezclador Stems'),
              backgroundColor: tokens.panelBackground,
              labelStyle: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              side: BorderSide(color: tokens.borderHairline),
              onPressed: ctrl.onOpenMixerModal,
            ),
            const SizedBox(width: 8),
            ActionChip(
              key: const Key('export_stems_midi_btn'),
              avatar: StudioIcon(
                StudioIconId.fileMusicXmlMidi,
                size: 15,
                color: tokens.accentSecondary,
                tintCustomAsset: true,
              ),
              label: const Text('Exportar Stems & MIDI'),
              backgroundColor: tokens.panelBackground,
              labelStyle: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              side: BorderSide(color: tokens.borderHairline),
              onPressed: () =>
                  AudioMidiExportModal.show(context, ctrl.viewModel),
            ),
            const SizedBox(width: 8),
            ActionChip(
              key: const Key('btn_send_score_to_patchbay_channel_a'),
              avatar: StudioIcon(
                StudioIconId.modulePatchbay,
                size: 15,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              label: const Text('Enviar a Patchbay (CH A)'),
              backgroundColor: tokens.panelBackground,
              labelStyle: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              side: BorderSide(color: tokens.borderHairline),
              onPressed: () => ctrl.sendActiveScoreToPatchbayChannelA(context),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: StudioIcon(
                StudioIconId.audioVolumeOn,
                color: ctrl.viewModel.isScorePlaybackEnabled
                    ? tokens.accentPrimary
                    : tokens.textMuted,
                size: 18,
                tintCustomAsset: true,
              ),
              tooltip: ctrl.viewModel.isScorePlaybackEnabled
                  ? "Audio de Partitura Activado"
                  : "Audio de Partitura Desactivado (Minus One)",
              onPressed: ctrl.viewModel.toggleScorePlayback,
            ),
          ],
        ),
      ),
    );
  }
}
