import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../core/design_system/studio_theme_provider.dart';
import '../../../core/drag_drop/application/studio_drag_drop_router.dart';
import '../../../core/drag_drop/application/studio_drag_session_controller.dart';
import '../../../core/drag_drop/domain/studio_drag_payload.dart';
import '../../../core/drag_drop/domain/studio_drop_action.dart';
import '../../../core/drag_drop/presentation/studio_drop_zone_overlay.dart';

import '../../sheet_music/domain/score_tree.dart';
import '../domain/guitar_studio_engine.dart';
import '../domain/universal_instrument_definition.dart';
import 'ensemble_studio_drop_helper.dart';
import 'fretboard_tactile_widget.dart';

/// Interactive GarageBand-style "My Guitar" studio widget.
///
/// Features vertical chord strips with tap and vertical-drag strumming across
/// 6 string bands, alternate tunings, capo transposition (`0..7`), strum/arpeggio
/// pattern selection, toggle to [FretboardTactileWidget], and one-tap export
/// of chord progressions to Tunner's [MeasureEntity] score tree.
class GuitarGarageBandStudioWidget extends StatefulWidget {
  static const String studioId = 'guitar';

  final UniversalInstrumentDefinition? fretboardInstrument;
  final ValueChanged<double>? onFrequencyTriggered;
  final ValueChanged<Float32List>? onStrumPcmGenerated;
  final ValueChanged<List<MeasureEntity>>? onExportProgressionToScore;
  final ValueChanged<EnsembleStudioDropState>? onWorkDropped;
  final StudioDragDropRouter? dropRouter;
  final StudioDragSessionController? dragSessionController;
  final List<String> initialChordPalette;

  const GuitarGarageBandStudioWidget({
    super.key,
    this.fretboardInstrument,
    this.onFrequencyTriggered,
    this.onStrumPcmGenerated,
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
  State<GuitarGarageBandStudioWidget> createState() =>
      _GuitarGarageBandStudioWidgetState();
}

class _GuitarGarageBandStudioWidgetState
    extends State<GuitarGarageBandStudioWidget> {
  GuitarTuning _tuning = GuitarTuning.standard;
  GuitarStrumPattern _pattern = GuitarStrumPattern.downStrum;
  int _capo = 0;
  bool _showFretboard = false;
  String? _activeChord;
  int? _activeBandIndex;
  final List<String> _progression = ['C', 'G', 'Am', 'F'];
  EnsembleStudioDropState? _dropState;

  Future<StudioDropExecutionResult> _handleDrop(
    StudioDragPayload payload,
    StudioDropAction action,
    StudioDropModifier modifier,
  ) async {
    final nextState = EnsembleStudioDropHelper.parsePayload(
      studioId: GuitarGarageBandStudioWidget.studioId,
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
      studioLabel: 'My Guitar Studio',
      state: nextState,
      action: action,
    );
  }

  void _triggerFullStrum(String chordName, {bool upstroke = false}) {
    setState(() {
      _activeChord = chordName;
    });

    final notes = GuitarStudioEngine.resolveChordNotes(
      chordName,
      tuning: _tuning,
      capo: _capo,
    );
    final ordered = upstroke ? notes.reversed : notes;
    for (final note in ordered) {
      widget.onFrequencyTriggered?.call(note.frequencyHz);
    }

    if (widget.onStrumPcmGenerated != null) {
      final pcm = GuitarStudioEngine.synthesizeStrumPcm(
        chordName: chordName,
        tuning: _tuning,
        capo: _capo,
        upstroke: upstroke,
      );
      widget.onStrumPcmGenerated!(pcm);
    }
  }

  void _triggerSingleBand(String chordName, int bandIndex, int bandCount) {
    if (_activeChord == chordName && _activeBandIndex == bandIndex) return;
    final notes = GuitarStudioEngine.resolveChordNotes(
      chordName,
      tuning: _tuning,
      capo: _capo,
    );
    if (notes.isEmpty) return;
    final noteIdx = bandIndex.clamp(0, notes.length - 1);
    setState(() {
      _activeChord = chordName;
      _activeBandIndex = bandIndex;
    });
    widget.onFrequencyTriggered?.call(notes[noteIdx].frequencyHz);
  }

  void _exportScore() {
    if (_progression.isEmpty) return;
    final measures = GuitarStudioEngine.progressionToMeasures(
      chords: _progression,
      tuning: _tuning,
      capo: _capo,
      pattern: _pattern,
    );
    widget.onExportProgressionToScore?.call(measures);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StudioDropZoneOverlay(
      descriptor: EnsembleStudioDropHelper.descriptorFor(
        studioId: GuitarGarageBandStudioWidget.studioId,
        studioLabel: 'My Guitar Studio',
      ),
      router: widget.dropRouter,
      sessionController: widget.dragSessionController,
      borderRadius: BorderRadius.circular(14),
      onDrop: _handleDrop,
      child: Container(
        decoration: BoxDecoration(
          color: StudioThemeScope.tokensOf(context).panelBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.28)),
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
            if (_showFretboard) _buildFretboardView() else _buildChordStrips(),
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
            const Icon(Icons.music_note, color: Colors.amberAccent, size: 20),
            const SizedBox(width: 6),
            Text(
              'My Guitar Studio',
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
            DropdownButton<GuitarTuning>(
              key: const Key('guitar_tuning_dropdown'),
              value: _tuning,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: GuitarTuning.values
                  .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _tuning = val);
              },
            ),
            DropdownButton<int>(
              key: const Key('guitar_capo_dropdown'),
              value: _capo,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.amberAccent, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: List.generate(
                8,
                (i) => DropdownMenuItem(value: i, child: Text('Capo $i')),
              ),
              onChanged: (val) {
                if (val != null) setState(() => _capo = val);
              },
            ),
            DropdownButton<GuitarStrumPattern>(
              key: const Key('guitar_pattern_dropdown'),
              value: _pattern,
              dropdownColor: StudioThemeScope.tokensOf(context).elevatedSurface,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
              underline: const SizedBox.shrink(),
              items: GuitarStrumPattern.values
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _pattern = val);
              },
            ),
            SegmentedButton<bool>(
              key: const Key('guitar_mode_toggle'),
              segments: const [
                ButtonSegment<bool>(value: false, label: Text('Chords')),
                ButtonSegment<bool>(value: true, label: Text('Fretboard')),
              ],
              selected: {_showFretboard},
              onSelectionChanged: (sel) {
                setState(() => _showFretboard = sel.first);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildChordStrips() {
    return SizedBox(
      height: 220,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: widget.initialChordPalette.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final chord = widget.initialChordPalette[index];
          final isSelected = _activeChord == chord;
          return _ChordStripCard(
            key: Key('chord_strip_$chord'),
            chordName: chord,
            isSelected: isSelected,
            activeBandIndex: isSelected ? _activeBandIndex : null,
            onTapStrum: () => _triggerFullStrum(
              chord,
              upstroke: _pattern == GuitarStrumPattern.upStrum,
            ),
            onBandStrum: (bandIdx, count) =>
                _triggerSingleBand(chord, bandIdx, count),
            onAddToProgression: () {
              setState(() => _progression.add(chord));
            },
          );
        },
      ),
    );
  }

  Widget _buildFretboardView() {
    if (widget.fretboardInstrument != null) {
      return SizedBox(
        height: 220,
        child: FretboardTactileWidget(
          instrument: widget.fretboardInstrument!,
          onNoteTriggered: widget.onFrequencyTriggered,
        ),
      );
    }

    return Container(
      height: 220,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: StudioThemeScope.tokensOf(context).elevatedSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Fretboard View (${_tuning.label}, Capo $_capo)',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: List.generate(6, (idx) {
              final midi = _tuning.openMidiNotes[idx] + _capo;
              final name = GuitarStudioEngine.midiToNoteName(midi);
              final freq = GuitarStudioEngine.midiToFrequency(midi);
              return ActionChip(
                label: Text('S${6 - idx}: $name'),
                onPressed: () => widget.onFrequencyTriggered?.call(freq),
              );
            }),
          ),
        ],
      ),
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
                      onPressed: () => _triggerFullStrum(_progression[i]),
                      onDeleted: () {
                        setState(() => _progression.removeAt(i));
                      },
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('guitar_export_score_button'),
            onPressed: _progression.isEmpty ? null : _exportScore,
            icon: const Icon(Icons.library_music, size: 16),
            label: const Text('Export Score'),
          ),
        ],
      ),
    );
  }
}

