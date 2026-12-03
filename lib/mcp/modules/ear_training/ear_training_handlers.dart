import '../../../features/ear_training/domain/blind_ear_trainer_engine.dart';
import '../../../features/ear_training/domain/musical_interval.dart';
import '../../../features/exercise_generator/domain/algorithmic_exercise_generator.dart';
import '../../../features/guided_lessons/domain/guided_lesson_entity.dart';
import '../../../features/guided_lessons/domain/pedagogical_task_contract.dart';
import '../../../features/guided_lessons/domain/task_taxonomy_code.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'ear_training_context.dart';

class EarTrainingMcpHandlers {
  final EarTrainingMcpContext ctx;

  const EarTrainingMcpHandlers(this.ctx);

  Future<McpToolResult> handleEarTrainingConfigure(
    Map<String, dynamic> args,
  ) async {
    final preset = EarTrainingMcpContext.optionalString(args, 'preset');
    final resetSession =
        EarTrainingMcpContext.optionalBool(args, 'resetSession') ?? false;

    EarTrainingConfig base = ctx.sessionController.engine.config;
    if (preset == 'beginner') {
      base = EarTrainingConfig.beginner();
    } else if (preset == 'full') {
      base = const EarTrainingConfig();
    } else if (preset != null) {
      throw McpException.invalidParams(
        'Invalid preset "$preset". Supported: beginner, full.',
      );
    }

    List<MusicalInterval> activeIntervals = base.activeIntervals;
    final rawIntervals = args['activeIntervals'];
    if (rawIntervals != null) {
      if (rawIntervals is! List || rawIntervals.isEmpty) {
        throw const McpException.invalidParams(
          'Parameter "activeIntervals" must be a non-empty array of interval names.',
        );
      }
      activeIntervals = rawIntervals
          .map((e) => EarTrainingMcpContext.parseMusicalInterval(e.toString()))
          .toList(growable: false);
    }

    final onlyAscending =
        EarTrainingMcpContext.optionalBool(args, 'onlyAscending') ??
        base.onlyAscending;
    final useJustIntonation =
        EarTrainingMcpContext.optionalBool(args, 'useJustIntonation') ??
        base.useJustIntonation;
    final minHz =
        EarTrainingMcpContext.optionalDouble(args, 'minBaseFrequencyHz') ??
        base.minBaseFrequencyHz;
    final maxHz =
        EarTrainingMcpContext.optionalDouble(args, 'maxBaseFrequencyHz') ??
        base.maxBaseFrequencyHz;

    if (minHz <= 0.0 || maxHz <= 0.0 || minHz > maxHz) {
      throw const McpException.invalidParams(
        'Frequency bounds must be positive with minBaseFrequencyHz <= maxBaseFrequencyHz.',
      );
    }

    final nextConfig = EarTrainingConfig(
      activeIntervals: activeIntervals,
      onlyAscending: onlyAscending,
      useJustIntonation: useJustIntonation,
      minBaseFrequencyHz: minHz,
      maxBaseFrequencyHz: maxHz,
    );
    ctx.sessionController.engine.config = nextConfig;
    if (resetSession) {
      ctx.sessionController.resetSession();
    }

    return McpToolResult.json({
      'configured': true,
      'resetSession': resetSession,
      'config': EarTrainingMcpContext.serializeEarConfig(nextConfig),
    });
  }

  Future<McpToolResult> handleEarTrainingNextQuestion(
    Map<String, dynamic> args,
  ) async {
    final prioritizeDue =
        EarTrainingMcpContext.optionalBool(args, 'prioritizeEbbinghausDue') ??
        true;
    final blindMode =
        EarTrainingMcpContext.optionalBool(args, 'blindMode') ?? false;
    final targetRetention =
        (EarTrainingMcpContext.optionalDouble(args, 'targetRetention') ?? 0.90)
            .clamp(0.1, 0.99);

    final question = ctx.sessionController.generateNextQuestion(
      prioritizeDue: prioritizeDue,
      targetRetention: targetRetention,
    );

    return McpToolResult.json({
      ...question.toJson(hideCorrectOption: blindMode),
      'prioritizeEbbinghausDue': prioritizeDue,
      'blindMode': blindMode,
    });
  }

