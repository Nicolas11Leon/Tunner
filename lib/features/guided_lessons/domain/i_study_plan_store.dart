import 'guided_lesson_entity.dart';
import 'study_plan.dart';

abstract interface class IStudyPlanStore {
  List<StudyPlan> get plans;
  Iterable<GuidedLessonEntity> get importedLessons;
  Future<void> load();
  Future<String> exportCatalog(List<GuidedLessonEntity> lessons);
  Future<String> exportPlan(StudyPlan plan);
  Future<StudyPlan?> importFile();
}
