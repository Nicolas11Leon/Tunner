import '../../../features/ear_training/domain/musical_interval.dart';
import '../../../features/guided_lessons/domain/curated_guided_lessons.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'ear_training_context.dart';

class EarTrainingMcpResourcesPrompts {
  final EarTrainingMcpContext ctx;

  const EarTrainingMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://ear-training/intervals',
        name: 'Canonical Musical Intervals Catalog',
        description:
            'Catalog of all 13 chromatic MusicalInterval entries with 12-EDO and Just Intonation ratios and cents.',
        mimeType: 'application/json',
        reader: () async {
          final intervals = MusicalInterval.values
              .map(
                (i) => {
                  'id': i.name,
                  'semitones': i.semitones,
                  'shortName': i.shortName,
                  'displayName': i.displayName,
                  'equalTemperamentRatio': i.equalTemperamentRatio,
                  'equalTemperamentCents': i.equalTemperamentCents,
                  'justRatio':
                      '${i.justRatioNumerator}/${i.justRatioDenominator}',
                  'justRatioDecimal': i.justRatio,
                  'justCents': i.justCents,
                  'centDifferenceJustVsEqual': i.centDifferenceJustVsEqual,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://ear-training/intervals',
            data: {'count': intervals.length, 'intervals': intervals},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://ear-training/session/state',
        name: 'Active Ear Training Session State',
        description:
            'Live state and performance metrics of the active BlindEarHeadlessSessionController.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://ear-training/session/state',
            data: {
              ...ctx.sessionController.toJson(hideCorrectOption: false),
              'config': EarTrainingMcpContext.serializeEarConfig(
                ctx.sessionController.engine.config,
              ),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://lessons/curated',
        name: 'Curated Guided Lessons Catalog',
        description:
            'Complete catalog of curated interactive guided lessons (CuratedGuidedLessons.all).',
        mimeType: 'application/json',
        reader: () async {
          final lessons = CuratedGuidedLessons.all
              .map((l) => l.toJson())
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://lessons/curated',
            data: {'count': lessons.length, 'lessons': lessons},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://lessons/session/progress',
        name: 'Active Guided Lesson Progress',
        description:
            'Real-time progress state of the active GuidedLessonEvaluator session.',
        mimeType: 'application/json',
        reader: () async {
          final progress = ctx.lessonEvaluator.activeProgress;
          return McpResourceContent.json(
            uri: 'tunner://lessons/session/progress',
            data: {
              'hasActiveLesson': ctx.lessonEvaluator.hasActiveLesson,
              'lessonId': progress?.lesson.id,
              'currentStepIndex': progress?.currentStepIndex,
              'sustainedSeconds': progress?.sustainedSeconds,
              'stepProgressRatio': progress?.stepProgressRatio,
              'overallLessonProgressRatio':
                  progress?.overallLessonProgressRatio,
              'isStepComplete': progress?.isStepComplete ?? false,
              'isLessonComplete': progress?.isLessonComplete ?? false,
              'totalAccumulatedAccuracy': progress?.totalAccumulatedAccuracy,
              'progress': progress?.toJson(),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://tasks/catalog',
        name: 'Pedagogical Task Taxonomy Catalog (TTC)',
        description:
            'Complete in-memory TaskCatalogIndex ordered by canonical TTC code ([DOM].[LVL].[SUB].[SEQ]).',
        mimeType: 'application/json',
        reader: () async {
          final tasks = ctx.taskCatalog.allTasks;
          final multiToolCount = tasks.where((t) => t.isMultiTool).length;
          return McpResourceContent.json(
            uri: 'tunner://tasks/catalog',
            data: {
              'count': tasks.length,
              'multiToolCount': multiToolCount,
              'tasks': tasks.map((t) => t.toJson()).toList(growable: false),
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'adaptive_ear_training_session',
        description:
            'Conducts an adaptive ear-training session driven by Ebbinghaus spaced repetition due items.',
        arguments: const [
          McpPromptArgument(
            name: 'questionCount',
            description:
                'Target number of questions in the session (default 10).',
            required: false,
          ),
          McpPromptArgument(
            name: 'focusCategory',
            description: 'Optional focus intervals or preset (beginner/full).',
            required: false,
          ),
        ],
        builder: (args) async {
          final count = args['questionCount'] ?? '10';
          final focus = args['focusCategory'] ?? 'full';
          return McpPromptResult(
            description:
                'Ebbinghaus-driven adaptive ear-training session workflow.',
            messages: [
              McpPromptMessage.user(
                'Conduct an adaptive ear-training session of $count questions (focus: $focus):\n'
                '1. Read "tunner://pedagogy/ebbinghaus/due" to identify due intervals with lowest cognitive retention R(t).\n'
                '2. Configure the engine via "tunner_ear_training_configure".\n'
                '3. Loop $count times: call "tunner_ear_training_next_question" (prioritizeEbbinghausDue=true), collect the learner response, and evaluate with "tunner_ear_training_submit_choice" or "tunner_ear_training_submit_sung_pitch".\n'
                '4. Summarize accuracyPercentage, bestStreak, averageCentsDeviation, and updated Ebbinghaus retention.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'instrument_calibrated_warmup_generator',
        description:
            'Builds a personalized warmup routine calibrated to the student instrument and active learner profile.',
        arguments: const [
          McpPromptArgument(
            name: 'instrumentId',
            description:
                'Target instrument ID (e.g., flute, bb_trumpet, violin, voice).',
            required: false,
          ),
          McpPromptArgument(
            name: 'rootNote',
            description:
                'Root note for the technical warmup (e.g., Do4, Sol3).',
            required: false,
          ),
          McpPromptArgument(
            name: 'bpm',
            description: 'Starting tempo in BPM (default 72).',
            required: false,
          ),
        ],
        builder: (args) async {
          final instrumentId = args['instrumentId'] ?? 'flute';
          final rootNote = args['rootNote'] ?? 'Do4';
          final bpm = args['bpm'] ?? '72';
          return McpPromptResult(
            description: 'Instrument-calibrated warmup generation workflow.',
            messages: [
              McpPromptMessage.user(
                'Create a calibrated warmup routine for instrument "$instrumentId" starting on $rootNote at $bpm BPM:\n'
                '1. Read "tunner://pedagogy/profiles/active" to retrieve the active centsTolerance.\n'
                '2. Generate a long-tones or major-scale study using "tunner_generate_exercise".\n'
                '3. Adapt a curated lesson with "tunner_adapt_lesson_to_instrument" for "$instrumentId".\n'
                '4. Start the guided session via "tunner_guided_lesson_start" applying the profile tolerance.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'ttc_curriculum_navigator',
        description:
            'Recommends the next conservatory curriculum task from TaskCatalogIndex based on domain, level, and weaknesses.',
        arguments: const [
          McpPromptArgument(
            name: 'domain',
            description: 'Target TTC domain (EAR, RHY, PCH, SGT, HRM, TEC).',
            required: false,
          ),
          McpPromptArgument(
            name: 'level',
            description: 'Target difficulty level (1..5).',
            required: false,
          ),
          McpPromptArgument(
            name: 'instrumentId',
            description: 'Optional instrument ID filter.',
            required: false,
          ),
        ],
        builder: (args) async {
          final domain = args['domain'] ?? 'EAR';
          final level = args['level'] ?? '1';
          final instrumentId = args['instrumentId'] ?? 'any';
          return McpPromptResult(
            description: 'TTC curriculum recommendation workflow.',
            messages: [
              McpPromptMessage.user(
                'Recommend the next pedagogical task for domain "$domain", level $level, instrument "$instrumentId":\n'
                '1. Query "tunner_tasks_search" with the requested domain, level, and instrumentId.\n'
                '2. Inspect the top candidate with "tunner_tasks_get_by_code".\n'
                '3. Present its steps, estimatedDurationMinutes, and if isMultiTool == true explain the interconnectionLinks.',
              ),
            ],
          );
        },
      ),
    );
  }
}