  Future<McpToolResult> handleEarTrainingSubmitChoice(
    Map<String, dynamic> args,
  ) async {
    if (ctx.sessionController.currentQuestion == null) {
      throw const McpException.invalidRequest(
        'No active ear-training question. Call tunner_ear_training_next_question first.',
      );
    }

    final selected = EarTrainingMcpContext.parseMusicalInterval(
      EarTrainingMcpContext.requireString(args, 'selectedInterval'),
    );
    final responseTimeMs =
        (EarTrainingMcpContext.optionalInt(args, 'responseTimeMs') ?? 1200)
            .clamp(0, 600000);
    final centsDeviation =
        EarTrainingMcpContext.optionalDouble(args, 'centsDeviation') ?? 0.0;
    final hasAcousticCents =
        EarTrainingMcpContext.optionalBool(args, 'hasAcousticCents') ?? true;

    final result = ctx.sessionController.submitChoice(
      selected,
      responseTimeMs: responseTimeMs,
      centsDeviation: centsDeviation,
      hasAcousticCents: hasAcousticCents,
    );

    return McpToolResult.json({
      ...result.toJson(),
      'ebbinghausUpdate': ctx.sessionController.lastEbbinghausEvaluation
          ?.toJson(),
      'sessionStats': {
        'totalQuestionsAnswered':
            ctx.sessionController.engine.totalQuestionsAnswered,
        'correctAnswersCount': ctx.sessionController.engine.correctAnswersCount,
        'accuracyPercentage': ctx.sessionController.engine.accuracyPercentage,
        'currentStreak': ctx.sessionController.engine.currentStreak,
        'bestStreak': ctx.sessionController.engine.bestStreak,
        'totalScore': ctx.sessionController.engine.totalScore,
      },
    });
  }

  Future<McpToolResult> handleEarTrainingSubmitSungPitch(
    Map<String, dynamic> args,
  ) async {
    if (ctx.sessionController.currentQuestion == null) {
      throw const McpException.invalidRequest(
        'No active ear-training question. Call tunner_ear_training_next_question first.',
      );
    }

    final sungHz = EarTrainingMcpContext.requireDouble(args, 'sungFrequencyHz');
    final responseTimeMs =
        (EarTrainingMcpContext.optionalInt(args, 'responseTimeMs') ?? 1800)
            .clamp(0, 600000);
    final useStabilityFilter =
        EarTrainingMcpContext.optionalBool(args, 'useStabilityFilter') ?? false;

    if (useStabilityFilter) {
      final maybeResult = ctx.sessionController.ingestSungFrequencySample(
        sungHz,
        responseTimeMs: responseTimeMs,
      );
      if (maybeResult == null) {
        return McpToolResult.json({
          'confirmed': false,
          'consecutiveStableSampleCount':
              ctx.sessionController.consecutiveStableSampleCount,
          'stabilityWindowSize': ctx.sessionController.stabilityWindowSize,
          'lastDetectedFrequencyHz':
              ctx.sessionController.lastDetectedFrequencyHz,
        });
      }
      return McpToolResult.json({
        'confirmed': true,
        ...maybeResult.toJson(),
        'detectedInterval': maybeResult.selectedInterval.name,
        'ebbinghausUpdate': ctx.sessionController.lastEbbinghausEvaluation
            ?.toJson(),
      });
    }

    final result = ctx.sessionController.submitSungFrequency(
      sungHz,
      responseTimeMs: responseTimeMs,
    );

    return McpToolResult.json({
      'confirmed': true,
      ...result.toJson(),
      'detectedInterval': result.selectedInterval.name,
      'ebbinghausUpdate': ctx.sessionController.lastEbbinghausEvaluation
          ?.toJson(),
    });
  }

