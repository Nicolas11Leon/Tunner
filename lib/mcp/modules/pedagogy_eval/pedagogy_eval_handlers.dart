import '../../../features/pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import '../../../features/pedagogy/domain/vocal_stability_evaluator.dart';
import '../../../features/pedagogy/infrastructure/pedagogical_certificate_pdf_generator.dart';
import '../../../features/pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../../features/pedagogy_report/domain/pedagogical_report_models.dart';
import '../../../features/pedagogy_report/domain/pedagogical_session_aggregator.dart';
import '../../../features/practice_evaluator/domain/note_evaluation_entity.dart';
import '../../../features/practice_evaluator/domain/practice_report_entity.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'pedagogy_eval_context.dart';

class PedagogyEvalMcpHandlers {
  final PedagogyEvalMcpContext ctx;

  const PedagogyEvalMcpHandlers(this.ctx);

  Future<McpToolResult> handleEbbinghausSubmitAnswer(
    Map<String, dynamic> args,
  ) async {
    final itemId = PedagogyEvalMcpContext.requireString(args, 'itemId');
    final isCorrect = PedagogyEvalMcpContext.requireBool(args, 'isCorrect');
    final centsError = PedagogyEvalMcpContext.requireDouble(args, 'centsError');
    final responseTimeSeconds = PedagogyEvalMcpContext.requireDouble(
      args,
      'responseTimeSeconds',
    );
    final timestampRaw = PedagogyEvalMcpContext.optionalString(
      args,
      'timestamp',
    );

    DateTime? timestamp;
    if (timestampRaw != null) {
      timestamp = DateTime.tryParse(timestampRaw);
      if (timestamp == null) {
        throw McpException.invalidParams(
          'Invalid ISO-8601 timestamp: "$timestampRaw".',
        );
      }
    }

    if (ctx.ebbinghaus.getItem(itemId) == null) {
      throw McpException.fileNotFound('Ebbinghaus item not found: "$itemId".');
    }

    final result = ctx.ebbinghaus.submitAnswer(
      itemId,
      isCorrect: isCorrect,
      centsError: centsError,
      responseTimeSeconds: responseTimeSeconds,
      timestamp: timestamp,
    );

    return McpToolResult.json(result.toJson());
  }

  Future<McpToolResult> handleEbbinghausAddItem(
    Map<String, dynamic> args,
  ) async {
    final id = PedagogyEvalMcpContext.requireString(args, 'id');
    final name = PedagogyEvalMcpContext.requireString(args, 'name');
    final categoryRaw = PedagogyEvalMcpContext.requireString(args, 'category');
    final semitones = PedagogyEvalMcpContext.requireDouble(args, 'semitones');
    final centsDeviation = PedagogyEvalMcpContext.requireDouble(
      args,
      'centsDeviation',
    );

    final category = PedagogyEvalMcpContext.parseEarTrainingCategory(
      categoryRaw,
    );
    final item = EarTrainingItemEntity(
      id: id,
      name: name,
      category: category,
      semitones: semitones,
      centsDeviation: centsDeviation,
      nextReviewDate: DateTime.now(),
    );
    ctx.ebbinghaus.addItem(item);

    return McpToolResult.json({'added': true, 'item': item.toJson()});
  }

  Future<McpToolResult> handleSetActiveProfile(
    Map<String, dynamic> args,
  ) async {
    final preset = PedagogyEvalMcpContext.optionalString(args, 'preset');
    final customRaw = args['customProfile'];

    if (customRaw is Map<String, dynamic>) {
      ctx.activeProfile = LearnerProfileEntity.fromJson(customRaw);
    } else if (preset != null) {
      ctx.activeProfile = PedagogyEvalMcpContext.resolveProfilePreset(preset);
    } else {
      throw const McpException.invalidParams(
        'Provide either "preset" (child, adult, conservatory) or "customProfile".',
      );
    }

    return McpToolResult.json(ctx.activeProfile.toJson());
  }

