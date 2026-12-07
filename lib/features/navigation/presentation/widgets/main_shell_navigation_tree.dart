import 'dart:async';
import 'package:flutter/material.dart';
import '../../../tuner_viewmodel.dart';
import '../../../ear_training/presentation/blind_ear_trainer_modal.dart';
import '../../../chord_analyzer/presentation/chord_analyzer_modal.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../../core/drag_drop/domain/studio_file_drag_payload_mapper.dart';
import '../../../../core/drag_drop/presentation/studio_draggable_card.dart';
import '../../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../../../../core/file_system/domain/studio_file_system_node.dart';
import '../../../acoustic_lab/presentation/harmonic_spectrogram_modal.dart';
import '../../../drone/presentation/harmonic_drone_modal.dart';
import '../../../song_library/presentation/studio_assets_modals.dart';
import '../../../media_vault/presentation/media_vault_workspace_modal.dart';
import '../controllers/main_shell_context.dart';
import '../controllers/main_shell_snapshots.dart';
import '../controllers/main_shell_file_actions.dart';
import 'main_shell_inspector.dart';

/// Callback opcional invocado cuando se suelta un recurso sobre una carpeta
/// del árbol de navegación principal.
typedef NavigationFolderDropCallback =
    Future<StudioDropExecutionResult> Function(
      String folderId,
      StudioDragPayload payload,
      StudioDropAction action,
      StudioDropModifier modifier,
    );

class MainShellNavigationTree {
  final MainShellContext ctx;
  final MainShellFileActions fileActions;
  final MainShellInspector inspector;
  final NavigationFolderDropCallback? onFolderDrop;

  const MainShellNavigationTree(
    this.ctx,
    this.fileActions,
    this.inspector, {
    this.onFolderDrop,
  });

  /// Convierte un nodo de archivo [StudioFileEntity] en un [StudioDragPayload]
  /// canónico preservando tipo, ruta, extensión y metadatos acústicos.
  static StudioDragPayload buildFileNodePayload(
    StudioFileEntity file, {
    double? bpm,
    double? referenceHz,
    String? toolId,
  }) {
    return StudioFileDragPayloadMapper.fromFileEntity(
      file,
      bpm: bpm,
      referenceHz: referenceHz,
      toolId: toolId,
    );
  }

  /// Construye un [StudioDragPayload] de tipo [StudioDragPayloadKind.rackTool]
  /// para herramientas de la Suite de Herramientas.
  static StudioDragPayload buildRackToolPayload({
    required String toolId,
    required String title,
    String? subtitle,
  }) {
    return StudioDragPayload(
      id: 'rack_tool_$toolId',
      kind: StudioDragPayloadKind.rackTool,
      title: title,
      subtitle: subtitle,
      toolId: toolId,
      metadata: <String, Object?>{
        'source': 'suite_herramientas',
        'toolId': toolId,
      },
    );
  }

  /// Envuelve un tile de archivo del explorador lateral con [StudioDraggableCard].
  Widget wrapExplorerFileTile(StudioFileEntity file, Widget child) {
    return StudioDraggableCard(
      key: ValueKey<String>('draggable_fs_file_${file.id}'),
      payload: buildFileNodePayload(file),
      child: child,
    );
  }

  /// Envuelve una carpeta del explorador lateral con [StudioDropZoneOverlay]
  /// para reorganizar archivos mediante Drag & Drop entre carpetas.
  Widget wrapExplorerFolderTile(StudioFolderEntity folder, Widget child) {
    return _wrapFolderDropZone(
      folderId: folder.id,
      folderTitle: folder.name,
      child: child,
    );
  }

