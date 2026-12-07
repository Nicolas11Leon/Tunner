import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_theme_provider.dart';
import '../../../core/drag_drop/application/studio_drag_drop_router.dart';
import '../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';

import '../../sheet_music/domain/score_tree.dart';
import '../domain/drums_studio_engine.dart';
import 'ensemble_studio_drop_helper.dart';

/// Interactive GarageBand-style Beat Sequencer & Drum Pads studio widget.
///
/// Includes live drum pads for all 6 kit pieces, a 16-step beat sequencer grid,
/// groove preset loader, BPM selector, offline mixdown preview, and rhythmic
/// [MeasureEntity] score export.
class DrumsGarageBandStudioWidget extends StatefulWidget {
  static const String studioId = 'drums';

  final void Function(DrumPiece piece, Float32List pcm)? onPieceTriggered;
  final ValueChanged<Float32List>? onPatternPcmGenerated;
  final ValueChanged<List<MeasureEntity>>? onExportPatternToScore;
  final ValueChanged<EnsembleStudioDropState>? onWorkDropped;
  final StudioDragDropRouter? dropRouter;
  final StudioDragSessionController? dragSessionController;

  const DrumsGarageBandStudioWidget({
    super.key,
    this.onPieceTriggered,
    this.onPatternPcmGenerated,
    this.onExportPatternToScore,
    this.onWorkDropped,
    this.dropRouter,
    this.dragSessionController,
  });

  @override
  State<DrumsGarageBandStudioWidget> createState() =>
      _DrumsGarageBandStudioWidgetState();
}

class _DrumsGarageBandStudioWidgetState
    extends State<DrumsGarageBandStudioWidget> {
  DrumGroovePreset _preset = DrumGroovePreset.rockBasic;
  double _bpm = 110.0;
  late Map<DrumPiece, Set<int>> _grid;
  EnsembleStudioDropState? _dropState;

  Future<StudioDropExecutionResult> _handleDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final nextState = EnsembleStudioDropHelper.parsePayload(
      studioId: DrumsGarageBandStudioWidget.studioId,
      payload: payload,
      fallbackBpm: _bpm,
      fallbackMeter: _dropState?.meter ?? '4/4',
    );
    setState(() {
      _bpm = nextState.bpm;
      _dropState = nextState;
    });
    widget.onWorkDropped?.call(nextState);
    return EnsembleStudioDropHelper.buildExecutionResult(
      studioLabel: 'Beat Sequencer Drums',
      state: nextState,
      action: action,
    );
  }

  @override
  void initState() {
    super.initState();
    _grid = _cloneGrid(DrumsStudioEngine.presetPattern(_preset));
  }

  Map<DrumPiece, Set<int>> _cloneGrid(Map<DrumPiece, Set<int>> source) {
    return {
      for (final p in DrumPiece.values)
        p: Set<int>.from(source[p] ?? const <int>{}),
    };
  }

  void _hitPiece(DrumPiece piece) {
    if (widget.onPieceTriggered == null) return;
    final pcm = DrumsStudioEngine.synthesizePiecePcm(piece);
    widget.onPieceTriggered!(piece, pcm);
  }

  void _toggleStep(DrumPiece piece, int step) {
    setState(() {
      final set = _grid[piece]!;
      if (set.contains(step)) {
        set.remove(step);
      } else {
        set.add(step);
      }
    });
  }

  void _renderGroovePreview() {
    final pcm = DrumsStudioEngine.synthesizePatternPcm(
      pattern: _grid,
      bpm: _bpm,
    );
    widget.onPatternPcmGenerated?.call(pcm);
  }

  void _exportScore() {
    final measures = DrumsStudioEngine.patternToMeasures(
      pattern: _grid,
      bars: 2,
    );
    widget.onExportPatternToScore?.call(measures);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StudioDropZoneOverlay(
      descriptor: EnsembleStudioDropHelper.descriptorFor(
        studioId: DrumsGarageBandStudioWidget.studioId,
        studioLabel: 'Beat Sequencer Drums',
      ),
      router: widget.dropRouter,
      sessionController: widget.dragSessionController,
      borderRadius: BorderRadius.circular(14),
      onDrop: _handleDrop,
      child: Container(
        decoration: BoxDecoration(
          color: StudioThemeScope.tokensOf(context).panelBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.purpleAccent.withValues(alpha: 0.28),
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeaderBar(theme),
            if (_dropState != null) ...[
              const SizedBox(height: 8),
              EnsembleStudioDropBanner(state: _dropState!),
            ],
            const SizedBox(height: 10),
            _buildPadsRow(),
            const SizedBox(height: 12),
            _buildSequencerGrid(),
            const SizedBox(height: 12),
            _buildFooterActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBar(ThemeData theme) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.album, color: Colors.purpleAccent, size: 20),
            const SizedBox(width: 6),
            Text(
              'Beat Sequencer Drums',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<DrumGroovePreset>(
              key: const Key('drums_preset_dropdown'),
              value: _preset,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: DrumGroovePreset.values
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _preset = val;
                    _grid = _cloneGrid(DrumsStudioEngine.presetPattern(val));
                  });
                }
              },
            ),
            DropdownButton<double>(
              key: const Key('drums_bpm_dropdown'),
              value: _bpm,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.purpleAccent, fontSize: 12),
              underline: const SizedBox.shrink(),
              items:
                  (<double>{90.0, 100.0, 110.0, 120.0, 130.0, _bpm}.toList()
                        ..sort())
                      .map(
                        (b) => DropdownMenuItem(
                          value: b,
                          child: Text('${b.round()} BPM'),
                        ),
                      )
                      .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _bpm = val);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPadsRow() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: DrumPiece.values.map((piece) {
        return ActionChip(
          key: Key('drum_pad_${piece.id}'),
          label: Text(piece.label),
          onPressed: () => _hitPiece(piece),
        );
      }).toList(),
    );
  }

  Widget _buildSequencerGrid() {
    const sequencerPieces = [
      DrumPiece.closedHiHat,
      DrumPiece.openHiHat,
      DrumPiece.snare,
      DrumPiece.kick,
    ];
    return Column(
      children: sequencerPieces.map((piece) {
        final activeSteps = _grid[piece]!;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                child: Text(
                  piece.label,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
              Expanded(
                child: Row(
                  children: List.generate(16, (step) {
                    final active = activeSteps.contains(step);
                    return Expanded(
                      child: GestureDetector(
                        key: Key('drum_step_${piece.id}_$step'),
                        onTap: () => _toggleStep(piece, step),
                        child: Container(
                          height: 22,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: active
                                ? Colors.purpleAccent
                                : (step % 4 == 0
                                      ? Colors.white12
                                      : Colors.white.withValues(alpha: 0.05)),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFooterActions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        OutlinedButton.icon(
          key: const Key('drums_render_preview_button'),
          onPressed: _renderGroovePreview,
          icon: const Icon(Icons.play_arrow, size: 16),
          label: const Text('Render Bar'),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          key: const Key('drums_export_score_button'),
          onPressed: _exportScore,
          icon: const Icon(Icons.library_music, size: 16),
          label: const Text('Export Rhythm Score'),
        ),
      ],
    );
  }
}