  Future<McpToolResult> handleEvaluateVocalStability(
    Map<String, dynamic> args,
  ) async {
    final frequenciesHz = PedagogyEvalMcpContext.requireDoubleList(
      args,
      'frequenciesHz',
    );
    final amplitudes = PedagogyEvalMcpContext.requireDoubleList(
      args,
      'amplitudes',
    );
    final targetFrequencyHz = PedagogyEvalMcpContext.requireDouble(
      args,
      'targetFrequencyHz',
    );
    final analysisFrameRateHz =
        PedagogyEvalMcpContext.optionalDouble(args, 'analysisFrameRateHz') ??
        50.0;
    final evaluationId = PedagogyEvalMcpContext.optionalString(
      args,
      'evaluationId',
    );

    if (frequenciesHz.length != amplitudes.length) {
      throw const McpException.invalidParams(
        'Parameters "frequenciesHz" and "amplitudes" must have the same length.',
      );
    }
    if (targetFrequencyHz <= 0.0 || analysisFrameRateHz <= 0.0) {
      throw const McpException.invalidParams(
        'Parameters "targetFrequencyHz" and "analysisFrameRateHz" must be strictly positive.',
      );
    }

    final evaluator = VocalStabilityEvaluator(
      analysisFrameRateHz: analysisFrameRateHz,
    );
    final result = evaluator.evaluate(
      frequenciesHz: frequenciesHz,
      amplitudes: amplitudes,
      targetFrequencyHz: targetFrequencyHz,
      evaluationId: evaluationId,
    );

    ctx.latestVocalEvaluation = result;
    ctx.sessionAggregator.setVocalEvaluation(result);

    return McpToolResult.json(result.toJson());
  }

  Future<McpToolResult> handleScaffoldingEvaluateNote(
    Map<String, dynamic> args,
  ) async {
    final centsDeviation = PedagogyEvalMcpContext.requireDouble(
      args,
      'centsDeviation',
    );
    final consecutiveSuccesses =
        (PedagogyEvalMcpContext.optionalInt(args, 'consecutiveSuccesses') ?? 0)
            .clamp(0, 10000);
    final consecutiveErrors =
        (PedagogyEvalMcpContext.optionalInt(args, 'consecutiveErrors') ?? 0)
            .clamp(0, 10000);

    final profileRaw = args['profile'];
    final LearnerProfileEntity profile;
    if (profileRaw == null) {
      profile = ctx.activeProfile;
    } else if (profileRaw is String) {
      profile = PedagogyEvalMcpContext.resolveProfilePreset(profileRaw);
    } else if (profileRaw is Map<String, dynamic>) {
      profile = LearnerProfileEntity.fromJson(profileRaw);
    } else {
      throw const McpException.invalidParams(
        'Parameter "profile" must be a preset string or a LearnerProfileEntity JSON object.',
      );
    }

    final diagnostic = ctx.scaffoldingEngine.evaluateNote(
      centsDeviation: centsDeviation,
      profile: profile,
      consecutiveSuccesses: consecutiveSuccesses,
      consecutiveErrors: consecutiveErrors,
    );

    return McpToolResult.json({
      'isInTune': diagnostic.isInTune,
      'effectiveToleranceCents': diagnostic.effectiveToleranceCents,
      'primaryFeedback': diagnostic.primaryFeedback,
      'biomechanicalCue': diagnostic.biomechanicalCue,
      'motivationalCue': diagnostic.motivationalCue,
      'suggestedBpmAdjustment': diagnostic.suggestedBpmAdjustment,
      'scaffoldingLevel': diagnostic.scaffoldingLevel,
      'profileType': profile.type.name,
    });
  }

