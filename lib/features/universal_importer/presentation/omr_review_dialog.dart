import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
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
    final tokens = StudioThemeScope.tokensOf(context);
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
      backgroundColor: tokens.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.borderRadiusLarge),
        side: BorderSide(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      title: Text(
        'Revisión del reconocimiento OMR',
        style: TextStyle(color: tokens.textPrimary),
      ),
      content: SizedBox(
        width: 640,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.result.warnings.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildWarningsBanner(widget.result.warnings, tokens),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Revisa o ajusta las voces y staves detectadas.',
                  style: TextStyle(color: tokens.textSecondary),
                ),
              ),
            Text(
              'Notas modificadas: $edits',
              style: TextStyle(
                color: edits > 0 ? tokens.accentPrimary : tokens.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Divider(color: tokens.borderHairline),
            Expanded(
              child: ListView.builder(
                itemCount: _correctedScore.measures.length,
                itemBuilder: (context, measureIndex) {
                  final originalMeasure = original.measures[measureIndex];
                  final correctedMeasure =
                      _correctedScore.measures[measureIndex];
                  return ExpansionTile(
                    key: ValueKey<String>('omr_measure_$measureIndex'),
                    title: Text(
                      'Compás ${measureIndex + 1}',
                      style: TextStyle(color: tokens.textPrimary),
                    ),
                    iconColor: tokens.textSecondary,
                    collapsedIconColor: tokens.textSecondary,
                    children: [
                      for (
                        var noteIndex = 0;
                        noteIndex < correctedMeasure.notes.length;
                        noteIndex++
                      )
                        if (!correctedMeasure.notes[noteIndex].isRest)
                          _buildNoteEditor(
                            measureIndex,
                            noteIndex,
                            correctedMeasure.notes[noteIndex],
                            originalMeasure.notes[noteIndex],
                            tokens,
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
          child: Text(
            'Cancelar importación',
            style: TextStyle(color: tokens.textSecondary),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: tokens.accentPrimary,
            foregroundColor: tokens.textOnAccent,
          ),
          onPressed: () => Navigator.of(context).pop(_confirmedResult()),
          child: const Text('Confirmar e importar'),
        ),
      ],
    );
  }

  Widget _buildWarningsBanner(
    List<String> warnings,
    StudioDesignTokens tokens,
  ) {
    final headerText = warnings.length == 1
        ? '1 advertencia de reconocimiento'
        : '${warnings.length} advertencias de reconocimiento';
    return Container(
      key: const Key('omr_warnings_banner'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.accentWarning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(tokens.radiusMedium),
        border: Border.all(
          color: tokens.accentWarning.withValues(alpha: 0.45),
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.uiWarning,
                size: 18,
                color: tokens.accentWarning,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 6),
              Text(
                headerText,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 120),
            child: SingleChildScrollView(
              key: const Key('omr_warnings_scroll'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final warning in warnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '• ',
                            style: TextStyle(
                              color: tokens.accentWarning,
                              fontSize: 12,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              warning,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoteEditor(
    int measureIndex,
    int noteIndex,
    HierarchicalNote note,
    HierarchicalNote originalNote,
    StudioDesignTokens tokens,
  ) {
    final maxStaff = _correctedScore.staffCount < 1
        ? 1
        : _correctedScore.staffCount;
    final isEdited =
        note.staff != originalNote.staff || note.voice != originalNote.voice;
    return ListTile(
      dense: true,
      title: Text(
        '${note.noteName} · tick ${note.startTick}',
        style: TextStyle(color: tokens.textPrimary),
      ),
      subtitle: Text(
        'Original: staff ${originalNote.staff}, voz ${originalNote.voice}',
        style: TextStyle(
          color: isEdited ? tokens.accentPrimary : tokens.textSecondary,
        ),
      ),
      trailing: Wrap(
        spacing: 8,
        children: [
          DropdownButton<int>(
            key: Key('omr_staff_${measureIndex}_$noteIndex'),
            value: note.staff.clamp(1, maxStaff),
            dropdownColor: tokens.elevatedSurface,
            style: TextStyle(color: tokens.textPrimary),
            iconEnabledColor: tokens.textSecondary,
            underline: Container(
              height: tokens.borderWidth,
              color: tokens.borderHairline,
            ),
            items: [
              for (var staff = 1; staff <= maxStaff; staff++)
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
            dropdownColor: tokens.elevatedSurface,
            style: TextStyle(color: tokens.textPrimary),
            iconEnabledColor: tokens.textSecondary,
            underline: Container(
              height: tokens.borderWidth,
              color: tokens.borderHairline,
            ),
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
}
