import 'dart:async';
import 'package:flutter/material.dart';
import '../../../tuner_viewmodel.dart';
import '../../../ear_training/presentation/blind_ear_trainer_modal.dart';
import '../../../chord_analyzer/presentation/chord_analyzer_modal.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../acoustic_lab/presentation/harmonic_spectrogram_modal.dart';
import '../../../drone/presentation/harmonic_drone_modal.dart';
import '../../../song_library/presentation/studio_assets_modals.dart';
import '../../../media_vault/presentation/media_vault_workspace_modal.dart';
import '../controllers/main_shell_context.dart';
import '../controllers/main_shell_snapshots.dart';
import '../controllers/main_shell_file_actions.dart';
import 'main_shell_inspector.dart';

class MainShellNavigationTree {
  final MainShellContext ctx;
  final MainShellFileActions fileActions;
  final MainShellInspector inspector;

  const MainShellNavigationTree(this.ctx, this.fileActions, this.inspector);

  List<StudioTreeSection> buildNavigationSections({
    required TunerViewModel viewModel,
    required TunnerThemePalette palette,
    required double referencePitch,
    required int bpm,
    required bool isRecording,
    required NavigationSectionListsSnapshot navLists,
  }) {
    return [
      // SECCIÓN 1: DOCUMENTOS DEL PROYECTO (100% PURO PARA ASSETS DEL USUARIO)
      StudioTreeSection(
        title: 'Documentos del Proyecto',
        folders: [
          // 1. Partituras del Proyecto
          StudioTreeFolder(
            id: 'folder_scores',
            title: 'Partituras & Notación (${navLists.workspaceScores.length})',
            accentColor: palette.primaryAccent,
            headerAction: IconButton(
              icon: Icon(Icons.add, size: 13, color: palette.primaryAccent),
              tooltip: 'Crear nueva partitura',
              splashRadius: 10,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              onPressed: () => StudioAssetsModals.showNewScoreDialog(
                context: ctx.context,
                viewModel: viewModel,
                onNavigateToTab: fileActions.navigateToTab,
              ),
            ),
            items: navLists.workspaceScores
                .map(
                  (score) => StudioTreeItem(
                    id: score.id,
                    title: score.title,
                    icon: Icons.article_outlined,
                    timestamp: '${score.defaultBpm} BPM',
                    onSelect: () {
                      viewModel.loadSongPackage(score);
                      fileActions.navigateToTab(4);
                    },
                  ),
                )
                .toList(),
            emptyActions: [
              StudioTreeItem(
                id: 'act_new_score',
                title: '[+] Nueva Partitura en Blanco...',
                icon: Icons.note_add_outlined,
                onSelect: () => StudioAssetsModals.showNewScoreDialog(
                  context: ctx.context,
                  viewModel: viewModel,
                  onNavigateToTab: fileActions.navigateToTab,
                ),
              ),
              StudioTreeItem(
                id: 'act_imp_score',
                title: '[⬇] Importar MusicXML / Archivo...',
                icon: Icons.file_download_outlined,
                onSelect: () => StudioAssetsModals.showImportScoreDialog(
                  context: ctx.context,
                  viewModel: viewModel,
                  onNavigateToTab: fileActions.navigateToTab,
                ),
              ),
            ],
          ),

          // 2. Tomas de Grabación WAV (Solo audios y tomas grabadas)
          StudioTreeFolder(
            id: 'folder_studio',
            title: 'Tomas de Audio & WAV (${navLists.recordingHistory.length})',
            accentColor: Colors.redAccent,
            headerAction: IconButton(
              icon: const Icon(
                Icons.fiber_manual_record,
                size: 12,
                color: Colors.redAccent,
              ),
              tooltip: isRecording ? 'Detener toma' : 'Iniciar nueva toma',
              splashRadius: 10,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              onPressed: () {
                if (viewModel.isRecording) {
                  unawaited(viewModel.stopPracticeRecording());
                } else {
                  unawaited(viewModel.startPracticeRecording());
                }
              },
            ),
            items: navLists.recordingHistory
                .map(
                  (rec) => StudioTreeItem(
                    id: rec.id,
                    title: rec.songTitle,
                    icon: Icons.audio_file_outlined,
                    timestamp: '${rec.duration.inSeconds}s',
                    onSelect: () {
                      fileActions.navigateToTab(5);
                      unawaited(
                        ctx.djConsoleViewModel.loadDeckTrack(
                          deckId: 'A',
                          filePath: rec.filePath,
                          title: rec.songTitle,
                          bpm: rec.bpm.toDouble(),
                        ),
                      );
                      ScaffoldMessenger.of(ctx.context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Toma cargada en Deck A de la Consola DJ: ${rec.songTitle}',
                          ),
                          backgroundColor: StudioThemeScope.of(
                            ctx.context,
                          ).elevatedSurface,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                )
                .toList(),
            emptyActions: [
              StudioTreeItem(
                id: 'act_new_rec',
                title: isRecording
                    ? 'Detener Grabación WAV'
                    : '[+] Iniciar Nueva Toma WAV...',
                icon: Icons.fiber_manual_record_outlined,
                badge: isRecording ? 'REC' : null,
                badgeColor: Colors.redAccent,
                onSelect: () {
                  if (viewModel.isRecording) {
                    unawaited(viewModel.stopPracticeRecording());
                  } else {
                    unawaited(viewModel.startPracticeRecording());
                  }
                },
              ),
            ],
          ),

          // 3. Presets de Afinación Personalizados
          StudioTreeFolder(
            id: 'folder_tunings',
            title:
                'Presets de Afinación (${navLists.customTuningPresets.length})',
            accentColor: palette.secondaryAccent,
            headerAction: IconButton(
              icon: Icon(Icons.add, size: 13, color: palette.secondaryAccent),
              tooltip: 'Guardar preset',
              splashRadius: 10,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              onPressed: () => StudioAssetsModals.showNewTuningPresetDialog(
                context: ctx.context,
                viewModel: viewModel,
              ),
            ),
            items: navLists.customTuningPresets
                .map(
                  (preset) => StudioTreeItem(
                    id: preset.id,
                    title: preset.name,
                    icon: Icons.bookmark_outline_rounded,
                    timestamp: '${preset.referencePitchHz.toInt()} Hz',
                    onSelect: () {
                      viewModel.applyTuningPreset(preset);
                      fileActions.navigateToTab(1);
                    },
                  ),
                )
                .toList(),
            emptyActions: [
              StudioTreeItem(
                id: 'act_new_preset',
                title: '[+] Guardar Calibración A4 Actual...',
                icon: Icons.bookmark_add_outlined,
                onSelect: () => StudioAssetsModals.showNewTuningPresetDialog(
                  context: ctx.context,
                  viewModel: viewModel,
                ),
              ),
            ],
          ),
        ],
      ),

      // SECCIÓN 2: SUITE DE HERRAMIENTAS (CLASIFICADAS POR DISCIPLINA TÉCNICA)
      StudioTreeSection(
        title: 'Suite de Herramientas',
        folders: [
          // 1. Afinación & Entonación
          StudioTreeFolder(
            id: 'folder_tuning_tools',
            title: 'Afinación & Entonación',
            accentColor: Colors.blueAccent,
            items: [
              StudioTreeItem(
                id: 'item_tuner',
                title: 'Afinador Estroboscópico Pro',
                icon: Icons.tune_rounded,
                timestamp: '${referencePitch.toInt()} Hz',
                statusDotColor: Colors.blueAccent,
                hasDragHandle: ctx.currentIndex == 1,
                onSelect: () => fileActions.navigateToTab(1),
              ),
              StudioTreeItem(
                id: 'item_drone',
                title: 'Dron Armónico & Temperamentos',
                icon: Icons.volume_up_outlined,
                timestamp: 'Tono puro',
                onSelect: () => HarmonicDroneModal.show(ctx.context, viewModel),
              ),
              StudioTreeItem(
                id: 'item_home',
                title: 'Dashboard de Rendimiento',
                icon: Icons.dashboard_outlined,
                timestamp: 'DSP Ready',
                hasDragHandle: ctx.currentIndex == 0,
                onSelect: () => fileActions.navigateToTab(0),
              ),
            ],
          ),

          // 2. Análisis Acústico & Laboratorio
          StudioTreeFolder(
            id: 'folder_acoustics',
            title: 'Análisis Acústico & Laboratorio',
            accentColor: Colors.amberAccent,
            items: [
              StudioTreeItem(
                id: 'item_spectrogram',
                title: 'Espectrograma FFT en Vivo',
                icon: Icons.analytics_outlined,
                timestamp: '4096 bins',
                onSelect: () => HarmonicSpectrogramModal.show(ctx.context),
              ),
              StudioTreeItem(
                id: 'item_chords',
                title: 'Analizador Polifónico de Acordes',
                icon: Icons.stacked_bar_chart_rounded,
                timestamp: 'Shift+C',
                onSelect: () => ChordAnalyzerModal.show(ctx.context, viewModel),
              ),
            ],
          ),

          // 3. Pedagogía & Conservatorio
          StudioTreeFolder(
            id: 'folder_conservatory',
            title: 'Pedagogía & Conservatorio',
            accentColor: Colors.tealAccent,
            items: [
              StudioTreeItem(
                id: 'item_learning',
                title: 'Tutor de Compás y Rushing',
                icon: Icons.school_outlined,
                timestamp: '${bpm.round()} BPM',
                hasDragHandle: ctx.currentIndex == 2,
                onSelect: () => fileActions.navigateToTab(2),
              ),
              StudioTreeItem(
                id: 'item_ear',
                title: 'Entrenador Auditivo a Ciegas',
                icon: Icons.hearing_outlined,
                timestamp: 'Shift+E',
                onSelect: () =>
                    BlindEarTrainerModal.show(ctx.context, viewModel),
              ),
              StudioTreeItem(
                id: 'tool_harmonic_tutor',
                title: 'Tutor Armónico (Entonación Justa)',
                icon: Icons.graphic_eq_rounded,
                timestamp: 'Just Intonation',
                onSelect: () => inspector.openHarmonicTutor(viewModel),
              ),
            ],
          ),

          // 4. Producción & Enrutamiento
          StudioTreeFolder(
            id: 'folder_production',
            title: 'Producción & Enrutamiento',
            accentColor: Colors.purpleAccent,
            items: [
              StudioTreeItem(
                id: 'item_rack',
                title: 'Rack Modular de Pedales DSP',
                icon: Icons.view_agenda_outlined,
                timestamp: 'DSP Rack',
                statusDotColor: Colors.purpleAccent,
                hasDragHandle: ctx.currentIndex == 3,
                onSelect: () => fileActions.navigateToTab(3),
              ),
              StudioTreeItem(
                id: 'item_dj',
                title: 'Consola DJ Pro Studio',
                icon: Icons.album_rounded,
                timestamp: 'Club Mixer',
                statusDotColor: Colors.cyanAccent,
                hasDragHandle: ctx.currentIndex == 5,
                onSelect: () => fileActions.navigateToTab(5),
              ),
              StudioTreeItem(
                id: 'tool_media_vault',
                title: 'Bóveda Multimedia & Timeline',
                icon: Icons.video_library_rounded,
                timestamp: 'DAW Vault',
                onSelect: () => MediaVaultWorkspaceModal.show(
                  ctx.context,
                  viewModel: ctx.mediaVaultViewModel,
                ),
              ),
            ],
          ),
        ],
      ),
    ];
  }
}
