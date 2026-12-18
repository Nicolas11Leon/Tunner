import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/interactive_fretboard_entity.dart';

/// Interactive visual fretboard allowing users to tap any open string or fret
/// to trigger clean reference-tone synthesis via the native C11 engine.
class InteractiveFretboardWidget extends StatefulWidget {
  final InteractiveFretboardModel model;
  final int? highlightedMidi;
  final ValueChanged<FretboardNotePosition>? onPlayReferenceNote;

  const InteractiveFretboardWidget({
    super.key,
    required this.model,
    this.highlightedMidi,
    this.onPlayReferenceNote,
  });

  @override
  State<InteractiveFretboardWidget> createState() =>
      _InteractiveFretboardWidgetState();
}

class _InteractiveFretboardWidgetState
    extends State<InteractiveFretboardWidget> {
  static const Set<int> _inlayFrets = {3, 5, 7, 9, 12};
  FretboardNotePosition? _selected;

  void _handleTap(FretboardNotePosition pos) {
    setState(() => _selected = pos);
    widget.onPlayReferenceNote?.call(pos);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final stringCount = widget.model.stringCount;
    final fretCount = widget.model.fretCount;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.audioVolumeOn,
                size: 16,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Diapasón Interactivo · ${widget.model.tuning.name}',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_selected != null)
                Text(
                  '${_selected!.noteName} · ${_selected!.frequencyHz.toStringAsFixed(1)} Hz',
                  style: TextStyle(
                    color: tokens.accentPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fret header row
                Row(
                  children: [
                    for (int fret = 0; fret <= fretCount; fret++)
                      SizedBox(
                        width: fret == 0 ? 44 : 40,
                        child: Center(
                          child: Text(
                            fret == 0 ? 'OPEN' : '$fret',
                            style: TextStyle(
                              color: _inlayFrets.contains(fret)
                                  ? tokens.accentPrimary
                                  : tokens.textMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                // Strings top (highest pitch) to bottom (lowest pitch)
                for (int s = stringCount - 1; s >= 0; s--)
                  Row(
                    children: [
                      for (int fret = 0; fret <= fretCount; fret++)
                        _buildCell(
                          tokens: tokens,
                          pos: widget.model.noteAt(s, fret),
                          isNut: fret == 0,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCell({
    required StudioDesignTokens tokens,
    required FretboardNotePosition pos,
    required bool isNut,
  }) {
    final isSelected = _selected == pos;
    final isDetected = widget.highlightedMidi == pos.midiNote;

    Color bg = isNut ? tokens.elevatedSurface : tokens.inputSurface;
    if (isSelected) {
      bg = tokens.accentPrimary;
    } else if (isDetected) {
      bg = tokens.accentSuccess.withValues(alpha: 0.25);
    }

    return InkWell(
      key: ValueKey('fret_s${pos.stringIndex}_f${pos.fret}'),
      onTap: () => _handleTap(pos),
      child: Container(
        width: isNut ? 44 : 40,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            right: BorderSide(
              color: isNut ? tokens.accentSecondary : tokens.borderHairline,
              width: isNut ? 2.0 : 1.0,
            ),
            bottom: BorderSide(color: tokens.borderHairline, width: 0.5),
          ),
        ),
        child: Text(
          pos.noteName,
          style: TextStyle(
            color: isSelected
                ? tokens.textOnAccent
                : (isDetected ? tokens.accentSuccess : tokens.textPrimary),
            fontSize: 10,
            fontWeight: (isNut || isSelected || isDetected)
                ? FontWeight.bold
                : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
