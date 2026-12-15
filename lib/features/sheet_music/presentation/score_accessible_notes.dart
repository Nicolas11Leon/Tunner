import 'package:flutter/widgets.dart';

import 'real_sheet_music_painter.dart';

import '../../../core/music_domain/score_tree.dart';

/// Exposes the current measure as an adjustable control for screen readers.
class ScoreAccessibleNotes extends StatelessWidget {
  const ScoreAccessibleNotes({
    super.key,
    required this.notes,
    required this.measureIndex,
    required this.ticksPerQuarter,
    required this.selectedIndex,
    required this.onSelect,
    required this.child,
  });

  final List<HierarchicalNote> notes;
  final int measureIndex;
  final int ticksPerQuarter;
  final int? selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget child;

  String _description(int index) {
    final note = notes[index];
    final name = note.isRest ? 'Silencio' : note.noteName;
    final beats = ticksPerQuarter > 0
        ? note.durationTicks / ticksPerQuarter
        : 0.0;
    final duration = beats == beats.roundToDouble()
        ? beats.toInt().toString()
        : beats.toStringAsFixed(2);
    return '${index + 1} de ${notes.length}: $name, $duration pulsos, voz ${note.voice}';
  }

  @override
  Widget build(BuildContext context) {
    final index = notes.isEmpty
        ? 0
        : (selectedIndex ?? 0).clamp(0, notes.length - 1);
    final previous = notes.isNotEmpty && index > 0;
    final next = notes.isNotEmpty && index < notes.length - 1;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: 'Partitura, compás ${measureIndex + 1}',
      value: notes.isEmpty ? 'Sin notas' : _description(index),
      increasedValue: next ? _description(index + 1) : null,
      decreasedValue: previous ? _description(index - 1) : null,
      onIncrease: next ? () => onSelect(index + 1) : null,
      onDecrease: previous ? () => onSelect(index - 1) : null,
      onTap: notes.isEmpty ? null : () => onSelect(index),
      child: child,
    );
  }
}

/// Static score layer with the same note data exposed to accessibility services.
class AccessibleScorePaint extends StatelessWidget {
  const AccessibleScorePaint({
    super.key,
    required this.painter,
    required this.size,
    required this.onSelect,
  });
  final RealSheetMusicPainter painter;
  final Size size;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => ScoreAccessibleNotes(
    notes: painter.notes,
    measureIndex: painter.measureIndex,
    ticksPerQuarter: painter.ticksPerQuarter,
    selectedIndex: painter.selectedNoteIndex,
    onSelect: onSelect,
    child: RepaintBoundary(
      child: CustomPaint(painter: painter, size: size),
    ),
  );
}
