import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';

import '../../../core/design_system/atoms/studio_theme_switcher.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/presentation/studio_draggable_card.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import 'media_vault_viewmodel.dart';
import 'media_vault_timeline_panel.dart';

/// Full-featured Multimedia Vault, Synchronized Multi-Track Timeline (Drag & Drop),
/// and Universal Import/Export Studio Modal styled with the atomized Tunner Studio
/// Design System.
class MediaVaultWorkspaceModal extends StatefulWidget {
  final MediaVaultViewModel viewModel;

  const MediaVaultWorkspaceModal({super.key, required this.viewModel});

  /// Converts a [MediaAssetEntity] into a canonical [StudioDragPayload]
  /// (`StudioDragPayloadKind.mediaClip`) for cross-studio drag & drop.
  static StudioDragPayload toStudioDragPayload(MediaAssetEntity asset) {
    return StudioDragPayload(
      id: asset.id,
      kind: StudioDragPayloadKind.mediaClip,
      title: asset.title,
      subtitle: asset.kind.displayName,
      filePath: asset.fileName,
      bytes: asset.rawBytes,
      extension: asset.extensionName,
      bpm: asset.bpm > 0 ? asset.bpm : null,
      musicalKey: asset.camelotKey,
      metadata: <String, Object?>{
        'assetId': asset.id,
        'durationMs': asset.durationMs,
        'assetKind': asset.kind.name,
        'sampleRate': asset.sampleRate,
      },
    );
  }

  static Future<void> show(
    BuildContext context, {
    required MediaVaultViewModel viewModel,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog.fullscreen(
        child: MediaVaultWorkspaceModal(viewModel: viewModel),
      ),
    );
  }

  @override
  State<MediaVaultWorkspaceModal> createState() =>
      _MediaVaultWorkspaceModalState();
}

