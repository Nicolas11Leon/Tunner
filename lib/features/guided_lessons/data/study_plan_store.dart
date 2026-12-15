import 'dart:convert';
import 'dart:typed_data';

import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../domain/guided_lesson_entity.dart';
import '../domain/study_plan.dart';
import '../domain/i_study_plan_store.dart';

/// Biblioteca local de planes importados mediante el puerto de archivos.
class StudyPlanStore implements IStudyPlanStore {
  static const _libraryName = 'tunner_study_plans.json';
  static const _maxPlans = 32;
  static const _maxLibraryBytes = 8 * 1024 * 1024;
  final IPlatformFileGateway files;
  final StudyPlanCodec codec;
  List<StudyPlan> _plans = const [];
  Future<void>? _loading;

  StudyPlanStore(this.files, {this.codec = const StudyPlanCodec()});

  @override
  List<StudyPlan> get plans => List.unmodifiable(_plans);

  @override
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final reader = files;
    if (reader is! IStudioFileBytesReader) return;
    final directory = await files.getDocumentsDirectoryPath();
    if (directory.isEmpty) return;
    final bytes = await (reader as IStudioFileBytesReader).readFileBytes(
      '$directory/$_libraryName',
    );
    if (bytes == null || bytes.isEmpty) return;
    if (bytes.length > _maxLibraryBytes) {
      throw const FormatException('Biblioteca demasiado grande.');
    }
    final raw = jsonDecode(utf8.decode(bytes));
    if (raw is! List || raw.length > _maxPlans) {
      throw const FormatException('Biblioteca de planes inválida.');
    }
    _plans = raw.map((entry) => codec.decode(jsonEncode(entry))).toList();
  }

  @override
  Future<String> exportCatalog(List<GuidedLessonEntity> lessons) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final plan = StudyPlan(id: id, title: 'Plan de estudio', lessons: lessons);
    return exportPlan(plan);
  }

  @override
  Future<String> exportPlan(StudyPlan plan) async {
    final bytes = Uint8List.fromList(utf8.encode(codec.encode(plan)));
    final path = await files.saveExportedBytes(
      'plan_estudio_${DateTime.now().microsecondsSinceEpoch}.json',
      bytes,
    );

    if (path.isEmpty) throw StateError('No se pudo guardar el plan.');
    return path;
  }

  @override
  Future<StudyPlan?> importFile() async {
    final selected = await files.pickFile(allowedExtensions: const ['json']);
    if (selected == null) return null;
    final bytes = selected.bytes;
    if (bytes == null || bytes.length > StudyPlanCodec.maxBytes) {
      throw const FormatException(
        'Archivo de plan inválido o demasiado grande.',
      );
    }
    final plan = codec.decode(utf8.decode(bytes));
    await load();
    final next = [
      for (final item in _plans)
        if (item.id != plan.id) item,
      plan,
    ];
    if (next.length > _maxPlans) {
      throw const FormatException('La biblioteca alcanzó su límite de planes.');
    }
    final encoded = utf8.encode(
      jsonEncode([for (final item in next) jsonDecode(codec.encode(item))]),
    );
    if (encoded.length > _maxLibraryBytes) {
      throw const FormatException('La biblioteca supera el tamaño permitido.');
    }
    final path = await files.saveExportedBytes(
      _libraryName,
      Uint8List.fromList(encoded),
    );
    if (path.isEmpty) throw StateError('No se pudo guardar la biblioteca.');
    _plans = next;
    return plan;
  }

  /// Aísla identificadores de lecciones procedentes de distintos planes.
  @override
  Iterable<GuidedLessonEntity> get importedLessons sync* {
    for (final plan in _plans) {
      for (final lesson in plan.lessons) {
        final key = base64Url.encode(
          utf8.encode(jsonEncode([plan.id, lesson.id])),
        );
        yield GuidedLessonEntity(
          id: 'imported:$key',
          title: lesson.title,
          description: '${plan.title} · ${lesson.description}',
          category: lesson.category,
          difficulty: lesson.difficulty,
          steps: lesson.steps,
        );
      }
    }
  }
}
