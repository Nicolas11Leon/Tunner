part of 'guided_lessons_modal.dart';

class _LessonCatalogListView extends StatelessWidget {
  final TunerViewModel viewModel;
  final TunnerThemePalette palette;

  const _LessonCatalogListView({
    required this.viewModel,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final lessons = viewModel.availableGuidedLessons;
    final activeInstrument = viewModel.activeInstrument;

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      itemCount: lessons.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return StudyPlanControls(viewModel: viewModel);
        }
        if (index == 1) {
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: palette.secondaryAccent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: palette.secondaryAccent.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                StudioIcon(
                  StudioIconId.moduleTuner,
                  size: 20,
                  color: palette.secondaryAccent,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Lecciones adaptadas automáticamente a ${activeInstrument.name} (Tesitura: ${activeInstrument.family.displayName}, ${activeInstrument.key.displayName}).',
                    style: TextStyle(
                      color: palette.textColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final lesson = lessons[index - 2];
        final difficultyLabel = _difficultyLabel(lesson.difficulty);
        final difficultyColor = _difficultyColor(lesson.difficulty, palette);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: palette.cardBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: palette.staffLinesColor.withValues(alpha: 0.2),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: difficultyColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        difficultyLabel,
                        style: TextStyle(
                          color: difficultyColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      '${lesson.totalSteps} pasos',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  lesson.title,
                  style: TextStyle(
                    color: palette.textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  lesson.description,
                  style: TextStyle(
                    color: palette.textMutedColor,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 12),

                // Resumen de notas en chips
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: lesson.steps.map((s) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.staffLinesColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${s.targetNoteName} (${s.targetDurationSeconds.toStringAsFixed(0)}s)',
                        style: TextStyle(
                          color: palette.textColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                // Botón Iniciar
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('start_lesson_${lesson.id}'),
                    onPressed: () {
                      viewModel.startGuidedLesson(lesson);
                    },
                    icon: const StudioIcon(
                      StudioIconId.transportPlay,
                      size: 16,
                      tintCustomAsset: true,
                    ),
                    label: const Text('Comenzar Lección'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.primaryAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _difficultyLabel(String diff) {
    return diff;
  }

  Color _difficultyColor(String diff, TunnerThemePalette palette) {
    switch (diff.toLowerCase()) {
      case 'principiante':
        return palette.correctPitchColor;
      case 'intermedio':
        return palette.secondaryAccent;
      case 'avanzado':
      default:
        return palette.primaryAccent;
    }
  }
}
