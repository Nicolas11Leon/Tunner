import '../../features/pedagogy/domain/ebbinghaus_spaced_repetition_engine.dart';
import '../../features/pedagogy_profiles/domain/adaptive_scaffolding_engine.dart';
import '../../features/pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../features/pedagogy_report/infrastructure/pedagogical_report_pdf_generator.dart';
import '../../features/pedagogy_report/domain/pedagogical_session_aggregator.dart';
import '../../features/practice_evaluator/domain/practice_evaluator_service.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'pedagogy_eval/pedagogy_eval_context.dart';
import 'pedagogy_eval/pedagogy_eval_resources_prompts.dart';
import 'pedagogy_eval/pedagogy_eval_handlers.dart';
import 'pedagogy_eval/pedagogy_eval_tools.dart';

/// MCP feature module exposing Ebbinghaus spaced repetition, vocal stability
/// evaluation, adaptive learner profiles and scaffolding, multidimensional
/// practice evaluation, pedagogical session aggregation, and Pure Dart PDF
/// certificate/report generation.
class PedagogyEvalMcpModule implements IMcpFeatureModule {
  final PedagogyEvalMcpContext _ctx;

  PedagogyEvalMcpModule(
    TunnerHeadlessFacade facade, {
    EbbinghausSpacedRepetitionEngine? ebbinghausEngine,
    AdaptiveScaffoldingEngine? scaffoldingEngine,
    PracticeEvaluatorService? practiceEvaluator,
    PedagogicalSessionAggregator? sessionAggregator,
    PedagogicalReportPdfGenerator? reportPdfGenerator,
    LearnerProfileEntity? initialProfile,
  }) : _ctx = PedagogyEvalMcpContext(
         facade,
         ebbinghausEngine: ebbinghausEngine,
         scaffoldingEngine: scaffoldingEngine,
         practiceEvaluator: practiceEvaluator,
         sessionAggregator: sessionAggregator,
         reportPdfGenerator: reportPdfGenerator,
         initialProfile: initialProfile,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'pedagogy_eval';

  @override
  void register(McpRegistry registry) {
    final rp = PedagogyEvalMcpResourcesPrompts(_ctx);
    final handlers = PedagogyEvalMcpHandlers(_ctx);
    final tools = PedagogyEvalMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
