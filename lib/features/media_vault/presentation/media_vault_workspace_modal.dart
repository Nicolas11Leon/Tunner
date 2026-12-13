import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';

import '../../../core/design_system/atoms/studio_theme_switcher.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/domain/studio_drop_target_descriptor.dart';
import '../../../core/drag_drop/presentation/studio_draggable_card.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import 'media_vault_viewmodel.dart';
import 'timeline_arrangement_painter.dart';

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
                                child: _buildTimelineAndSynergy(
                                  vm,
                                  timeline,
                                  tokens,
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
                              child: _buildTimelineAndSynergy(
                                vm,
                                timeline,
                                tokens,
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

  Widget _buildTimelineAndSynergy(
    MediaVaultViewModel vm,
    TimelineProjectEntity timeline,
    StudioDesignTokens tokens,
  ) {
    final timelineWidth =
        ((timeline.totalDurationMs > 16000 ? timeline.totalDurationMs : 16000) /
            1000.0) *
        vm.pixelsPerSecond;

    return Column(
      children: <Widget>[
        Expanded(
          child: StudioPanel(
            title: 'Secuenciador Multi-Pista (Drag & Drop)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildTimelineScrubRuler(vm, tokens),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: timelineWidth < 680 ? 680 : timelineWidth + 160,
                      child: CustomPaint(
                        painter: TimelineArrangementPainter(
                          masterBpm: timeline.masterBpm,
                          pixelsPerSecond: vm.pixelsPerSecond,
                          playheadMs: vm.playheadMs,
                          snapToBeatgrid: timeline.snapToBeatgrid,
                          tokens: tokens,
                        ),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(8),
                          itemCount: timeline.tracks.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final track = timeline.tracks[index];
                            return _buildTimelineTrackLane(vm, track, tokens);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        _buildSynergyDropBar(vm, tokens),
      ],
    );
  }

  void _seekFromRulerDx(MediaVaultViewModel vm, double dx, double width) {
    if (width <= 0) return;
    final targetMs = ((dx / width).clamp(0.0, 1.0) * 30000).round();
    vm.seekPlayheadMs(targetMs);
  }

  Widget _buildTimelineScrubRuler(
    MediaVaultViewModel vm,
    StudioDesignTokens tokens,
  ) {
    const rulerDurationMs = 30000;
    const secondMarks = <int>[0, 5, 10, 15, 20, 25, 30];

    return ValueListenableBuilder<int>(
      valueListenable: vm.playheadMsNotifier,
      builder: (context, playheadMs, child) {
        return SizedBox(
          height: 24,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final ratio = (playheadMs / rulerDurationMs).clamp(0.0, 1.0);
              final playheadX = width * ratio;
              final needleLeft = (playheadX - 1.0).clamp(
                0.0,
                width > 2.0 ? width - 2.0 : 0.0,
              );

              return GestureDetector(
                key: const Key('vault_timeline_scrub_ruler'),
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) =>
                    _seekFromRulerDx(vm, details.localPosition.dx, width),
                onHorizontalDragUpdate: (details) =>
                    _seekFromRulerDx(vm, details.localPosition.dx, width),
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.panelHeaderBackground,
                    border: Border(
                      bottom: BorderSide(
                        color: tokens.borderHairline,
                        width: tokens.borderWidth,
                      ),
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      if (playheadX > 0)
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: playheadX,
                          child: ColoredBox(
                            color: tokens.accentPrimary.withValues(alpha: 0.14),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: secondMarks
                              .map(
                                (sec) => Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: <Widget>[
                                    Text(
                                      '${sec}s',
                                      style: TextStyle(
                                        color: tokens.textMuted,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 4,
                                      color: tokens.borderHairline,
                                    ),
                                  ],
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                      Positioned(
                        left: needleLeft,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          key: const Key('vault_timeline_scrub_playhead'),
                          width: 2,
                          color: tokens.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<StudioDropExecutionResult> _handleStudioPayloadTrackDrop({
    required MediaVaultViewModel vm,
    required TimelineTrackEntity track,
    required StudioDragPayload payload,
    required StudioDropAction action,
  }) async {
    final items = payload.isBatch
        ? payload.batchItems
        : <StudioDragPayload>[payload];
    if (items.isEmpty) {
      return const StudioDropExecutionResult.failure(
        'No hay elementos válidos para insertar en la pista.',
      );
    }

    int? nextDropMs;
    if (action.actionId == 'append_timeline_clip' ||
        action.actionId == 'batch_append_timeline_clip') {
      nextDropMs = track.clips.isEmpty
          ? 0
          : track.clips.map((c) => c.endMs).reduce((a, b) => a > b ? a : b);
    }

    var insertedCount = 0;
    for (final item in items) {
      final asset = _resolveOrCreateAsset(vm, item);
      vm.dropAssetOnTrack(
        asset: asset,
        trackId: track.trackId,
        dropMs: nextDropMs,
      );
      if (nextDropMs != null) {
        nextDropMs += asset.durationMs;
      }
      insertedCount++;
    }

    return StudioDropExecutionResult.ok(
      insertedCount == 1
          ? 'Clip "${items.first.title}" insertado en ${track.name}'
          : '$insertedCount clips insertados en ${track.name}',
    );
  }

  MediaAssetEntity _resolveOrCreateAsset(
    MediaVaultViewModel vm,
    StudioDragPayload item,
  ) {
    final lookupId = (item.metadata['assetId'] as String?) ?? item.id;
    for (final existing in vm.allAssets) {
      if (existing.id == lookupId) {
        return existing;
      }
    }

    final ext = item.resolvedExtension ?? 'wav';
    final durationRaw = item.metadata['durationMs'];
    final durationMs = durationRaw is num && durationRaw > 0
        ? durationRaw.round()
        : 4000;
    final sampleRateRaw = item.metadata['sampleRate'];
    final sampleRate = sampleRateRaw is num && sampleRateRaw > 0
        ? sampleRateRaw.round()
        : 44100;
    final fileName = item.filePath != null
        ? item.filePath!.replaceAll('\\', '/').split('/').last
        : '${item.id}.$ext';

    final created = MediaAssetEntity(
      id: lookupId,
      title: item.title,
      fileName: fileName,
      extensionName: ext,
      kind: MediaAssetKind.audioTrack,
      durationMs: durationMs,
      bpm: item.bpm ?? vm.timeline.masterBpm,
      camelotKey: item.musicalKey ?? '8A',
      sampleRate: sampleRate,
      createdAt: DateTime.now(),
      rawBytes: item.bytes,
    );
    vm.registerAsset(created);
    return created;
  }

  Widget _buildTimelineTrackLane(
    MediaVaultViewModel vm,
    TimelineTrackEntity track,
    StudioDesignTokens tokens,
  ) {
    return StudioDropZoneOverlay(
      descriptor: StudioDropTargetDescriptor(
        targetId: 'media_vault_timeline_${track.trackId}',
        zone: StudioDropTargetZone.mediaVaultTimeline,
        label: 'Pista ${track.name}',
        acceptedKinds: const <StudioDragPayloadKind>{
          StudioDragPayloadKind.audioFile,
          StudioDragPayloadKind.mediaClip,
        },
        supportsBatch: true,
      ),
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      onDrop: (payload, action, modifier) => _handleStudioPayloadTrackDrop(
        vm: vm,
        track: track,
        payload: payload,
        action: action,
      ),
      child: Builder(
        builder: (laneContext) => DragTarget<MediaAssetEntity>(
          key: Key('timeline_drop_lane_${track.trackId}'),
          onAcceptWithDetails: (details) {
            int? dropMs;
            final box = laneContext.findRenderObject() as RenderBox?;
            if (box != null) {
              final local = box.globalToLocal(details.offset);
              final trackDx = (local.dx - 155.0) < 0.0
                  ? 0.0
                  : (local.dx - 155.0);
              dropMs = ((trackDx / vm.pixelsPerSecond) * 1000.0).round();
            }
            vm.dropAssetOnTrack(
              asset: details.data,
              trackId: track.trackId,
              dropMs: dropMs,
            );
          },
          builder: (context, candidateData, rejectedData) {
            final isHovered = candidateData.isNotEmpty;
            return Container(
              height: 76,
              decoration: BoxDecoration(
                color: isHovered
                    ? tokens.accentPrimary.withValues(alpha: 0.18)
                    : tokens.panelBackground.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                border: Border.all(
                  color: isHovered ? tokens.borderFocus : tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 155,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.panelHeaderBackground,
                      border: Border(
                        right: BorderSide(
                          color: tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          track.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: <Widget>[
                            _buildLaneToggleButton(
                              label: 'M',
                              active: track.isMuted,
                              activeColor: tokens.accentDanger,
                              tokens: tokens,
                              onTap: () => vm.toggleTrackMute(track.trackId),
                            ),
                            const SizedBox(width: 5),
                            _buildLaneToggleButton(
                              label: 'S',
                              active: track.isSolo,
                              activeColor: tokens.accentWarning,
                              tokens: tokens,
                              onTap: () => vm.toggleTrackSolo(track.trackId),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: track.clips.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'Arrastra musica, stems o partituras aqui',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          )
                        : Stack(
                            children: track.clips
                                .map((clip) {
                                  final leftPx =
                                      (clip.startMs / 1000.0) *
                                      vm.pixelsPerSecond;
                                  final widthPx =
                                      ((clip.durationMs / 1000.0) *
                                              vm.pixelsPerSecond)
                                          .clamp(92.0, 600.0);
                                  final asset = vm.allAssets
                                      .cast<MediaAssetEntity?>()
                                      .firstWhere(
                                        (a) => a?.id == clip.assetId,
                                        orElse: () => null,
                                      );
                                  var dragDeltaPx = 0.0;
                                  return Positioned(
                                    left: leftPx,
                                    top: 6,
                                    bottom: 6,
                                    width: widthPx,
                                    child: StatefulBuilder(
                                      builder: (context, setClipState) => GestureDetector(
                                        onHorizontalDragUpdate: (details) {
                                          setClipState(() {
                                            dragDeltaPx += details.delta.dx;
                                          });
                                        },
                                        onHorizontalDragEnd: (_) {
                                          final deltaMs =
                                              ((dragDeltaPx /
                                                          vm.pixelsPerSecond) *
                                                      1000.0)
                                                  .round();
                                          final newStartMs =
                                              (clip.startMs + deltaMs).clamp(
                                                0,
                                                600000,
                                              );
                                          setClipState(() {
                                            dragDeltaPx = 0.0;
                                          });
                                          vm.moveClip(
                                            trackId: track.trackId,
                                            clipId: clip.clipId,
                                            newStartMs: newStartMs,
                                          );
                                        },
                                        child: Transform.translate(
                                          offset: Offset(dragDeltaPx, 0),
                                          child: Container(
                                            key: Key(
                                              'timeline_clip_${clip.clipId}',
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.accentPrimary
                                                  .withValues(alpha: 0.85),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    tokens.radiusSmall,
                                                  ),
                                              border: Border.all(
                                                color: tokens.borderFocus,
                                              ),
                                            ),
                                            child: Stack(
                                              children: <Widget>[
                                                if (asset != null &&
                                                    asset
                                                        .waveformPeaks
                                                        .isNotEmpty)
                                                  Positioned.fill(
                                                    child: CustomPaint(
                                                      painter:
                                                          _ClipWaveformPainter(
                                                            peaks: asset
                                                                .waveformPeaks,
                                                            color: tokens
                                                                .textOnAccent
                                                                .withValues(
                                                                  alpha: 0.28,
                                                                ),
                                                          ),
                                                    ),
                                                  ),
                                                Center(
                                                  child: Row(
                                                    children: <Widget>[
                                                      Expanded(
                                                        child: Text(
                                                          clip.label,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color: tokens
                                                                .textOnAccent,
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ),
                                                      InkWell(
                                                        onTap: () =>
                                                            vm.removeClip(
                                                              trackId:
                                                                  track.trackId,
                                                              clipId:
                                                                  clip.clipId,
                                                            ),
                                                        child: StudioIcon(
                                                          StudioIconId
                                                              .uiCloseConfirm,
                                                          tintCustomAsset: true,
                                                          size: 13,
                                                          color: tokens
                                                              .textOnAccent,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                })
                                .toList(growable: false),
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLaneToggleButton({
    required String label,
    required bool active,
    required Color activeColor,
    required StudioDesignTokens tokens,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusSmall),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: active ? activeColor : tokens.inputSurface,
          borderRadius: BorderRadius.circular(tokens.radiusSmall),
          border: Border.all(
            color: active ? activeColor : tokens.borderHairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? tokens.textOnAccent : tokens.textSecondary,
            fontWeight: FontWeight.w700,
            fontSize: 10.5,
          ),
        ),
      ),
    );
  }

  Widget _buildSynergyDropBar(
    MediaVaultViewModel vm,
    StudioDesignTokens tokens,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(tokens.radiusSmall),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            Text(
              'DESTINOS DE SINCRONIZACION (DRAG & DROP):',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(width: 10),
            ...MediaSynergyTarget.values.map(
              (target) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: DragTarget<MediaAssetEntity>(
                  key: Key('synergy_drop_target_${target.name}'),
                  onAcceptWithDetails: (details) =>
                      vm.dispatchAssetToTool(details.data, target),
                  builder: (context, candidates, _) {
                    final active = candidates.isNotEmpty;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? tokens.accentPrimary
                            : tokens.elevatedSurface,
                        borderRadius: BorderRadius.circular(tokens.radiusSmall),
                        border: Border.all(
                          color: active
                              ? tokens.borderFocus
                              : tokens.borderHairline,
                        ),
                      ),
                      child: Text(
                        target.displayName,
                        style: TextStyle(
                          color: active
                              ? tokens.textOnAccent
                              : tokens.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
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

class _ClipWaveformPainter extends CustomPainter {
  final List<double> peaks;
  final Color color;

  const _ClipWaveformPainter({required this.peaks, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty ||
        !size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final count = peaks.length;
    final stepX = size.width / count;
    final midY = size.height / 2.0;
    final maxHalfH = size.height * 0.45;
    final minHalfH = maxHalfH < 1.0 ? maxHalfH : 1.0;

    for (int i = 0; i < count; i++) {
      final rawPeak = peaks[i];
      final amp = (rawPeak.isFinite ? rawPeak : 0.0).clamp(0.0, 1.0);
      final halfH = (amp * size.height * 0.42).clamp(minHalfH, maxHalfH);
      final x = (i + 0.5) * stepX;
      canvas.drawLine(Offset(x, midY - halfH), Offset(x, midY + halfH), paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ClipWaveformPainter oldDelegate) {
    return oldDelegate.peaks != peaks || oldDelegate.color != color;
  }
}
