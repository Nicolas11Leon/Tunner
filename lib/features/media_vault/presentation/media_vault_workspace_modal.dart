import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:provider/provider.dart';
import '../../../core/design_system/studio_design_system.dart';

import '../../../core/design_system/atoms/studio_theme_switcher.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import '../domain/timeline_project_entity.dart';
import 'media_vault_viewmodel.dart';
import 'media_vault_overdub_controls.dart';
import 'media_vault_timeline_panel.dart';
import 'media_vault_asset_panel.dart';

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

    final vm = widget.viewModel;
    Widget timelinePanel() => ListenableBuilder(
      listenable: vm,
      builder: (context, _) => MediaVaultTimelinePanel(
        viewModel: vm,
        timeline: vm.timeline,
        tokens: tokens,
      ),
    );

    return Scaffold(
      key: const Key('media_vault_workspace_modal'),
      backgroundColor: tokens.canvasBackground,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            ListenableBuilder(
              listenable: vm,
              builder: (context, _) => Column(
                children: [
                  _buildTopMenuBar(tokens),
                  _buildTransportToolbar(vm, vm.timeline, tokens),
                  if (vm.exportProgress != null)
                    LinearProgressIndicator(value: vm.exportProgress),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 720) {
                      return Column(
                        children: [
                          SizedBox(
                            height: constraints.maxHeight * 0.42,
                            child: _buildVaultPanel(vm, tokens),
                          ),
                          const SizedBox(height: 6),
                          Expanded(child: timelinePanel()),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        SizedBox(
                          width: 310,
                          child: _buildVaultPanel(vm, tokens),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: timelinePanel()),
                      ],
                    );
                  },
                ),
              ),
            ),
            ListenableBuilder(
              listenable: vm,
              builder: (context, _) => _buildStatusFooter(vm, tokens),
            ),
          ],
        ),
      ),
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
        MediaVaultOverdubControls(viewModel: vm),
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

  Widget _buildVaultPanel(MediaVaultViewModel vm, StudioDesignTokens tokens) {
    return ListenableProvider<MediaVaultViewModel>.value(
      value: vm,
      child:
          Selector<
            MediaVaultViewModel,
            (List<MediaAssetEntity>, MediaAssetKind?, String?)
          >(
            selector: (_, model) => (
              model.filteredAssets,
              model.kindFilter,
              model.previewingAssetId,
            ),
            shouldRebuild: (previous, next) =>
                !listEquals(previous.$1, next.$1) ||
                previous.$2 != next.$2 ||
                previous.$3 != next.$3,
            builder: (context, selection, _) => RepaintBoundary(
              child: MediaVaultAssetPanel(
                vm: vm,
                assets: selection.$1,
                tokens: tokens,
                searchController: _searchController,
                payloadForAsset: MediaVaultWorkspaceModal.toStudioDragPayload,
              ),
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
}
