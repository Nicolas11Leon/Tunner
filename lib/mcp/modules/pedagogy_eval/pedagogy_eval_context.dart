import '../../../features/pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import '../../../features/pedagogy/domain/vocal_stability_evaluator.dart';
import '../../../features/pedagogy_profiles/domain/adaptive_scaffolding_engine.dart';
import '../../../features/pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../../features/pedagogy_report/infrastructure/pedagogical_report_pdf_generator.dart';
import '../../../features/pedagogy_report/domain/pedagogical_session_aggregator.dart';
import '../../../features/practice_evaluator/domain/practice_evaluator_service.dart';
import '../../../features/practice_evaluator/domain/practice_report_entity.dart';
import '../../facade/tunner_headless_facade.dart';
import '../../protocol/mcp_error_codes.dart';

class PedagogyEvalMcpContext {
  final TunnerHeadlessFacade facade;
  final EbbinghausSpacedRepetitionEngine ebbinghaus;
  final AdaptiveScaffoldingEngine scaffoldingEngine;
  final PracticeEvaluatorService practiceEvaluator;
  final PedagogicalSessionAggregator sessionAggregator;
  final PedagogicalReportPdfGenerator reportPdfGenerator;
  LearnerProfileEntity activeProfile = LearnerProfileEntity.adult();
  PracticeReportEntity? latestPracticeReport;
  VocalEvaluationResult? latestVocalEvaluation;

  PedagogyEvalMcpContext(
    this.facade, {
    EbbinghausSpacedRepetitionEngine? ebbinghausEngine,
    AdaptiveScaffoldingEngine? scaffoldingEngine,
    PracticeEvaluatorService? practiceEvaluator,
    PedagogicalSessionAggregator? sessionAggregator,
    PedagogicalReportPdfGenerator? reportPdfGenerator,
    LearnerProfileEntity? initialProfile,
  }) : ebbinghaus =
           ebbinghausEngine ?? facade.root.earTrainingTerminalAdapter.engine,
       scaffoldingEngine =
           scaffoldingEngine ?? const AdaptiveScaffoldingEngine(),
       practiceEvaluator =
           practiceEvaluator ?? const PracticeEvaluatorService(),
       sessionAggregator = sessionAggregator ?? PedagogicalSessionAggregator(),
       reportPdfGenerator =
           reportPdfGenerator ?? const PedagogicalReportPdfGenerator() {
    if (initialProfile != null) {
      activeProfile = initialProfile;
    }
  }

  static LearnerProfileEntity resolveProfilePreset(String raw) {
    final clean = raw.trim().toLowerCase();
    switch (clean) {
      case 'child':
      case 'childplayful':
        return LearnerProfileEntity.child();
      case 'adult':
      case 'adultdeliberate':
        return LearnerProfileEntity.adult();
      case 'conservatory':
      case 'conservatorymastery':
        return LearnerProfileEntity.conservatory();
      default:
        throw McpException.invalidParams(
          'Unknown learner profile preset "$raw". Supported: child, adult, conservatory.',
        );
    }
  }

  static EarTrainingCategory parseEarTrainingCategory(String raw) {
    final clean = raw.trim().toLowerCase();
    for (final c in EarTrainingCategory.values) {
      if (c.name.toLowerCase() == clean) return c;
    }
    throw McpException.invalidParams('Unknown EarTrainingCategory: "$raw".');
  }

  static List<double> requireDoubleList(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! List || v.isEmpty) {
      throw McpException.invalidParams(
        'Parameter "$key" must be a non-empty array of numbers.',
      );
    }
    final result = <double>[];
    for (final item in v) {
      if (item is! num || !item.isFinite) {
        throw McpException.invalidParams(
          'All elements in "$key" must be finite numbers.',
        );
      }
      result.add(item.toDouble());
    }
    return result;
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

  static int requireInt(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! num) {
      throw McpException.invalidParams('Parameter "$key" must be an integer.');
    }
    return v.toInt();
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

  static bool requireBool(Map<String, dynamic> args, String key) {
    final v = args[key];
    if (v is! bool) {
      throw McpException.invalidParams('Parameter "$key" must be a boolean.');
    }
    return v;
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