  Future<McpToolResult> handleGenerateExercise(
    Map<String, dynamic> args,
  ) async {
    final rootNote = EarTrainingMcpContext.requireString(args, 'rootNote');
    final type = EarTrainingMcpContext.parseExerciseType(
      EarTrainingMcpContext.requireString(args, 'type'),
    );
    final rhythmRaw = EarTrainingMcpContext.optionalString(args, 'rhythm');
    final rhythm = rhythmRaw != null
        ? EarTrainingMcpContext.parseExerciseRhythm(rhythmRaw)
        : ExerciseRhythm.quarter;
    final bpm = (EarTrainingMcpContext.optionalInt(args, 'bpm') ?? 80).clamp(
      20,
      300,
    );
    final loadIntoActiveScore =
        EarTrainingMcpContext.optionalBool(args, 'loadIntoActiveScore') ??
        false;

    final songPkg = ctx.exerciseGenerator.generate(
      rootNote: rootNote,
      type: type,
      rhythm: rhythm,
      bpm: bpm,
    );

    if (loadIntoActiveScore) {
      ctx.facade.setActiveScore(
        songPkg.score,
        scoreId: songPkg.id,
        composer: songPkg.composer,
        songPackage: songPkg,
        transitionLabel: 'tunner_generate_exercise',
      );
    }

    final notes = <Map<String, dynamic>>[];
    for (final measure in songPkg.score.measures) {
      for (final note in measure.notes) {
        notes.add({
          'measure': measure.index,
          'startTick': note.startTick,
          'durationTicks': note.durationTicks,
          'noteName': note.noteName,
          'isRest': note.isRest,
        });
      }
    }

    return McpToolResult.json({
      'id': songPkg.id,
      'title': songPkg.title,
      'composer': songPkg.composer,
      'difficulty': songPkg.difficulty.name,
      'defaultBpm': songPkg.defaultBpm,
      'exerciseType': type.name,
      'rhythm': rhythm.name,
      'measureCount': songPkg.score.measures.length,
      'noteCount': notes.where((n) => n['isRest'] == false).length,
      'loadedIntoActiveScore': loadIntoActiveScore,
      'notes': notes,
    });
  }

  Future<McpToolResult> handleAdaptLessonToInstrument(
    Map<String, dynamic> args,
  ) async {
    final lessonId = EarTrainingMcpContext.requireString(args, 'lessonId');
    final instrumentId = EarTrainingMcpContext.requireString(
      args,
      'instrumentId',
    );

    final lesson = EarTrainingMcpContext.findCuratedLesson(lessonId);
    final instrument = EarTrainingMcpContext.findInstrumentProfile(
      instrumentId,
    );
    final adapted = ctx.pedagogyAdapter.adaptLesson(lesson, instrument);

    return McpToolResult.json({
      'instrument': {
        'id': instrument.id,
        'name': instrument.name,
        'family': instrument.family.name,
        'transpositionSemitones': instrument.transpositionSemitones,
        'minFrequencyHz': instrument.minFrequencyHz,
        'maxFrequencyHz': instrument.maxFrequencyHz,
      },
      'lesson': adapted.toJson(),
    });
  }

  Future<McpToolResult> handleGuidedLessonStart(
    Map<String, dynamic> args,
  ) async {
    final lessonId = EarTrainingMcpContext.optionalString(args, 'lessonId');
    final customLessonRaw = args['customLesson'];
    final instrumentId = EarTrainingMcpContext.optionalString(
      args,
      'instrumentId',
    );
    final customToleranceCents = EarTrainingMcpContext.optionalDouble(
      args,
      'customToleranceCents',
    );

    GuidedLessonEntity lesson;
    if (customLessonRaw is Map<String, dynamic>) {
      lesson = GuidedLessonEntity.fromJson(customLessonRaw);
      if (lesson.steps.isEmpty) {
        throw const McpException.invalidParams(
          'Parameter "customLesson" must contain at least one step.',
        );
      }
    } else if (lessonId != null) {
      lesson = EarTrainingMcpContext.findCuratedLesson(lessonId);
    } else {
      throw const McpException.invalidParams(
        'Provide either "lessonId" or "customLesson".',
      );
    }

    if (instrumentId != null) {
      final instrument = EarTrainingMcpContext.findInstrumentProfile(
        instrumentId,
      );
      lesson = ctx.pedagogyAdapter.adaptLesson(lesson, instrument);
    }

    final progress = ctx.lessonEvaluator.startLesson(
      lesson,
      customToleranceCents: customToleranceCents,
    );

    return McpToolResult.json(progress.toJson());
  }

