import 'dart:convert';

import '../../guided_lessons/domain/guided_lesson_entity.dart';

/// Plan autocontenido para compartir lecciones sin conexión.
class StudyPlan {
  final String id;
  final String title;
  final List<GuidedLessonEntity> lessons;

  const StudyPlan({
    required this.id,
    required this.title,
    required this.lessons,
  });
}

/// Esquema versionado. Los límites acotan el trabajo de documentos externos.
class StudyPlanCodec {
  const StudyPlanCodec();
  static const maxBytes = 1024 * 1024;
  static const maxLessons = 64;
  static const maxStepsPerLesson = 256;

  String encode(StudyPlan plan) {
    final text = jsonEncode({
      'format': 'tunner-study-plan',
      'version': 1,
      'id': plan.id,
      'title': plan.title,
      'lessons': plan.lessons.map((lesson) => lesson.toJson()).toList(),
    });
    decode(text);
    return text;
  }

  StudyPlan decode(String text) {
    if (utf8.encode(text).length > maxBytes) {
      throw const FormatException('El plan supera el tamaño permitido.');
    }
    final raw = jsonDecode(text);
    if (raw is! Map<String, dynamic> ||
        raw['format'] != 'tunner-study-plan' ||
        raw['version'] != 1) {
      throw const FormatException('Formato o versión de plan desconocidos.');
    }
    String requiredString(Object? value, String field, {int max = 512}) {
      if (value is! String || value.trim().isEmpty || value.length > max) {
        throw FormatException('Campo inválido: $field.');
      }
      return value;
    }

    final id = requiredString(raw['id'], 'id', max: 128);
    final title = requiredString(raw['title'], 'title', max: 160);
    final lessons = raw['lessons'];
    if (lessons is! List || lessons.isEmpty || lessons.length > maxLessons) {
      throw const FormatException('Cantidad de lecciones inválida.');
    }
    final ids = <String>{};
    final parsed = <GuidedLessonEntity>[];
    for (final lesson in lessons) {
      if (lesson is! Map<String, dynamic>) {
        throw const FormatException('Lección inválida.');
      }
      final lessonId = requiredString(lesson['id'], 'lesson.id', max: 128);
      if (!ids.add(lessonId)) {
        throw const FormatException('Identificador de lección duplicado.');
      }
      requiredString(lesson['title'], 'lesson.title', max: 160);
      requiredString(lesson['difficulty'], 'lesson.difficulty', max: 80);
      if (lesson['description'] is! String ||
          (lesson['description'] as String).length > 2048 ||
          !GuidedLessonCategory.values.any(
            (v) => v.name == lesson['category'],
          )) {
        throw const FormatException('Metadatos de lección inválidos.');
      }
      final steps = lesson['steps'];
      if (steps is! List || steps.isEmpty || steps.length > maxStepsPerLesson) {
        throw const FormatException('Cantidad de pasos inválida.');
      }
      for (var i = 0; i < steps.length; i++) {
        final step = steps[i];
        if (step is! Map<String, dynamic> || step['stepIndex'] != i) {
          throw const FormatException('Orden de pasos inválido.');
        }
        requiredString(step['instruction'], 'instruction', max: 2048);
        requiredString(step['targetNoteName'], 'targetNoteName', max: 32);
        if (step['feedbackTip'] is! String ||
            (step['feedbackTip'] as String).length > 2048 ||
            (step['writtenNoteName'] != null &&
                step['writtenNoteName'] is! String)) {
          throw const FormatException('Texto de paso inválido.');
        }
        void number(String key, double min, double max) {
          final v = step[key];
          if (v is! num || !v.isFinite || v < min || v > max) {
            throw FormatException('Valor inválido: $key.');
          }
        }

        number('targetFrequencyHz', 20, 20000);
        number('targetDurationSeconds', 0.1, 600);
        number('toleranceCents', 0.1, 1200);
      }
      parsed.add(GuidedLessonEntity.fromJson(lesson));
    }
    return StudyPlan(id: id, title: title, lessons: List.unmodifiable(parsed));
  }
}
