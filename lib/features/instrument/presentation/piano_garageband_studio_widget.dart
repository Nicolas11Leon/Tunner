import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_theme_provider.dart';
import '../../../core/drag_drop/application/studio_drag_drop_router.dart';
import '../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';

import '../../sheet_music/domain/score_tree.dart';
import '../domain/piano_studio_engine.dart';
import 'ensemble_studio_drop_helper.dart';

/// Interactive GarageBand-style Smart Piano studio widget.
///
/// Features vertical chord strips with left-hand bass / right-hand chord zones,
/// chord inversion selector, octave selector (`2..6`), accompaniment pattern
/// selector, progression queue, and Grand Staff [MeasureEntity] export.
class PianoGarageBandStudioWidget extends StatefulWidget {
  static const String studioId = 'piano';

  final ValueChanged<double>? onFrequencyTriggered;
  final ValueChanged<Float32List>? onChordPcmGenerated;
  final ValueChanged<List<MeasureEntity>>? onExportProgressionToScore;
  final ValueChanged<EnsembleStudioDropState>? onWorkDropped;
  final StudioDragDropRouter? dropRouter;
  final StudioDragSessionController? dragSessionController;
  final List<String> initialChordPalette;

  const PianoGarageBandStudioWidget({
    super.key,
    this.onFrequencyTriggered,
    this.onChordPcmGenerated,
    this.onExportProgressionToScore,
    this.onWorkDropped,
    this.dropRouter,
    this.dragSessionController,
    this.initialChordPalette = const [
      'C',
      'G',
      'Am',
      'F',
      'Dm',
      'Em',
      'Cmaj7',
      'G7',
    ],
  });

  @override
  State<PianoGarageBandStudioWidget> createState() =>
      _PianoGarageBandStudioWidgetState();
}

