import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../domain/ensemble_instrument_studio_engine.dart';
import 'bass_garageband_studio_widget.dart';
import 'drums_garageband_studio_widget.dart';
import 'guitar_garageband_studio_widget.dart';
import 'piano_garageband_studio_widget.dart';

/// Interactive studio widget for any of the 6 extended [SimulableStudioInstrument]s
/// (`strings`, `brass`, `woodwinds`, `synthPad`, `worldPlucked`, `latinPercussion`).
class EnsembleInstrumentStudioWidget extends StatefulWidget {
  final SimulableStudioInstrument instrument;
  final ValueChanged<Float32List>? onPcmGenerated;
  final ValueChanged<List<MeasureEntity>>? onExportProgressionToScore;

  const EnsembleInstrumentStudioWidget({
    super.key,
    required this.instrument,
    this.onPcmGenerated,
    this.onExportProgressionToScore,
  });

  @override
  State<EnsembleInstrumentStudioWidget> createState() =>
      _EnsembleInstrumentStudioWidgetState();
}

class _EnsembleInstrumentStudioWidgetState
    extends State<EnsembleInstrumentStudioWidget> {
  EnsembleArticulation _articulation = EnsembleArticulation.sustained;
  String? _activeChord;
  final List<String> _progression = ['C', 'G', 'Am', 'F'];
  static const List<String> _palette = [
    'C',
    'G',
    'Am',
    'F',
    'Dm',
    'Em',
    'D',
    'A',
  ];

  void _triggerChord(String chord) {
    setState(() => _activeChord = chord);
    if (widget.onPcmGenerated != null) {
      final pcm = EnsembleInstrumentStudioEngine.synthesizePcm(
        instrument: widget.instrument,
        chordName: chord,
        articulation: _articulation,
      );
      widget.onPcmGenerated!(pcm);
    }
  }

  void _exportScore() {
    if (_progression.isEmpty) return;
    final measures = EnsembleInstrumentStudioEngine.progressionToMeasures(
      instrument: widget.instrument,
      chords: _progression,
      articulation: _articulation,
    );
    widget.onExportProgressionToScore?.call(measures);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.28)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.instrument.label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    widget.instrument.subtitle,
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                ],
              ),
              DropdownButton<EnsembleArticulation>(
                key: Key('ensemble_art_${widget.instrument.id}'),
                value: _articulation,
                dropdownColor: tokens.elevatedSurface,
                style: const TextStyle(
                  color: Colors.orangeAccent,
                  fontSize: 12,
                ),
                underline: const SizedBox.shrink(),
                items: EnsembleArticulation.values
                    .map(
                      (a) => DropdownMenuItem(value: a, child: Text(a.label)),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _articulation = val);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _palette.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final chord = _palette[idx];
                final isSelected = _activeChord == chord;
                return SizedBox(
                  width: 86,
                  child: InkWell(
                    key: Key('ensemble_strip_${widget.instrument.id}_$chord'),
                    onTap: () => _triggerChord(chord),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? tokens.hoverSurface
                            : tokens.inputSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? Colors.orangeAccent
                              : Colors.white12,
                        ),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            chord,
                            style: const TextStyle(
                              color: Colors.orangeAccent,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const Text(
                            'Tap to Play',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _progression
                        .map(
                          (c) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              label: Text(c),
                              onPressed: () => _triggerChord(c),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
              FilledButton.icon(
                key: Key('ensemble_export_${widget.instrument.id}'),
                onPressed: _exportScore,
                icon: StudioIcon(
                  StudioIconId.moduleScoreSheet,
                  size: 16,
                  color: tokens.textOnAccent,
                  tintCustomAsset: true,
                ),
                label: const Text('Export Score'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Unified GarageBand-class Multi-Instrument Studio Hub exposing 10 simulable
/// interactive studios (Guitar, Piano, Bass, Drums + 6 Ensemble/World/Synth).
class GarageBandMultiInstrumentHubWidget extends StatefulWidget {
  final ValueChanged<double>? onFrequencyTriggered;
  final ValueChanged<Float32List>? onPcmGenerated;
  final ValueChanged<List<MeasureEntity>>? onExportProgressionToScore;

  const GarageBandMultiInstrumentHubWidget({
    super.key,
    this.onFrequencyTriggered,
    this.onPcmGenerated,
    this.onExportProgressionToScore,
  });

  static const List<({String id, String label})> studioTabs = [
    (id: 'guitar', label: 'Guitar'),
    (id: 'piano', label: 'Piano'),
    (id: 'bass', label: 'Bass'),
    (id: 'drums', label: 'Drums'),
    (id: 'strings', label: 'Strings'),
    (id: 'brass', label: 'Brass'),
    (id: 'woodwinds', label: 'Woodwinds'),
    (id: 'synth_pad', label: 'Synth Pad'),
    (id: 'world_plucked', label: 'World'),
    (id: 'latin_percussion', label: 'Latin Perc'),
  ];

  @override
  State<GarageBandMultiInstrumentHubWidget> createState() =>
      _GarageBandMultiInstrumentHubWidgetState();
}

class _GarageBandMultiInstrumentHubWidgetState
    extends State<GarageBandMultiInstrumentHubWidget> {
  String _selectedStudioId = 'guitar';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: GarageBandMultiInstrumentHubWidget.studioTabs.map((tab) {
              final selected = tab.id == _selectedStudioId;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: Key('hub_tab_${tab.id}'),
                  label: Text(tab.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedStudioId = tab.id),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),
        _buildSelectedStudio(),
      ],
    );
  }

  Widget _buildSelectedStudio() {
    switch (_selectedStudioId) {
      case 'guitar':
        return GuitarGarageBandStudioWidget(
          onFrequencyTriggered: widget.onFrequencyTriggered,
          onStrumPcmGenerated: widget.onPcmGenerated,
          onExportProgressionToScore: widget.onExportProgressionToScore,
        );
      case 'piano':
        return PianoGarageBandStudioWidget(
          onFrequencyTriggered: widget.onFrequencyTriggered,
          onChordPcmGenerated: widget.onPcmGenerated,
          onExportProgressionToScore: widget.onExportProgressionToScore,
        );
      case 'bass':
        return BassGarageBandStudioWidget(
          onFrequencyTriggered: widget.onFrequencyTriggered,
          onGroovePcmGenerated: widget.onPcmGenerated,
          onExportProgressionToScore: widget.onExportProgressionToScore,
        );
      case 'drums':
        return DrumsGarageBandStudioWidget(
          onPatternPcmGenerated: widget.onPcmGenerated,
          onExportPatternToScore: widget.onExportProgressionToScore,
        );
      default:
        final inst = SimulableStudioInstrument.values.firstWhere(
          (e) => e.id == _selectedStudioId,
        );
        return EnsembleInstrumentStudioWidget(
          instrument: inst,
          onPcmGenerated: widget.onPcmGenerated,
          onExportProgressionToScore: widget.onExportProgressionToScore,
        );
    }
  }
}