  Future<McpToolResult> handleGuidedLessonEvaluateSample(
    Map<String, dynamic> args,
  ) async {
    if (ctx.lessonEvaluator.activeProgress == null) {
      throw const McpException.invalidRequest(
        'No active guided lesson. Call tunner_guided_lesson_start first.',
      );
    }

    final frequencyHz = EarTrainingMcpContext.requireDouble(
      args,
      'frequencyHz',
    );
    final cents = EarTrainingMcpContext.requireDouble(args, 'cents');
    final detectedNoteName = EarTrainingMcpContext.requireString(
      args,
      'detectedNoteName',
    );
    final deltaSeconds = EarTrainingMcpContext.requireDouble(
      args,
      'deltaSeconds',
    );

    if (deltaSeconds < 0.0) {
      throw const McpException.invalidParams(
        'Parameter "deltaSeconds" must be non-negative.',
      );
    }

    final progress = ctx.lessonEvaluator.evaluateSample(
      frequencyHz: frequencyHz,
      cents: cents,
      detectedNoteName: detectedNoteName,
      deltaSeconds: deltaSeconds,
    );

    return McpToolResult.json(progress!.toJson());
  }

  Future<McpToolResult> handleTasksSearch(Map<String, dynamic> args) async {
    final query = EarTrainingMcpContext.optionalString(args, 'query');
    final domainRaw = EarTrainingMcpContext.optionalString(args, 'domain');
    final levelRaw = EarTrainingMcpContext.optionalInt(args, 'level');
    final statusRaw = EarTrainingMcpContext.optionalString(args, 'status');
    final instrumentId = EarTrainingMcpContext.optionalString(
      args,
      'instrumentId',
    );
    final multiToolOnly =
        EarTrainingMcpContext.optionalBool(args, 'multiToolOnly') ?? false;
    final limit = (EarTrainingMcpContext.optionalInt(args, 'limit') ?? 20)
        .clamp(1, 200);

    final TaskDomain? domain = domainRaw != null
        ? EarTrainingMcpContext.parseTaskDomain(domainRaw)
        : null;
    final TaskLevel? level = levelRaw != null
        ? EarTrainingMcpContext.parseTaskLevel(levelRaw)
        : null;
    final TaskCompletionStatus? status = statusRaw != null
        ? EarTrainingMcpContext.parseTaskStatus(statusRaw)
        : null;

    List<PedagogicalTaskEntity> results;
    if (query != null) {
      results = ctx.taskCatalog.searchByQuery(
        query,
        limit: ctx.taskCatalog.count,
      );
    } else if (multiToolOnly) {
      results = ctx.taskCatalog.getMultiToolJointTasks();
    } else {
      results = ctx.taskCatalog.filter(
        domain: domain,
        level: level,
        status: status,
        instrumentId: instrumentId,
      );
    }

    // Apply remaining facet filters consistently when combined with query/multiToolOnly.
    Iterable<PedagogicalTaskEntity> filtered = results;
    if (domain != null) {
      filtered = filtered.where((t) => t.code.domain == domain);
    }
    if (level != null) {
      filtered = filtered.where((t) => t.code.level == level);
    }
    if (status != null) {
      filtered = filtered.where((t) => t.status == status);
    }
    if (instrumentId != null) {
      filtered = filtered.where(
        (t) =>
            t.targetInstrumentId == null ||
            t.targetInstrumentId == instrumentId,
      );
    }
    if (multiToolOnly) {
      filtered = filtered.where((t) => t.isMultiTool);
    }

    final limited = filtered.take(limit).toList(growable: false);

    return McpToolResult.json({
      'total': limited.length,
      'tasks': limited.map((t) => t.toJson()).toList(growable: false),
    });
  }

  Future<McpToolResult> handleTasksGetByCode(Map<String, dynamic> args) async {
    final code = EarTrainingMcpContext.requireString(args, 'code');
    final task = ctx.taskCatalog.getByCodeString(code);
    if (task == null) {
      throw McpException.fileNotFound(
        'Pedagogical task not found for TTC code: "$code".',
      );
    }
    return McpToolResult.json(task.toJson());
  }
}