  Future<McpToolResult> handlePracticeEvaluateSession(
    Map<String, dynamic> args,
  ) async {
    final songTitle = PedagogyEvalMcpContext.requireString(args, 'songTitle');
    final instrumentName =
        PedagogyEvalMcpContext.optionalString(args, 'instrumentName') ??
        'Instrumento Estandar';
    final toleranceCents =
        PedagogyEvalMcpContext.optionalDouble(args, 'toleranceCents') ??
        ctx.activeProfile.centsTolerance;

    final rawNotes = args['notes'];
    if (rawNotes is! List || rawNotes.isEmpty) {
      throw const McpException.invalidParams(
        'Parameter "notes" must be a non-empty array of note evaluation inputs.',
      );
    }

    PracticeReportEntity? previousSession;
    final prevRaw = args['previousSession'];
    if (prevRaw is Map<String, dynamic>) {
      previousSession = PracticeReportEntity.fromMap(prevRaw);
    }

    final evaluations = <NoteEvaluationEntity>[];
    for (int i = 0; i < rawNotes.length; i++) {
      final entry = rawNotes[i];
      if (entry is! Map<String, dynamic>) {
        throw McpException.invalidParams(
          'Each entry in "notes" must be an object (index $i).',
        );
      }
      final expectedNoteName = PedagogyEvalMcpContext.requireString(
        entry,
        'expectedNoteName',
      );
      final soundingExpected = PedagogyEvalMcpContext.optionalString(
        entry,
        'soundingExpectedNoteName',
      );
      final isRest =
          PedagogyEvalMcpContext.optionalBool(entry, 'isRest') ?? false;
      final startTick =
          PedagogyEvalMcpContext.optionalInt(entry, 'startTick') ?? (i * 4);
      final durationTicks =
          PedagogyEvalMcpContext.optionalInt(entry, 'durationTicks') ?? 4;
      final detectedNoteName = PedagogyEvalMcpContext.requireString(
        entry,
        'detectedNoteName',
      );
      final detectedFrequency = PedagogyEvalMcpContext.requireDouble(
        entry,
        'detectedFrequency',
      );
      final detectedCents = PedagogyEvalMcpContext.requireDouble(
        entry,
        'detectedCents',
      );
      final timingDeltaMs = PedagogyEvalMcpContext.requireInt(
        entry,
        'timingDeltaMs',
      );
      final sustainRatio =
          PedagogyEvalMcpContext.optionalDouble(entry, 'sustainRatio') ?? 1.0;

      final expectedNote = HierarchicalNote(
        startTick: startTick,
        durationTicks: durationTicks,
        noteName: expectedNoteName,
        isRest: isRest,
      );

      final eval = ctx.practiceEvaluator.evaluateNote(
        expectedNote: expectedNote,
        soundingExpectedNoteName: soundingExpected,
        detectedNoteName: detectedNoteName,
        detectedFrequency: detectedFrequency,
        detectedCents: detectedCents,
        timingDeltaMs: timingDeltaMs,
        sustainRatio: sustainRatio,
        toleranceCents: toleranceCents,
      );
      evaluations.add(eval);
      ctx.sessionAggregator.addNoteEvaluation(eval);
    }

    final report = ctx.practiceEvaluator.generateReport(
      songTitle: songTitle,
      instrumentName: instrumentName,
      evaluations: evaluations,
      previousSession: previousSession,
    );

    ctx.latestPracticeReport = report;
    return McpToolResult.json(report.toMap());
  }

  Future<McpToolResult> handleAggregateSessionReport(
    Map<String, dynamic> args,
  ) async {
    final sessionTitle = PedagogyEvalMcpContext.optionalString(
      args,
      'sessionTitle',
    );
    final useLatest =
        PedagogyEvalMcpContext.optionalBool(args, 'useLatestPracticeReport') ??
        true;
    final durationSeconds =
        (PedagogyEvalMcpContext.optionalInt(args, 'durationSeconds') ?? 0)
            .clamp(0, 86400);
    final spectralCentroidHz =
        PedagogyEvalMcpContext.optionalDouble(args, 'spectralCentroidHz') ??
        0.0;
    final thdPercentage =
        PedagogyEvalMcpContext.optionalDouble(args, 'thdPercentage') ?? 0.0;
    final rhythmMeanBpm =
        PedagogyEvalMcpContext.optionalDouble(args, 'rhythmMeanBpm') ?? 120.0;
    final includeVocal =
        PedagogyEvalMcpContext.optionalBool(args, 'includeVocalEvaluation') ??
        true;

    List<double> harmonicRatios = const [
      1.0,
      0.5,
      0.25,
      0.12,
      0.08,
      0.04,
      0.02,
      0.01,
    ];
    final rawRatios = args['harmonicRatios'];
    if (rawRatios is List && rawRatios.isNotEmpty) {
      harmonicRatios = rawRatios
          .map((e) => (e as num).toDouble())
          .toList(growable: false);
    }

    PracticeReportEntity? report;
    final rawReport = args['practiceReport'];
    if (rawReport is Map<String, dynamic>) {
      report = PracticeReportEntity.fromMap(rawReport);
    } else if (useLatest) {
      report = ctx.latestPracticeReport;
    }

    final PedagogicalSessionData sessionData;
    if (report != null) {
      sessionData = PedagogicalSessionAggregator.fromPracticeReport(
        report,
        duration: Duration(seconds: durationSeconds),
        spectralCentroidHz: spectralCentroidHz,
        thdPercentage: thdPercentage,
        harmonicRatios: harmonicRatios,
        rhythmMeanBpm: rhythmMeanBpm,
        vocalEvaluation: includeVocal ? ctx.latestVocalEvaluation : null,
        sessionTitle: sessionTitle,
      );
    } else {
      ctx.sessionAggregator.setSpectralTelemetry(
        spectralCentroidHz: spectralCentroidHz,
        thdPercentage: thdPercentage,
        harmonicRatios: harmonicRatios,
      );
      ctx.sessionAggregator.setRhythmMeanBpm(rhythmMeanBpm);
      sessionData = ctx.sessionAggregator.buildSessionData(
        sessionTitle: sessionTitle ?? 'Sesion Pedagogica Headless',
        duration: Duration(seconds: durationSeconds),
        inTuneThresholdCents: ctx.activeProfile.centsTolerance,
      );
    }

    return McpToolResult.json(sessionData.toJson());
  }

