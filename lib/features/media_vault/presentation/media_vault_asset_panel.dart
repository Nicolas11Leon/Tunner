import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/presentation/studio_draggable_card.dart';
import '../domain/media_asset_entity.dart';
import '../domain/media_synergy_target.dart';
import 'media_vault_viewmodel.dart';
import 'media_asset_tags_dialog.dart';

/// Panel de búsqueda y acciones de los activos de la bóveda.
class MediaVaultAssetPanel extends StatelessWidget {
  final MediaVaultViewModel vm;
  final List<MediaAssetEntity> assets;
  final StudioDesignTokens tokens;
  final TextEditingController searchController;
  final StudioDragPayload Function(MediaAssetEntity) payloadForAsset;

  const MediaVaultAssetPanel({
    super.key,
    required this.vm,
    required this.assets,
    required this.tokens,
    required this.searchController,
    required this.payloadForAsset,
  });

  @override
  Widget build(BuildContext context) {
    return StudioPanel(
      title: 'Boveda de Activos (${assets.length})',
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: const Key('media_vault_search_field'),
            controller: searchController,
            onChanged: vm.setSearchQuery,
            style: TextStyle(color: tokens.textPrimary, fontSize: 12),
            decoration: InputDecoration(
              hintText: 'Texto, bpm:120, key:8A, dur:30..90',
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
                      return _buildDraggableAssetRow(
                        context,
                        vm,
                        asset,
                        tokens,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDraggableAssetRow(
    BuildContext context,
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
            payload: payloadForAsset(asset),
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
            onSelected: (value) async {
              if (value == 'tags') {
                final tags = await showDialog<List<String>>(
                  context: context,
                  builder: (_) => MediaAssetTagsDialog(initialTags: asset.tags),
                );
                if (tags != null) vm.updateAssetTags(asset.id, tags);
              } else if (value.startsWith('track:')) {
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
              const PopupMenuItem<String>(
                value: 'tags',
                child: Text('Editar etiquetas'),
              ),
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