  Widget _wrapFolderDropZone({
    required String folderId,
    required String folderTitle,
    required Widget child,
  }) {
    final descriptor = StudioDropTargetDescriptor(
      targetId: 'nav_tree_folder_$folderId',
      zone: StudioDropTargetZone.navigationTreeFolder,
      label: folderTitle,
      supportsBatch: true,
      metadata: <String, Object?>{'folderId': folderId},
    );

    return StudioDropZoneOverlay(
      key: ValueKey<String>('drop_zone_nav_folder_$folderId'),
      descriptor: descriptor,
      onDrop: (payload, action, modifier) async {
        if (onFolderDrop != null) {
          return onFolderDrop!(folderId, payload, action, modifier);
        }
        return _movePayloadIntoFolder(folderId, folderTitle, payload);
      },
      child: child,
    );
  }

  Future<StudioDropExecutionResult> _movePayloadIntoFolder(
    String targetFolderId,
    String folderTitle,
    StudioDragPayload payload,
  ) async {
    final items = payload.isBatch ? payload.batchItems : [payload];
    var movedCount = 0;

    for (final item in items) {
      final nodeId = item.metadata['nodeId']?.toString() ?? item.id;
      final existing = ctx.fileSystemService.rootFolder.findNode(nodeId);
      if (existing != null && nodeId != targetFolderId) {
        ctx.fileSystemService.moveNode(nodeId, targetFolderId);
        movedCount++;
      }
    }

    if (movedCount > 0) {
      return StudioDropExecutionResult.ok(
        movedCount == 1
            ? 'Movido "${payload.title}" a "$folderTitle".'
            : 'Movidos $movedCount elementos a "$folderTitle".',
        undoLabel: 'Deshacer movimiento',
      );
    }

    return StudioDropExecutionResult.ok(
      'Organizado "${payload.title}" en "$folderTitle".',
    );
  }

