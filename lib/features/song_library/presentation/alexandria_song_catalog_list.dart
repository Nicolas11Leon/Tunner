import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/presentation/studio_draggable_card.dart';
import '../domain/alexandria_library_catalog.dart';

/// Catálogo arrastrable de obras de la Biblioteca de Alejandría con soporte de
/// selección múltiple y emisión automática de lotes [StudioDragPayload.batch].
class AlexandriaSongCatalogList extends StatefulWidget {
  final List<AlexandriaSongPreset> presets;
  final void Function(AlexandriaSongPreset preset)? onSelectPreset;
  final void Function(Set<String> selectedIds)? onSelectionChanged;
  final bool useLongPressDrag;

  const AlexandriaSongCatalogList({
    super.key,
    this.presets = AlexandriaLibraryCatalog.presets,
    this.onSelectPreset,
    this.onSelectionChanged,
    this.useLongPressDrag = false,
  });

  /// Construye un [StudioDragPayload] individual de tipo
  /// [StudioDragPayloadKind.alexandriaSong] para un [AlexandriaSongPreset].
  static StudioDragPayload buildSinglePayload(AlexandriaSongPreset preset) {
    return StudioDragPayload(
      id: preset.id,
      kind: StudioDragPayloadKind.alexandriaSong,
      title: preset.title,
      subtitle: '${preset.genre} • ${preset.bpm.round()} BPM',
      filePath: '/alexandria/${preset.id}.tunner.seq',
      extension: 'tunner.seq',
      bpm: preset.bpm > 0 ? preset.bpm : null,
      musicalKey: preset.chords.isNotEmpty ? preset.chords.first : null,
      metadata: <String, Object?>{
        'source': 'alexandria_catalog',
        'presetId': preset.id,
        'genre': preset.genre,
        'bpm': preset.bpm,
        'chords': preset.chords.join(' '),
      },
    );
  }

  /// Resuelve el payload de arrastre para [preset] considerando [selectedIds]:
  /// si [preset] está seleccionado y hay más de 1 obra seleccionada, construye
  /// un lote [StudioDragPayload.batch] en orden determinista del catálogo.
  static StudioDragPayload resolveDragPayload({
    required AlexandriaSongPreset preset,
    required List<AlexandriaSongPreset> catalog,
    required Set<String> selectedIds,
  }) {
    if (selectedIds.contains(preset.id) && selectedIds.length > 1) {
      final selectedItems = catalog
          .where((item) => selectedIds.contains(item.id))
          .map(buildSinglePayload)
          .toList(growable: false);
      if (selectedItems.length > 1) {
        return StudioDragPayload.batch(
          id: 'alexandria_batch_${selectedItems.map((e) => e.id).join('_')}',
          items: selectedItems,
          title: '${selectedItems.length} obras de Alejandría',
          subtitle: 'Lote de repertorio multipista',
          metadata: <String, Object?>{
            'source': 'alexandria_catalog',
            'count': selectedItems.length,
          },
        );
      }
    }
    return buildSinglePayload(preset);
  }

  @override
  State<AlexandriaSongCatalogList> createState() =>
      _AlexandriaSongCatalogListState();
}

class _AlexandriaSongCatalogListState extends State<AlexandriaSongCatalogList> {
  final Set<String> _selectedIds = <String>{};

  void _toggleSelection(String presetId) {
    setState(() {
      if (_selectedIds.contains(presetId)) {
        _selectedIds.remove(presetId);
      } else {
        _selectedIds.add(presetId);
      }
    });
    widget.onSelectionChanged?.call(Set<String>.unmodifiable(_selectedIds));
  }

  void _clearSelection() {
    if (_selectedIds.isEmpty) return;
    setState(_selectedIds.clear);
    widget.onSelectionChanged?.call(const <String>{});
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_selectedIds.isNotEmpty)
          Container(
            key: const Key('alexandria_batch_selection_bar'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tokens.accentPrimary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(tokens.radiusMedium),
              border: Border.all(
                color: tokens.accentPrimary.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                StudioIcon(
                  StudioIconId.fileMusicXmlMidi,
                  size: 16,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_selectedIds.length} obras seleccionadas • Arrastra cualquiera para mover en lote',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('alexandria_clear_selection_btn'),
                  onPressed: _clearSelection,
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.accentPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Limpiar', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
        ...widget.presets.map((preset) {
          final isSelected = _selectedIds.contains(preset.id);
          final payload = AlexandriaSongCatalogList.resolveDragPayload(
            preset: preset,
            catalog: widget.presets,
            selectedIds: _selectedIds,
          );

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StudioDraggableCard(
              key: ValueKey<String>('alexandria_draggable_${preset.id}'),
              payload: payload,
              useLongPress: widget.useLongPressDrag,
              child: Material(
                color: isSelected
                    ? tokens.accentPrimary.withValues(alpha: 0.10)
                    : tokens.panelBackground,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusMedium),
                  side: BorderSide(
                    color: isSelected
                        ? tokens.accentPrimary
                        : tokens.borderHairline,
                    width: isSelected ? 1.5 : tokens.borderWidth,
                  ),
                ),
                child: InkWell(
                  key: Key('alexandria_song_card_${preset.id}'),
                  borderRadius: BorderRadius.circular(tokens.radiusMedium),
                  onTap: () {
                    if (widget.onSelectPreset != null) {
                      widget.onSelectPreset!(preset);
                    } else {
                      _toggleSelection(preset.id);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          key: Key('alexandria_select_toggle_${preset.id}'),
                          onTap: () => _toggleSelection(preset.id),
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          child: Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? tokens.accentPrimary
                                  : tokens.inputSurface,
                              borderRadius: BorderRadius.circular(
                                tokens.radiusSmall,
                              ),
                              border: Border.all(
                                color: isSelected
                                    ? tokens.accentPrimary
                                    : tokens.borderHairline,
                              ),
                            ),
                            child: isSelected
                                ? StudioIcon(
                                    StudioIconId.uiCloseConfirm,
                                    size: 14,
                                    color: tokens.textOnAccent,
                                    tintCustomAsset: true,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: tokens.accentPrimary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSmall,
                            ),
                          ),
                          child: StudioIcon(
                            StudioIconId.moduleScoreSheet,
                            size: 18,
                            color: tokens.accentPrimary,
                            tintCustomAsset: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preset.title,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${preset.genre} • ${preset.bpm.round()} BPM • ${preset.chords.take(4).join(' - ')}',
                                style: TextStyle(
                                  color: tokens.textMuted,
                                  fontSize: 10.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (isSelected && _selectedIds.length > 1)
                          StudioBadge(
                            label: 'Lote (${_selectedIds.length})',
                            accentColor: tokens.accentPrimary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
