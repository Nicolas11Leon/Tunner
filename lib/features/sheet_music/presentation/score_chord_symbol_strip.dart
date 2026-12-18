import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/score_chord_symbol_entity.dart';

/// Editable American chord-symbol strip rendered above the staff.
class ScoreChordSymbolStrip extends StatelessWidget {
  final List<ScoreChordSymbol> chords;
  final ValueChanged<ScoreChordSymbol>? onChordUpdated;

  const ScoreChordSymbolStrip({
    super.key,
    required this.chords,
    this.onChordUpdated,
  });

  Future<void> _editChord(BuildContext context, ScoreChordSymbol chord) async {
    final updatedText = await showDialog<String>(
      context: context,
      builder: (_) => _ChordEditDialog(initialText: chord.displayText),
    );
    if (updatedText == null) return;
    final parsed = ScoreChordSymbol.tryParse(
      updatedText,
      id: chord.id,
      measureIndex: chord.measureIndex,
      subTick: chord.subTick,
    );
    if (parsed != null) {
      onChordUpdated?.call(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final chord in chords)
          ActionChip(
            key: ValueKey('chord_${chord.id}'),
            backgroundColor: tokens.elevatedSurface,
            side: BorderSide(color: tokens.borderSubtle),
            label: Text(
              chord.displayText,
              style: TextStyle(
                color: tokens.accentPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            onPressed: () => _editChord(context, chord),
          ),
      ],
    );
  }
}

class _ChordEditDialog extends StatefulWidget {
  final String initialText;

  const _ChordEditDialog({required this.initialText});

  @override
  State<_ChordEditDialog> createState() => _ChordEditDialogState();
}

class _ChordEditDialogState extends State<_ChordEditDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar Cifrado'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Ej. Cmaj7, F#m7, Bb/D'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
