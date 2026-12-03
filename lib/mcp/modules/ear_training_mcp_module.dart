import '../../features/ear_training/domain/blind_ear_headless_session_controller.dart';
import '../../features/exercise_generator/domain/algorithmic_exercise_generator.dart';
import '../../features/guided_lessons/domain/guided_lesson_evaluator.dart';
import '../../features/guided_lessons/domain/instrument_pedagogy_adapter_engine.dart';
import '../../features/guided_lessons/domain/task_catalog_index.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import 'ear_training/ear_training_context.dart';
import 'ear_training/ear_training_resources_prompts.dart';
import 'ear_training/ear_training_handlers.dart';
import 'ear_training/ear_training_tools.dart';

/// MCP feature module exposing headless blind ear-training sessions synchronized
/// with Ebbinghaus spaced repetition, algorithmic conservatory exercise generation,
/// instrument-adapted guided lessons, and the TTC pedagogical task catalog.
class EarTrainingMcpModule implements IMcpFeatureModule {
  final EarTrainingMcpContext _ctx;

  EarTrainingMcpModule(
    TunnerHeadlessFacade facade, {
    BlindEarHeadlessSessionController? sessionController,
    AlgorithmicExerciseGenerator? exerciseGenerator,
    GuidedLessonEvaluator? lessonEvaluator,
    InstrumentPedagogyAdapterEngine? pedagogyAdapter,
    TaskCatalogIndex? taskCatalog,
  }) : _ctx = EarTrainingMcpContext(
         facade,
         sessionController: sessionController,
         exerciseGenerator: exerciseGenerator,
         lessonEvaluator: lessonEvaluator,
         pedagogyAdapter: pedagogyAdapter,
         taskCatalog: taskCatalog,
       );

  TunnerHeadlessFacade get facade => _ctx.facade;

  @override
  String get moduleName => 'ear_training';

  @override
  void register(McpRegistry registry) {
    final rp = EarTrainingMcpResourcesPrompts(_ctx);
    final handlers = EarTrainingMcpHandlers(_ctx);
    final tools = EarTrainingMcpTools(_ctx, handlers);
    rp.registerResources(registry);
    tools.registerTools(registry);
    rp.registerPrompts(registry);
  }
}