class _ChordStripCard extends StatelessWidget {
  final String chordName;
  final bool isSelected;
  final int? activeBandIndex;
  final VoidCallback onTapStrum;
  final void Function(int bandIndex, int bandCount) onBandStrum;
  final VoidCallback onAddToProgression;

  const _ChordStripCard({
    super.key,
    required this.chordName,
    required this.isSelected,
    required this.activeBandIndex,
    required this.onTapStrum,
    required this.onBandStrum,
    required this.onAddToProgression,
  });

  static const int _bandCount = 6;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 92,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isSelected
                ? [
                    StudioThemeScope.tokensOf(context).hoverSurface,
                    StudioThemeScope.tokensOf(context).elevatedSurface,
                  ]
                : [
                    StudioThemeScope.tokensOf(context).elevatedSurface,
                    StudioThemeScope.tokensOf(context).inputSurface,
                  ],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? Colors.amberAccent : Colors.white12,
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
                      color: Colors.amberAccent,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  InkWell(
                    key: Key('add_chord_$chordName'),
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
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTapStrum,
                    onVerticalDragUpdate: (details) {
                      final dy = details.localPosition.dy.clamp(
                        0.0,
                        constraints.maxHeight - 1,
                      );
                      final band = ((dy / constraints.maxHeight) * _bandCount)
                          .floor();
                      onBandStrum(band.clamp(0, _bandCount - 1), _bandCount);
                    },
                    child: Column(
                      children: List.generate(_bandCount, (bandIdx) {
                        final lit = activeBandIndex == bandIdx;
                        return Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: lit
                                  ? Colors.amberAccent.withValues(alpha: 0.4)
                                  : Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              height: 1.5 + (bandIdx == 0 ? 1.2 : 0),
                              color: lit
                                  ? Colors.amberAccent
                                  : Colors.amber.withValues(alpha: 0.45),
                            ),
                          ),
                        );
                      }),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