  StudioTreeNodeWrapper _draggableItemWrapper(
    String keySuffix,
    StudioDragPayload payload,
  ) {
    return (child) => StudioDraggableCard(
      key: ValueKey<String>('draggable_nav_item_$keySuffix'),
      payload: payload,
      child: child,
    );
  }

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
            folderWrapper: (child) => _wrapFolderDropZone(
              folderId: 'folder_scores',
              folderTitle: 'Partituras & Notación',
              child: child,
            ),
            headerAction: IconButton(
              icon: StudioIcon(
                StudioIconId.uiAddRemove,
                size: 13,
                color: palette.primaryAccent,
                tintCustomAsset: true,
              ),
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
                    studioIconId: StudioIconId.moduleScoreSheet,
                    timestamp: '${score.defaultBpm} BPM',
                    itemWrapper: _draggableItemWrapper(
                      score.id,
                      StudioDragPayload(
                        id: score.id,
                        kind: StudioDragPayloadKind.scoreFile,
                        title: score.title,
                        subtitle: '${score.defaultBpm} BPM',
                        filePath: '/scores/${score.id}.musicxml',
                        extension: 'musicxml',
                        bpm: score.defaultBpm > 0
                            ? score.defaultBpm.toDouble()
                            : null,
                        metadata: <String, Object?>{
                          'source': 'navigation_tree',
                          'scoreId': score.id,
                          'bpm': score.defaultBpm,
                          'songPackage': score,
                        },
                      ),
                    ),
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
                studioIconId: StudioIconId.fileNew,
                onSelect: () => StudioAssetsModals.showNewScoreDialog(
                  context: ctx.context,
                  viewModel: viewModel,
                  onNavigateToTab: fileActions.navigateToTab,
                ),
              ),
              StudioTreeItem(
                id: 'act_imp_score',
                title: '[⬇] Importar MusicXML / Archivo...',
                studioIconId: StudioIconId.fileOpen,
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
            folderWrapper: (child) => _wrapFolderDropZone(
              folderId: 'folder_studio',
              folderTitle: 'Tomas de Audio & WAV',
              child: child,
            ),
            headerAction: IconButton(
              icon: const StudioIcon(
                StudioIconId.transportRecord,
                size: 12,
                color: Colors.redAccent,
                tintCustomAsset: true,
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
                    studioIconId: StudioIconId.fileWavAudio,
                    timestamp: '${rec.duration.inSeconds}s',
                    itemWrapper: _draggableItemWrapper(
                      rec.id,
                      StudioDragPayload(
                        id: rec.id,
                        kind: StudioDragPayloadKind.audioFile,
                        title: rec.songTitle,
                        subtitle: '${rec.duration.inSeconds}s',
                        filePath: rec.filePath.isNotEmpty
                            ? rec.filePath
                            : '/recordings/${rec.id}.wav',
                        extension: 'wav',
                        bpm: rec.bpm > 0 ? rec.bpm.toDouble() : null,
                        metadata: <String, Object?>{
                          'source': 'navigation_tree',
                          'recordingId': rec.id,
                          'durationSeconds': rec.duration.inSeconds,
                          if (rec.bpm > 0) 'bpm': rec.bpm,
                        },
                      ),
                    ),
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
                studioIconId: StudioIconId.transportRecord,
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
            folderWrapper: (child) => _wrapFolderDropZone(
              folderId: 'folder_tunings',
              folderTitle: 'Presets de Afinación',
              child: child,
            ),
            headerAction: IconButton(
              icon: StudioIcon(
                StudioIconId.uiAddRemove,
                size: 13,
                color: palette.secondaryAccent,
                tintCustomAsset: true,
              ),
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
                    studioIconId: StudioIconId.filePreset,
                    timestamp: '${preset.referencePitchHz.toInt()} Hz',
                    itemWrapper: _draggableItemWrapper(
                      preset.id,
                      StudioDragPayload(
                        id: preset.id,
                        kind: StudioDragPayloadKind.tuningPreset,
                        title: preset.name,
                        subtitle: '${preset.referencePitchHz.toInt()} Hz',
                        filePath: '/tunings/${preset.id}.tpreset',
                        extension: 'tpreset',
                        referenceHz: preset.referencePitchHz > 0
                            ? preset.referencePitchHz
                            : null,
                        metadata: <String, Object?>{
                          'source': 'navigation_tree',
                          'presetId': preset.id,
                          'referenceHz': preset.referencePitchHz,
                        },
                      ),
                    ),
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
                studioIconId: StudioIconId.filePreset,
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
                studioIconId: StudioIconId.moduleTuner,
                timestamp: '${referencePitch.toInt()} Hz',
                statusDotColor: Colors.blueAccent,
                hasDragHandle: ctx.currentIndex == 1,
                itemWrapper: _draggableItemWrapper(
                  'item_tuner',
                  buildRackToolPayload(
                    toolId: 'item_tuner',
                    title: 'Afinador Estroboscópico Pro',
                    subtitle: '${referencePitch.toInt()} Hz',
                  ),
                ),
                onSelect: () => fileActions.navigateToTab(1),
              ),
              StudioTreeItem(
                id: 'item_drone',
                title: 'Dron Armónico & Temperamentos',
                studioIconId: StudioIconId.audioVolumeOn,
                timestamp: 'Tono puro',
                itemWrapper: _draggableItemWrapper(
                  'item_drone',
                  buildRackToolPayload(
                    toolId: 'item_drone',
                    title: 'Dron Armónico & Temperamentos',
                    subtitle: 'Tono puro',
                  ),
                ),
                onSelect: () => HarmonicDroneModal.show(ctx.context, viewModel),
              ),
              StudioTreeItem(
                id: 'item_home',
                title: 'Dashboard de Rendimiento',
                studioIconId: StudioIconId.uiWorkspaceLayout,
                timestamp: 'DSP Ready',
                hasDragHandle: ctx.currentIndex == 0,
                itemWrapper: _draggableItemWrapper(
                  'item_home',
                  buildRackToolPayload(
                    toolId: 'item_home',
                    title: 'Dashboard de Rendimiento',
                    subtitle: 'DSP Ready',
                  ),
                ),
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
                studioIconId: StudioIconId.moduleSpectrogram,
                timestamp: '4096 bins',
                itemWrapper: _draggableItemWrapper(
                  'item_spectrogram',
                  buildRackToolPayload(
                    toolId: 'item_spectrogram',
                    title: 'Espectrograma FFT en Vivo',
                    subtitle: '4096 bins',
                  ),
                ),
                onSelect: () => HarmonicSpectrogramModal.show(ctx.context),
              ),
              StudioTreeItem(
                id: 'item_chords',
                title: 'Analizador Polifónico de Acordes',
                studioIconId: StudioIconId.moduleChordAnalyzer,
                timestamp: 'Shift+C',
                itemWrapper: _draggableItemWrapper(
                  'item_chords',
                  buildRackToolPayload(
                    toolId: 'item_chords',
                    title: 'Analizador Polifónico de Acordes',
                    subtitle: 'Shift+C',
                  ),
                ),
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
                studioIconId: StudioIconId.modulePedagogy,
                timestamp: '${bpm.round()} BPM',
                hasDragHandle: ctx.currentIndex == 2,
                itemWrapper: _draggableItemWrapper(
                  'item_learning',
                  buildRackToolPayload(
                    toolId: 'item_learning',
                    title: 'Tutor de Compás y Rushing',
                    subtitle: '${bpm.round()} BPM',
                  ),
                ),
                onSelect: () => fileActions.navigateToTab(2),
              ),
              StudioTreeItem(
                id: 'item_ear',
                title: 'Entrenador Auditivo a Ciegas',
                studioIconId: StudioIconId.modulePedagogy,
                timestamp: 'Shift+E',
                itemWrapper: _draggableItemWrapper(
                  'item_ear',
                  buildRackToolPayload(
                    toolId: 'item_ear',
                    title: 'Entrenador Auditivo a Ciegas',
                    subtitle: 'Shift+E',
                  ),
                ),
                onSelect: () =>
                    BlindEarTrainerModal.show(ctx.context, viewModel),
              ),
              StudioTreeItem(
                id: 'tool_harmonic_tutor',
                title: 'Tutor Armónico (Entonación Justa)',
                studioIconId: StudioIconId.moduleSpectrogram,
                timestamp: 'Just Intonation',
                itemWrapper: _draggableItemWrapper(
                  'tool_harmonic_tutor',
                  buildRackToolPayload(
                    toolId: 'tool_harmonic_tutor',
                    title: 'Tutor Armónico (Entonación Justa)',
                    subtitle: 'Just Intonation',
                  ),
                ),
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
                studioIconId: StudioIconId.moduleRack,
                timestamp: 'DSP Rack',
                statusDotColor: Colors.purpleAccent,
                hasDragHandle: ctx.currentIndex == 3,
                itemWrapper: _draggableItemWrapper(
                  'item_rack',
                  buildRackToolPayload(
                    toolId: 'item_rack',
                    title: 'Rack Modular de Pedales DSP',
                    subtitle: 'DSP Rack',
                  ),
                ),
                onSelect: () => fileActions.navigateToTab(3),
              ),
              StudioTreeItem(
                id: 'item_dj',
                title: 'Consola DJ Pro Studio',
                studioIconId: StudioIconId.moduleDjConsole,
                timestamp: 'Club Mixer',
                statusDotColor: Colors.cyanAccent,
                hasDragHandle: ctx.currentIndex == 5,
                itemWrapper: _draggableItemWrapper(
                  'item_dj',
                  buildRackToolPayload(
                    toolId: 'item_dj',
                    title: 'Consola DJ Pro Studio',
                    subtitle: 'Club Mixer',
                  ),
                ),
                onSelect: () => fileActions.navigateToTab(5),
              ),
              StudioTreeItem(
                id: 'tool_media_vault',
                title: 'Bóveda Multimedia & Timeline',
                studioIconId: StudioIconId.fileFolder,
                timestamp: 'DAW Vault',
                itemWrapper: _draggableItemWrapper(
                  'tool_media_vault',
                  buildRackToolPayload(
                    toolId: 'tool_media_vault',
                    title: 'Bóveda Multimedia & Timeline',
                    subtitle: 'DAW Vault',
                  ),
                ),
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
