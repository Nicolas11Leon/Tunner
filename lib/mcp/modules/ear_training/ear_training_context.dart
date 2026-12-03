import '../../../features/ear_training/domain/blind_ear_headless_session_controller.dart';
import '../../../features/ear_training/domain/blind_ear_trainer_engine.dart';
import '../../../features/ear_training/domain/musical_interval.dart';
import '../../../features/exercise_generator/domain/algorithmic_exercise_generator.dart';
import '../../../features/guided_lessons/domain/curated_guided_lessons.dart';
import '../../../features/guided_lessons/domain/guided_lesson_entity.dart';
import '../../../features/guided_lessons/domain/guided_lesson_evaluator.dart';
import '../../../features/guided_lessons/domain/instrument_pedagogy_adapter_engine.dart';
import '../../../features/guided_lessons/domain/pedagogical_task_contract.dart';
import '../../../features/guided_lessons/domain/task_catalog_index.dart';
import '../../../features/guided_lessons/domain/task_taxonomy_code.dart';
import '../../../features/instrument/domain/instrument_profile_entity.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class EarTrainingMcpContext {
  final TunnerHeadlessFacade facade;
  final BlindEarHeadlessSessionController sessionController;
  final AlgorithmicExerciseGenerator exerciseGenerator;
  final GuidedLessonEvaluator lessonEvaluator;
  final InstrumentPedagogyAdapterEngine pedagogyAdapter;
  final TaskCatalogIndex taskCatalog;

  EarTrainingMcpContext(
    this.facade, {
    BlindEarHeadlessSessionController? sessionController,
    AlgorithmicExerciseGenerator? exerciseGenerator,
    GuidedLessonEvaluator? lessonEvaluator,
    InstrumentPedagogyAdapterEngine? pedagogyAdapter,
    TaskCatalogIndex? taskCatalog,
  }) : sessionController =
           sessionController ??
           BlindEarHeadlessSessionController(
             ebbinghausEngine: facade.root.earTrainingTerminalAdapter.engine,
           ),
       exerciseGenerator =
           exerciseGenerator ?? const AlgorithmicExerciseGenerator(),
       lessonEvaluator = lessonEvaluator ?? GuidedLessonEvaluator(),
       pedagogyAdapter =
           pedagogyAdapter ?? const InstrumentPedagogyAdapterEngine(),
       taskCatalog = taskCatalog ?? TaskCatalogIndex();

  static Map<String, dynamic> serializeEarConfig(EarTrainingConfig cfg) {
    return {
      'activeIntervals': cfg.activeIntervals
          .map((i) => i.name)
          .toList(growable: false),
      'onlyAscending': cfg.onlyAscending,
      'useJustIntonation': cfg.useJustIntonation,
      'minBaseFrequencyHz': cfg.minBaseFrequencyHz,
      'maxBaseFrequencyHz': cfg.maxBaseFrequencyHz,
    };
  }

  static MusicalInterval parseMusicalInterval(String raw) {
    final clean = raw.trim();
    for (final interval in MusicalInterval.values) {
      if (interval.name == clean ||
          interval.shortName.toLowerCase() == clean.toLowerCase()) {
        return interval;
      }
    }
    throw McpException.invalidMusicTheory('Unknown MusicalInterval: "$raw".');
  }

  static ExerciseType parseExerciseType(String raw) {
    final clean = raw.trim();
    for (final t in ExerciseType.values) {
      if (t.name == clean) return t;
    }
    throw McpException.invalidMusicTheory('Unknown ExerciseType: "$raw".');
  }

  static ExerciseRhythm parseExerciseRhythm(String raw) {
    final clean = raw.trim();
    for (final r in ExerciseRhythm.values) {
      if (r.name == clean) return r;
    }
    throw McpException.invalidMusicTheory('Unknown ExerciseRhythm: "$raw".');
  }

  static GuidedLessonEntity findCuratedLesson(String lessonId) {
    for (final lesson in CuratedGuidedLessons.all) {
      if (lesson.id == lessonId) return lesson;
    }
    throw McpException.fileNotFound('Curated lesson not found: "$lessonId".');
  }

  static InstrumentProfileEntity findInstrumentProfile(String instrumentId) {
    final clean = instrumentId.trim().toLowerCase();
    for (final inst in InstrumentProfileEntity.standardInstruments) {
      if (inst.id.toLowerCase() == clean) return inst;
    }
    throw McpException.fileNotFound(
      'Instrument profile not found: "$instrumentId".',
    );
  }

  static TaskDomain parseTaskDomain(String raw) {
    final byCode = TaskDomain.fromCode(raw);
    if (byCode != null) return byCode;
    final lower = raw.trim().toLowerCase();
    for (final d in TaskDomain.values) {
      if (d.name.toLowerCase() == lower) return d;
    }
    throw McpException.invalidParams('Unknown TaskDomain: "$raw".');
  }

  static TaskLevel parseTaskLevel(int value) {
    final level = TaskLevel.fromNumeric(value);
    if (level == null) {
      throw McpException.invalidParams(
        'Invalid TaskLevel "$value". Expected 1..5.',
      );
    }
    return level;
  }

  static TaskCompletionStatus parseTaskStatus(String raw) {
    final clean = raw.trim().toLowerCase();
    for (final s in TaskCompletionStatus.values) {
      if (s.id == clean || s.name.toLowerCase() == clean) return s;
    }
    throw McpException.invalidParams('Unknown TaskCompletionStatus: "$raw".');
  }

  static String requireString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! String || v.trim().isEmpty) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a non-empty string.',
      );
    }
    return v.trim();
  }

  static String? optionalString(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! String) {
      throw McpException.invalidParams('Parameter "$key" must be a string.');
    }
    final trimmed = v.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int? optionalInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v.toInt();
  }

  static double requireDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! num || !v.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return v.toDouble();
  }

  static double? optionalDouble(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! num || !v.isFinite) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a finite number.',
      );
    }
    return v.toDouble();
  }

  static bool? optionalBool(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return v;
  }
}