class _PianoGarageBandStudioWidgetState
    extends State<PianoGarageBandStudioWidget> {
  PianoChordInversion _inversion = PianoChordInversion.root;
  PianoCompPattern _pattern = PianoCompPattern.blockChord;
  int _baseOctave = 4;
  String? _activeChord;
  final List<String> _progression = ['C', 'G', 'Am', 'F'];
  EnsembleStudioDropState? _dropState;

  Future<StudioDropExecutionResult> _handleDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final nextState = EnsembleStudioDropHelper.parsePayload(
      studioId: PianoGarageBandStudioWidget.studioId,
      payload: payload,
      fallbackBpm: _dropState?.bpm ?? 110.0,
      fallbackMeter: _dropState?.meter ?? '4/4',
    );
    setState(() {
      _dropState = nextState;
      if (!nextState.isBackingTrack && nextState.chords.isNotEmpty) {
        if (action.actionId == 'append_ensemble_part') {
          _progression.addAll(nextState.chords);
        } else {
          _progression
            ..clear()
            ..addAll(nextState.chords);
        }
      }
    });
    widget.onWorkDropped?.call(nextState);
    return EnsembleStudioDropHelper.buildExecutionResult(
      studioLabel: 'Smart Piano Studio',
      state: nextState,
      action: action,
    );
  }

  void _playChord(String chordName, {bool includeBassHand = true}) {
    setState(() => _activeChord = chordName);

    final notes = PianoStudioEngine.resolveChordNotes(
      chordName,
      baseOctave: _baseOctave,
      inversion: _inversion,
    );
    for (final note in notes) {
      if (!includeBassHand && note.staff == 2) continue;
      widget.onFrequencyTriggered?.call(note.frequencyHz);
    }

    if (widget.onChordPcmGenerated != null) {
      final pcm = PianoStudioEngine.synthesizeChordPcm(
        chordName: chordName,
        baseOctave: _baseOctave,
        inversion: _inversion,
        includeBassHand: includeBassHand,
      );
      widget.onChordPcmGenerated!(pcm);
    }
  }

  void _exportScore() {
    if (_progression.isEmpty) return;
    final measures = PianoStudioEngine.progressionToMeasures(
      chords: _progression,
      baseOctave: _baseOctave,
      inversion: _inversion,
      pattern: _pattern,
    );
    widget.onExportProgressionToScore?.call(measures);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StudioDropZoneOverlay(
      descriptor: EnsembleStudioDropHelper.descriptorFor(
        studioId: PianoGarageBandStudioWidget.studioId,
        studioLabel: 'Smart Piano Studio',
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
            color: Colors.lightBlueAccent.withValues(alpha: 0.28),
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
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.initialChordPalette.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final chord = widget.initialChordPalette[idx];
                  final isSelected = _activeChord == chord;
                  return _PianoStripCard(
                    key: Key('piano_strip_$chord'),
                    chordName: chord,
                    isSelected: isSelected,
                    onTapFull: () => _playChord(chord, includeBassHand: true),
                    onTapTrebleOnly: () =>
                        _playChord(chord, includeBassHand: false),
                    onAddToProgression: () =>
                        setState(() => _progression.add(chord)),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            _buildProgressionBar(),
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
            const Icon(Icons.piano, color: Colors.lightBlueAccent, size: 20),
            const SizedBox(width: 6),
            Text(
              'Smart Piano Studio',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<PianoChordInversion>(
              key: const Key('piano_inversion_dropdown'),
              value: _inversion,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: PianoChordInversion.values
                  .map((v) => DropdownMenuItem(value: v, child: Text(v.label)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _inversion = val);
              },
            ),
            DropdownButton<int>(
              key: const Key('piano_octave_dropdown'),
              value: _baseOctave,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(
                color: Colors.lightBlueAccent,
                fontSize: 12,
              ),
              underline: const SizedBox.shrink(),
              items: [2, 3, 4, 5, 6]
                  .map((o) => DropdownMenuItem(value: o, child: Text('Oct $o')))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _baseOctave = val);
              },
            ),
            DropdownButton<PianoCompPattern>(
              key: const Key('piano_pattern_dropdown'),
              value: _pattern,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: PianoCompPattern.values
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _pattern = val);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProgressionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: StudioThemeScope.tokensOf(context).inputSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          const Text(
            'Progression:',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(_progression.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InputChip(
                      label: Text(_progression[i]),
                      onPressed: () => _playChord(_progression[i]),
                      onDeleted: () => setState(() => _progression.removeAt(i)),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('piano_export_score_button'),
            onPressed: _progression.isEmpty ? null : _exportScore,
            icon: const Icon(Icons.library_music, size: 16),
            label: const Text('Export Grand Staff'),
          ),
        ],
      ),
    );
  }
}

class _PianoStripCard extends StatelessWidget {
  final String chordName;
  final bool isSelected;
  final VoidCallback onTapFull;
  final VoidCallback onTapTrebleOnly;
  final VoidCallback onAddToProgression;

  const _PianoStripCard({
    super.key,
    required this.chordName,
    required this.isSelected,
    required this.onTapFull,
    required this.onTapTrebleOnly,
    required this.onAddToProgression,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? StudioThemeScope.tokensOf(context).hoverSurface
              : StudioThemeScope.tokensOf(context).inputSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? Colors.lightBlueAccent : Colors.white12,
            width: isSelected ? 1.6 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      chordName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.lightBlueAccent,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  InkWell(
                    key: Key('add_piano_chord_$chordName'),
                    onTap: onAddToProgression,
                    child: const Icon(
                      Icons.add_circle_outline,
                      color: Colors.white60,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InkWell(
                key: Key('piano_treble_$chordName'),
                onTap: onTapTrebleOnly,
                child: Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'RH Chord',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                key: Key('piano_full_$chordName'),
                onTap: onTapFull,
                child: Container(
                  margin: const EdgeInsets.fromLTRB(6, 3, 6, 6),
                  decoration: BoxDecoration(
                    color: Colors.lightBlueAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'LH + RH',
                    style: TextStyle(
                      color: Colors.lightBlueAccent,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
