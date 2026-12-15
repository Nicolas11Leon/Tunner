import '../../practice_evaluator/domain/practice_report_entity.dart';
import 'learner_profile_entity.dart';
import '../../pedagogy/domain/practice_motivation.dart';

/// Progress belonging to a single student on a shared device.
class StudentProgress {
  final LearnerProfileEntity learningStyle;
  final List<PracticeReportEntity> reports;
  final Map<String, Map<String, dynamic>> earItems;
  final Map<String, String> taskStatuses;
  final List<String> completedLessons;
  final PracticeMotivationLedger? motivation;

  const StudentProgress({
    required this.learningStyle,
    this.reports = const [],
    this.earItems = const {},
    this.taskStatuses = const {},
    this.completedLessons = const [],
    this.motivation,
  });

  Map<String, dynamic> toJson() => {
    'learningStyle': learningStyle.toJson(),
    'reports': reports.map((r) => r.toJson()).toList(),
    'earItems': earItems,
    'taskStatuses': taskStatuses,
    'completedLessons': completedLessons,
    if (motivation != null) 'motivation': motivation!.toJson(),
  };

  factory StudentProgress.fromJson(Map<String, dynamic> json) =>
      StudentProgress(
        learningStyle: LearnerProfileEntity.fromJson(
          Map<String, dynamic>.from(json['learningStyle'] as Map),
        ),
        reports: (json['reports'] as List? ?? const [])
            .map(
              (e) => PracticeReportEntity.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
        earItems: (json['earItems'] as Map? ?? const {}).map(
          (k, v) => MapEntry(k as String, Map<String, dynamic>.from(v as Map)),
        ),
        taskStatuses: Map<String, String>.from(
          json['taskStatuses'] as Map? ?? const {},
        ),
        motivation: json['motivation'] == null
            ? null
            : PracticeMotivationLedger.fromJson(
                Map<String, dynamic>.from(json['motivation'] as Map),
              ),
        completedLessons: List<String>.from(
          json['completedLessons'] as List? ?? const [],
        ),
      );
}

class StudentProfile {
  final String id;
  final String name;
  final StudentProgress progress;
  const StudentProfile(this.id, this.name, this.progress);

  StudentProfile withProgress(StudentProgress value) =>
      StudentProfile(id, name, value);
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'progress': progress.toJson(),
  };
  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final name = (json['name'] as String).trim();
    if (id.isEmpty || name.isEmpty) {
      throw const FormatException('Perfil inválido.');
    }
    return StudentProfile(
      id,
      name,
      StudentProgress.fromJson(
        Map<String, dynamic>.from(json['progress'] as Map),
      ),
    );
  }
}

class StudentLibrary {
  final String activeId;
  final List<StudentProfile> students;
  const StudentLibrary(this.activeId, this.students);

  Map<String, dynamic> toJson() => {
    'version': 1,
    'activeId': activeId,
    'students': students.map((s) => s.toJson()).toList(),
  };

  factory StudentLibrary.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const FormatException('Versión de biblioteca desconocida.');
    }
    final students = (json['students'] as List)
        .map(
          (s) => StudentProfile.fromJson(Map<String, dynamic>.from(s as Map)),
        )
        .toList();
    final active = json['activeId'] as String;
    if (students.isEmpty ||
        students.length > 32 ||
        students.map((s) => s.id).toSet().length != students.length ||
        !students.any((s) => s.id == active)) {
      throw const FormatException('Biblioteca de estudiantes inválida.');
    }
    return StudentLibrary(active, List.unmodifiable(students));
  }
}
