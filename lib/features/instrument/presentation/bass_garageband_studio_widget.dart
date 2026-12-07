import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_theme_provider.dart';
import '../../../core/drag_drop/application/studio_drag_drop_router.dart';
import '../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';

import '../../sheet_music/domain/score_tree.dart';
import '../domain/bass_studio_engine.dart';
import 'ensemble_studio_drop_helper.dart';

/// Interactive GarageBand-style Smart Bass studio widget.
///
/// Features vertical chord strips with Root / Fifth / Octave trigger zones,
/// 4-string / Drop D / 5-string tuning selector, groove pattern selector,
/// offline bass PCM generation, and bass-clef [MeasureEntity] export.
class BassGarageBandStudioWidget extends StatefulWidget {
  static const String studioId = 'bass';

  final ValueChanged<double>? onFrequencyTriggered;
  final ValueChanged<Float32List>? onGroovePcmGenerated;
  final ValueChanged<List<MeasureEntity>>? onExportProgressionToScore;
  final ValueChanged<EnsembleStudioDropState>? onWorkDropped;
  final StudioDragDropRouter? dropRouter;
  final StudioDragSessionController? dragSessionController;
  final List<String> initialChordPalette;

  const BassGarageBandStudioWidget({
    super.key,
    this.onFrequencyTriggered,
    this.onGroovePcmGenerated,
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
      'D',
      'A',
    ],
  });

  @override
  State<BassGarageBandStudioWidget> createState() =>
      _BassGarageBandStudioWidgetState();
}

class _BassGarageBandStudioWidgetState
    extends State<BassGarageBandStudioWidget> {
  BassTuning _tuning = BassTuning.standard4;
  BassGroovePattern _pattern = BassGroovePattern.rootEighths;
  String? _activeChord;
  final List<String> _progression = ['C', 'G', 'Am', 'F'];
  EnsembleStudioDropState? _dropState;

  Future<StudioDropExecutionResult> _handleDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final nextState = EnsembleStudioDropHelper.parsePayload(
      studioId: BassGarageBandStudioWidget.studioId,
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
      studioLabel: 'Smart Bass Studio',
      state: nextState,
      action: action,
    );
  }

  void _triggerNote(String chordName, int noteIndex) {
    setState(() => _activeChord = chordName);
    final notes = BassStudioEngine.resolveChordBassNotes(
      chordName,
      tuning: _tuning,
    );
    final target = notes[noteIndex.clamp(0, notes.length - 1)];
    widget.onFrequencyTriggered?.call(target.frequencyHz);

    if (widget.onGroovePcmGenerated != null) {
      final pcm = BassStudioEngine.synthesizeGroovePcm(
        chordName: chordName,
        tuning: _tuning,
        pattern: _pattern,
      );
      widget.onGroovePcmGenerated!(pcm);
    }
  }

  void _exportScore() {
    if (_progression.isEmpty) return;
    final measures = BassStudioEngine.progressionToMeasures(
      chords: _progression,
      tuning: _tuning,
      pattern: _pattern,
    );
    widget.onExportProgressionToScore?.call(measures);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StudioDropZoneOverlay(
      descriptor: EnsembleStudioDropHelper.descriptorFor(
        studioId: BassGarageBandStudioWidget.studioId,
        studioLabel: 'Smart Bass Studio',
      ),
      router: widget.dropRouter,
      sessionController: widget.dragSessionController,
      borderRadius: BorderRadius.circular(14),
      onDrop: _handleDrop,
      child: Container(
        decoration: BoxDecoration(
          color: StudioThemeScope.tokensOf(context).panelBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.tealAccent.withValues(alpha: 0.28)),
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
                  return _BassStripCard(
                    key: Key('bass_strip_$chord'),
                    chordName: chord,
                    isSelected: isSelected,
                    onTapRoot: () => _triggerNote(chord, 0),
                    onTapFifth: () => _triggerNote(chord, 2),
                    onTapOctave: () => _triggerNote(chord, 3),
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
            const Icon(Icons.graphic_eq, color: Colors.tealAccent, size: 20),
            const SizedBox(width: 6),
            Text(
              'Smart Bass Studio',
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
          children: [
            DropdownButton<BassTuning>(
              key: const Key('bass_tuning_dropdown'),
              value: _tuning,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: BassTuning.values
                  .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _tuning = val);
              },
            ),
            DropdownButton<BassGroovePattern>(
              key: const Key('bass_pattern_dropdown'),
              value: _pattern,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.tealAccent, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: BassGroovePattern.values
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
            'Bassline:',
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
                      onPressed: () => _triggerNote(_progression[i], 0),
                      onDeleted: () => setState(() => _progression.removeAt(i)),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('bass_export_score_button'),
            onPressed: _progression.isEmpty ? null : _exportScore,
            icon: const Icon(Icons.library_music, size: 16),
            label: const Text('Export Bass Clef'),
          ),
        ],
      ),
    );
  }
}

class _BassStripCard extends StatelessWidget {
  final String chordName;
  final bool isSelected;
  final VoidCallback onTapRoot;
  final VoidCallback onTapFifth;
  final VoidCallback onTapOctave;
  final VoidCallback onAddToProgression;

  const _BassStripCard({
    super.key,
    required this.chordName,
    required this.isSelected,
    required this.onTapRoot,
    required this.onTapFifth,
    required this.onTapOctave,
    required this.onAddToProgression,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 92,
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? StudioThemeScope.tokensOf(context).hoverSurface
              : StudioThemeScope.tokensOf(context).inputSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? Colors.tealAccent : Colors.white12,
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
                  Text(
                    chordName,
                    style: const TextStyle(
                      color: Colors.tealAccent,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  InkWell(
                    key: Key('add_bass_chord_$chordName'),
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
            _zoneButton('Octave', Key('bass_oct_$chordName'), onTapOctave),
            _zoneButton('Fifth', Key('bass_5th_$chordName'), onTapFifth),
            _zoneButton(
              'Root',
              Key('bass_root_$chordName'),
              onTapRoot,
              highlight: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _zoneButton(
    String label,
    Key buttonKey,
    VoidCallback onTap, {
    bool highlight = false,
  }) {
    return Expanded(
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: highlight
                ? Colors.tealAccent.withValues(alpha: 0.16)
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(5),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: highlight ? Colors.tealAccent : Colors.white70,
              fontSize: 11,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