  Future<McpToolResult> handleExportVocalCertificatePdf(
    Map<String, dynamic> args,
  ) async {
    final studentName = PedagogyEvalMcpContext.requireString(
      args,
      'studentName',
    );
    final outputPathRaw = PedagogyEvalMcpContext.requireString(
      args,
      'outputPath',
    );
    final outFile = ctx.facade.pathGuard.resolveFile(outputPathRaw);

    final VocalEvaluationResult evaluation;
    final evalRaw = args['evaluation'];
    if (evalRaw is Map<String, dynamic>) {
      evaluation = VocalEvaluationResult.fromJson(evalRaw);
    } else if (ctx.latestVocalEvaluation != null) {
      evaluation = ctx.latestVocalEvaluation!;
    } else {
      throw const McpException.invalidParams(
        'Provide "evaluation" JSON or execute tunner_evaluate_vocal_stability first.',
      );
    }

    final pdfBytes = PedagogicalCertificatePdfGenerator.generateCertificatePdf(
      studentName: studentName,
      evaluation: evaluation,
    );

    await outFile.parent.create(recursive: true);
    await outFile.writeAsBytes(pdfBytes, flush: true);

    return McpToolResult.json({
      'outputPath': outFile.path,
      'byteLength': pdfBytes.length,
      'payloadHashSha256': evaluation.payloadHashSha256,
      'studentName': studentName,
      'overallScore': evaluation.overallScore,
      'classificationLabel': evaluation.classificationLabel,
    });
  }

  Future<McpToolResult> handleExportPedagogicalReportPdf(
    Map<String, dynamic> args,
  ) async {
    final outputPathRaw = PedagogyEvalMcpContext.requireString(
      args,
      'outputPath',
    );
    final outFile = ctx.facade.pathGuard.resolveFile(outputPathRaw);

    final PedagogicalSessionData session;
    final sessionRaw = args['session'];
    if (sessionRaw != null) {
      if (sessionRaw is! Map<String, dynamic>) {
        return McpToolResult.error(
          'Parameter "session" must be a JSON object when provided.',
        );
      }
      session = PedagogicalSessionData.fromJson(sessionRaw);
    } else if (ctx.latestPracticeReport != null) {
      session = PedagogicalSessionAggregator.fromPracticeReport(
        ctx.latestPracticeReport!,
        vocalEvaluation: ctx.latestVocalEvaluation,
      );
    } else {
      return McpToolResult.error(
        'No pedagogical session data available. Provide "session" JSON or execute tunner_practice_evaluate_session first.',
      );
    }

    final configRaw = args['config'];
    final config = configRaw is Map<String, dynamic>
        ? PedagogicalReportConfig.fromJson(configRaw)
        : const PedagogicalReportConfig();

    final pdfBytes = ctx.reportPdfGenerator.generateReportPdf(
      session: session,
      config: config,
    );

    await outFile.parent.create(recursive: true);
    await outFile.writeAsBytes(pdfBytes, flush: true);

    return McpToolResult.json({
      'outputPath': outFile.path,
      'byteLength': pdfBytes.length,
      'pages': config.includeCertificate ? 2 : 1,
      'masteryLevel': session.masteryLevel,
      'sessionTitle': session.sessionTitle,
    });
  }
}
