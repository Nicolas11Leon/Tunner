import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/music_domain/score_tree.dart';
import '../domain/score_quick_note_input_mapper.dart';

/// Compact Dorico/MuseScore-style quick note entry toolbar supporting both
/// QWERTY keyboard shortcuts and external MIDI controller note-on events.
class ScoreQuickInputBar extends StatefulWidget {
  final ScoreQuickNoteInputSession session;
  final ValueChanged<HierarchicalNote> onNoteInserted;

  const ScoreQuickInputBar({
    super.key,
    required this.session,
    required this.onNoteInserted,
  });

  @override
  State<ScoreQuickInputBar> createState() => _ScoreQuickInputBarState();
}

class _ScoreQuickInputBarState extends State<ScoreQuickInputBar> {
  void _triggerKey(String key) {
    setState(() {
      final note = widget.session.handleQwertyKey(key);
      if (note != null) {
        widget.onNoteInserted(note);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final dur in QuickInputDuration.values)
            ChoiceChip(
              label: Text('${dur.shortcutKey}:${dur.label}'),
              selected: widget.session.activeDuration == dur,
              onSelected: (_) => _triggerKey(dur.shortcutKey),
            ),
          FilterChip(
            label: const Text('. Puntillo'),
            selected: widget.session.dotted,
            onSelected: (_) => _triggerKey('.'),
          ),
          Text(
            'Oct ${widget.session.activeOctave} · Cursor ${widget.session.cursorTick}',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final pitch in const ['C', 'D', 'E', 'F', 'G', 'A', 'B', 'R'])
            OutlinedButton(
              key: ValueKey('qwerty_$pitch'),
              onPressed: () => _triggerKey(pitch),
              child: Text(pitch),
            ),
        ],
      ),
    );
  }
}