class _MediaVaultWorkspaceModalState extends State<MediaVaultWorkspaceModal> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.viewModel.setUiTelemetryVisible(true);
  }

  @override
  void dispose() {
    widget.viewModel.setUiTelemetryVisible(false);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleImportFile() async {
    await widget.viewModel.pickAndImportFile();
  }

  Future<void> _handleExport(MediaExportFormat format) async {
    final savedPath = await widget.viewModel.exportTimelineToDisk(format);
    if (!mounted) {
      return;
    }
    final tokens = StudioThemeScope.of(context);
    if (savedPath != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: tokens.panelHeaderBackground,
          content: Text(
            'Exportación completada | Guardado en $savedPath',
            style: TextStyle(color: tokens.textPrimary, fontSize: 12),
          ),
        ),
      );
    } else {
      final result = widget.viewModel.lastExportResult;
      if (result == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.success
              ? tokens.panelHeaderBackground
              : tokens.accentDanger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.of(context);

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final assets = vm.filteredAssets;
        final timeline = vm.timeline;

        return Scaffold(
          key: const Key('media_vault_workspace_modal'),
          backgroundColor: tokens.canvasBackground,
          body: SafeArea(
            child: Column(
              children: <Widget>[
                _buildTopMenuBar(tokens),
                _buildTransportToolbar(vm, timeline, tokens),
                if (vm.exportProgress != null)
                  LinearProgressIndicator(value: vm.exportProgress),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 720;
                        if (isNarrow) {
                          return Column(
                            children: <Widget>[
                              SizedBox(
                                height: constraints.maxHeight * 0.42,
                                child: _buildVaultPanel(vm, assets, tokens),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: MediaVaultTimelinePanel(
                                  viewModel: vm,
                                  timeline: timeline,
                                  tokens: tokens,
                                ),
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: <Widget>[
                            SizedBox(
                              width: 310,
                              child: _buildVaultPanel(vm, assets, tokens),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: MediaVaultTimelinePanel(
                                viewModel: vm,
                                timeline: timeline,
                                tokens: tokens,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                _buildStatusFooter(vm, tokens),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopMenuBar(StudioDesignTokens tokens) {
    return StudioToolbar(
      height: 40,
      children: <Widget>[
        StudioIcon(
          StudioIconId.moduleRack,
          size: 16,
          color: tokens.accentPrimary,
          tintCustomAsset: true,
        ),
        const SizedBox(width: 8),
        Text(
          'TUNNER STUDIO  |  BOVEDA MULTIMEDIA & LINEA DE TIEMPO',
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(width: 18),
        const StudioThemeSwitcher(),
        const SizedBox(width: 10),
        StudioButton(
          key: const Key('media_vault_import_btn'),
          label: 'Importar',
          studioIconId: StudioIconId.fileOpen,
          variant: StudioButtonVariant.secondary,
          compact: true,
          onPressed: _handleImportFile,
        ),
        const SizedBox(width: 6),
        PopupMenuButton<MediaExportFormat>(
          enabled: widget.viewModel.exportProgress == null,
          key: const Key('media_vault_export_menu'),
          tooltip: 'Exportar Proyecto / Audio / Partitura',
          color: tokens.panelHeaderBackground,
          onSelected: _handleExport,
          itemBuilder: (context) => MediaExportFormat.values
              .map(
                (fmt) => PopupMenuItem<MediaExportFormat>(
                  value: fmt,
                  child: Text(
                    fmt.displayName,
                    style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                  ),
                ),
              )
              .toList(growable: false),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: tokens.accentPrimary,
              borderRadius: BorderRadius.circular(tokens.radiusSmall),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                StudioIcon(
                  StudioIconId.fileSave,
                  tintCustomAsset: true,
                  size: 14,
                  color: tokens.textOnAccent,
                ),
                const SizedBox(width: 5),
                Text(
                  'Exportar',
                  style: TextStyle(
                    color: tokens.textOnAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          key: const Key('media_vault_close_btn'),
          tooltip: 'Cerrar',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: StudioIcon(
            StudioIconId.uiCloseConfirm,
            size: 17,
            color: tokens.textSecondary,
            tintCustomAsset: true,
          ),
        ),
      ],
    );
  }

  Widget _buildTransportToolbar(
    MediaVaultViewModel vm,
    TimelineProjectEntity timeline,
    StudioDesignTokens tokens,
  ) {
    return StudioToolbar(
      height: 36,
      children: <Widget>[
        StudioButton(
          key: const Key('timeline_play_btn'),
          label: vm.isPlaying ? 'Pausa' : 'Reproducir',
          studioIconId: vm.isPlaying
              ? StudioIconId.transportPause
              : StudioIconId.transportPlay,
          variant: vm.isPlaying
              ? StudioButtonVariant.primary
              : StudioButtonVariant.secondary,
          compact: true,
          onPressed: vm.togglePlayback,
        ),
        const SizedBox(width: 6),
        StudioButton(
          key: const Key('timeline_stop_btn'),
          label: 'Stop',
          studioIconId: StudioIconId.transportStop,
          variant: StudioButtonVariant.secondary,
          compact: true,
          onPressed: vm.stopPlayback,
        ),
        const SizedBox(width: 10),
        StudioBadge(
          label: '${(vm.playheadMs / 1000.0).toStringAsFixed(2)} s',
          accentColor: tokens.accentPrimary,
        ),
        const SizedBox(width: 12),
        StudioButton(
          label: '-',
          compact: true,
          onPressed: () => vm.setMasterBpm(timeline.masterBpm - 2.0),
        ),
        const SizedBox(width: 4),
        StudioBadge(label: '${timeline.masterBpm.toStringAsFixed(0)} BPM'),
        const SizedBox(width: 4),
        StudioButton(
          label: '+',
          compact: true,
          onPressed: () => vm.setMasterBpm(timeline.masterBpm + 2.0),
        ),
        const SizedBox(width: 10),
        StudioToggleChip(
          key: const Key('timeline_snap_chip'),
          label: 'Snap Beatgrid',
          studioIconId: StudioIconId.uiWorkspaceLayout,
          selected: timeline.snapToBeatgrid,
          onTap: vm.toggleSnapToBeatgrid,
        ),
        const SizedBox(width: 10),
        StudioButton(
          label: 'Zoom -',
          compact: true,
          onPressed: () => vm.setZoom(vm.pixelsPerSecond - 20.0),
        ),
        const SizedBox(width: 4),
        StudioButton(
          label: 'Zoom +',
          compact: true,
          onPressed: () => vm.setZoom(vm.pixelsPerSecond + 20.0),
        ),
        const SizedBox(width: 4),
        StudioButton(
          label: 'Pistas -',
          compact: true,
          onPressed: () => vm.setTrackHeight(vm.trackHeight - 12.0),
        ),
        const SizedBox(width: 4),
        StudioButton(
          label: 'Pistas +',
          compact: true,
          onPressed: () => vm.setTrackHeight(vm.trackHeight + 12.0),
        ),
      ],
    );
  }

  Widget _buildVaultPanel(
    MediaVaultViewModel vm,
    List<MediaAssetEntity> assets,
    StudioDesignTokens tokens,
  ) {
    return StudioPanel(
      title: 'Boveda de Activos (${assets.length})',
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: const Key('media_vault_search_field'),
            controller: _searchController,
            onChanged: vm.setSearchQuery,
            style: TextStyle(color: tokens.textPrimary, fontSize: 12),
            decoration: InputDecoration(
              hintText: 'Filtrar por nombre, tipo, BPM o Camelot...',
              hintStyle: TextStyle(color: tokens.textMuted, fontSize: 11),
              prefixIcon: Padding(
                padding: const EdgeInsets.all(10),
                child: StudioIcon(
                  StudioIconId.uiSearch,
                  color: tokens.textMuted,
                  size: 16,
                  tintCustomAsset: true,
                ),
              ),
              filled: true,
              fillColor: tokens.inputSurface,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                borderSide: BorderSide(color: tokens.borderHairline),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                borderSide: BorderSide(color: tokens.borderFocus),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                StudioToggleChip(
                  label: 'Todos',
                  selected: vm.kindFilter == null,
                  onTap: () => vm.setKindFilter(null),
                ),
                const SizedBox(width: 4),
                ...MediaAssetKind.values.map(
                  (kind) => Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: StudioToggleChip(
                      label: kind.displayName,
                      selected: vm.kindFilter == kind,
                      onTap: () =>
                          vm.setKindFilter(vm.kindFilter == kind ? null : kind),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: assets.isEmpty
                ? Center(
                    child: Text(
                      'Sin activos que coincidan con el filtro.',
                      style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
                    ),
                  )
                : ListView.builder(
                    itemCount: assets.length,
                    itemBuilder: (context, index) {
                      final asset = assets[index];
                      return _buildDraggableAssetRow(vm, asset, tokens);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDraggableAssetRow(
    MediaVaultViewModel vm,
    MediaAssetEntity asset,
    StudioDesignTokens tokens,
  ) {
    final isPreviewing = vm.previewingAssetId == asset.id;
    final row = Container(
      key: Key('vault_asset_card_${asset.id}'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: tokens.elevatedSurface,
        borderRadius: BorderRadius.circular(tokens.radiusSmall),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Row(
        children: <Widget>[
          StudioDraggableCard(
            key: Key('vault_asset_studio_drag_${asset.id}'),
            payload: MediaVaultWorkspaceModal.toStudioDragPayload(asset),
            child: Tooltip(
              message: 'Arrastrar al Estudio (Studio DnD)',
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: StudioIcon(
                  StudioIconId.uiWorkspaceLayout,
                  color: tokens.textMuted,
                  size: 13,
                  tintCustomAsset: true,
                ),
              ),
            ),
          ),
          StudioIcon(
            _iconForKind(asset.kind),
            color: tokens.accentSecondary,
            size: 16,
            tintCustomAsset: true,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  asset.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  children: <Widget>[
                    StudioBadge(label: asset.kind.displayName),
                    StudioBadge(label: '${asset.bpm.toStringAsFixed(0)} BPM'),
                    StudioBadge(
                      label: asset.camelotKey,
                      accentColor: tokens.accentPrimary,
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('vault_asset_preview_btn_${asset.id}'),
            tooltip: isPreviewing
                ? 'Detener pre-escucha'
                : 'Pre-escuchar activo',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            visualDensity: VisualDensity.compact,
            icon: StudioIcon(
              isPreviewing
                  ? StudioIconId.transportStop
                  : StudioIconId.transportPlay,
              color: isPreviewing ? tokens.accentPrimary : tokens.textSecondary,
              size: 18,
              tintCustomAsset: true,
            ),
            onPressed: () => vm.togglePreviewAsset(asset.id),
          ),
          PopupMenuButton<String>(
            key: Key('vault_asset_actions_${asset.id}'),
            icon: StudioIcon(
              StudioIconId.uiSettings,
              tintCustomAsset: true,
              color: tokens.textSecondary,
              size: 16,
            ),
            color: tokens.panelHeaderBackground,
            tooltip: 'Sincronizar o agregar a pista',
            onSelected: (value) {
              if (value.startsWith('track:')) {
                final trackId = value.substring('track:'.length);
                vm.dropAssetOnTrack(asset: asset, trackId: trackId);
              } else if (value.startsWith('tool:')) {
                final targetName = value.substring('tool:'.length);
                final target = MediaSynergyTarget.values.firstWhere(
                  (t) => t.name == targetName,
                );
                vm.dispatchAssetToTool(asset, target);
              }
            },
            itemBuilder: (_) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'track:track_deck_a',
                child: Text(
                  'Agregar a Pista Deck A',
                  style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                ),
              ),
              PopupMenuItem<String>(
                value: 'track:track_deck_b',
                child: Text(
                  'Agregar a Pista Deck B',
                  style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                ),
              ),
              PopupMenuItem<String>(
                value: 'track:track_score_midi',
                child: Text(
                  'Agregar a Pista Partitura / MIDI',
                  style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                ),
              ),
              PopupMenuItem<String>(
                value: 'track:track_sampler_sfx',
                child: Text(
                  'Agregar a Pista Sampler / SFX',
                  style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                ),
              ),
              const PopupMenuDivider(),
              ...MediaSynergyTarget.values.map(
                (target) => PopupMenuItem<String>(
                  value: 'tool:${target.name}',
                  child: Text(
                    'Enviar a ${target.displayName}',
                    style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Draggable<MediaAssetEntity>(
      data: asset,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: tokens.accentPrimary,
            borderRadius: BorderRadius.circular(tokens.radiusSmall),
            border: Border.all(color: tokens.borderFocus),
          ),
          child: Text(
            asset.title,
            style: TextStyle(
              color: tokens.textOnAccent,
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: row),
      child: row,
    );
  }

  Widget _buildStatusFooter(MediaVaultViewModel vm, StudioDesignTokens tokens) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        border: Border(
          top: BorderSide(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Text(
        vm.statusMessage,
        style: TextStyle(color: tokens.textSecondary, fontSize: 11),
      ),
    );
  }

  StudioIconId _iconForKind(MediaAssetKind kind) {
    switch (kind) {
      case MediaAssetKind.audioTrack:
        return StudioIconId.fileWavAudio;
      case MediaAssetKind.stem:
        return StudioIconId.moduleSpectrogram;
      case MediaAssetKind.sheetMusic:
        return StudioIconId.fileMusicXmlMidi;
      case MediaAssetKind.midiSequence:
        return StudioIconId.modulePianoRoll;
      case MediaAssetKind.practiceRecording:
        return StudioIconId.audioMicOn;
      case MediaAssetKind.djSessionPreset:
        return StudioIconId.filePreset;
    }
  }
}
