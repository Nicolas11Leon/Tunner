import 'package:flutter/material.dart';

import '../../../core/music_domain/score_tree.dart';
import '../domain/parsed_score_result_entity.dart';

/// Review edits live in a copied score; the input document and OMR result stay intact.
class OmrReviewDialog extends StatefulWidget {
  final ParsedScoreResult result;

  const OmrReviewDialog({super.key, required this.result});

  @override
  State<OmrReviewDialog> createState() => _OmrReviewDialogState();
}

class _OmrReviewDialogState extends State<OmrReviewDialog> {
  late HierarchicalScore _correctedScore;

  @override
  void initState() {
    super.initState();
    _correctedScore = widget.result.package.score.copyWith();
  }

  void _updateNote(int measureIndex, int noteIndex, {int? staff, int? voice}) {
    final measures = List<MeasureEntity>.of(_correctedScore.measures);
    final measure = measures[measureIndex];
    final notes = List<HierarchicalNote>.of(measure.notes);
    notes[noteIndex] = notes[noteIndex].copyWith(staff: staff, voice: voice);
    measures[measureIndex] = measure.copyWith(notes: notes);
    setState(
      () => _correctedScore = _correctedScore.copyWith(measures: measures),
    );
  }

  ParsedScoreResult _confirmedResult() => widget.result.copyWith(
    package: widget.result.package.copyWith(score: _correctedScore),
  );

  @override
  Widget build(BuildContext context) {
    final original = widget.result.package.score;
    final originalNotes = [
      for (final measure in original.measures)
        for (final note in measure.notes)
          if (!note.isRest) note,
    ];
    final correctedNotes = [
      for (final measure in _correctedScore.measures)
        for (final note in measure.notes)
          if (!note.isRest) note,
    ];
    final edits = List.generate(originalNotes.length, (i) {
      final a = originalNotes[i];
      final b = correctedNotes[i];
      return a.staff != b.staff || a.voice != b.voice;
    }).where((edited) => edited).length;

    return AlertDialog(
      title: const Text('Revisión del reconocimiento OMR'),
      content: SizedBox(
        width: 640,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.result.warnings.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(widget.result.warnings.join('\n')),
              )
            else
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Revisa o ajusta las voces y staves detectadas.'),
              ),
            Text('Notas modificadas: $edits'),
            const Divider(),
            Expanded(
              child: ListView.builder(
                itemCount: original.measures.length,
                itemBuilder: (context, measureIndex) {
                  final measure = original.measures[measureIndex];
                  return ExpansionTile(
                    title: Text('Compás ${measureIndex + 1}'),
                    children: [
                      for (
                        var noteIndex = 0;
                        noteIndex < measure.notes.length;
                        noteIndex++
                      )
                        if (!measure.notes[noteIndex].isRest)
                          _buildNoteEditor(
                            measureIndex,
                            noteIndex,
                            measure.notes[noteIndex],
                          ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar importación'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_confirmedResult()),
          child: const Text('Confirmar e importar'),
        ),
      ],
    );
  }

  Widget _buildNoteEditor(
    int measureIndex,
    int noteIndex,
    HierarchicalNote note,
  ) => ListTile(
    dense: true,
    title: Text('${note.noteName} · tick ${note.startTick}'),
    subtitle: Text('Original: staff ${note.staff}, voz ${note.voice}'),
    trailing: Wrap(
      spacing: 8,
      children: [
        DropdownButton<int>(
          key: Key('omr_staff_${measureIndex}_$noteIndex'),
          value: note.staff.clamp(1, _correctedScore.staffCount),
          items: [
            for (var staff = 1; staff <= _correctedScore.staffCount; staff++)
              DropdownMenuItem(value: staff, child: Text('Staff $staff')),
          ],
          onChanged: (value) {
            if (value != null) {
              _updateNote(measureIndex, noteIndex, staff: value);
            }
          },
        ),
        DropdownButton<int>(
          key: Key('omr_voice_${measureIndex}_$noteIndex'),
          value: note.voice.clamp(1, 4),
          items: [
            for (var voice = 1; voice <= 4; voice++)
              DropdownMenuItem(value: voice, child: Text('Voz $voice')),
          ],
          onChanged: (value) {
            if (value != null) {
              _updateNote(measureIndex, noteIndex, voice: value);
            }
          },
        ),
      ],
    ),
  );
}
