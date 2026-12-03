import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'ear_training_context.dart';
import 'ear_training_handlers.dart';

class EarTrainingMcpTools {
  final EarTrainingMcpContext ctx;
  final EarTrainingMcpHandlers handlers;

  const EarTrainingMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ear_training_configure',
        description:
            'Configures the headless BlindEarTrainerEngine session parameters (intervals, direction, Just Intonation, base frequency range, or preset).',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'preset': {
              'type': 'string',
              'enum': ['beginner', 'full'],
              'description': 'Optional preset configuration.',
            },
            'activeIntervals': {
              'type': 'array',
              'items': {'type': 'string'},
              'description':
                  'List of MusicalInterval names (e.g., majorThird, perfectFifth) or shortNames (e.g., 3M, 5J).',
            },
            'onlyAscending': {'type': 'boolean'},
            'useJustIntonation': {'type': 'boolean'},
            'minBaseFrequencyHz': {'type': 'number'},
            'maxBaseFrequencyHz': {'type': 'number'},
            'resetSession': {
              'type': 'boolean',
              'default': false,
              'description': 'When true, resets streak, score, and history.',
            },
          },
        },
        handler: handlers.handleEarTrainingConfigure,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ear_training_next_question',
        description:
            'Generates the next ear-training interval question, prioritizing due items from EbbinghausSpacedRepetitionEngine when enabled.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'prioritizeEbbinghausDue': {
              'type': 'boolean',
              'default': true,
              'description':
                  'Prioritize due intervals with lowest cognitive retention R(t).',
            },
            'blindMode': {
              'type': 'boolean',
              'default': false,
              'description':
                  'When true, omits correctOptionIndex from response.',
            },
            'targetRetention': {'type': 'number', 'default': 0.90},
          },
        },
        handler: handlers.handleEarTrainingNextQuestion,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ear_training_submit_choice',
        description:
            'Submits an explicit interval choice for the current ear-training question and synchronizes the outcome with EbbinghausSpacedRepetitionEngine.',
        inputSchema: const {
          'type': 'object',
          'required': ['selectedInterval'],
          'properties': {
            'selectedInterval': {
              'type': 'string',
              'description':
                  'MusicalInterval enum name or shortName (e.g., perfectFifth, 5J).',
            },
            'responseTimeMs': {'type': 'integer', 'default': 1200},
            'centsDeviation': {'type': 'number', 'default': 0.0},
            'hasAcousticCents': {'type': 'boolean', 'default': true},
          },
        },
        handler: handlers.handleEarTrainingSubmitChoice,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ear_training_submit_sung_pitch',
        description:
            'Evaluates a sung or played pitch frequency against the current ear-training question, optionally applying the 3-sample vocal stability window, and syncs with Ebbinghaus.',
        inputSchema: const {
          'type': 'object',
          'required': ['sungFrequencyHz'],
          'properties': {
            'sungFrequencyHz': {
              'type': 'number',
              'description': 'Detected sung or played frequency in Hz.',
            },
            'responseTimeMs': {'type': 'integer', 'default': 1800},
            'useStabilityFilter': {
              'type': 'boolean',
              'default': false,
              'description':
                  'When true, feeds ingestSungFrequencySample() requiring 3 consecutive stable samples.',
            },
          },
        },
        handler: handlers.handleEarTrainingSubmitSungPitch,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_generate_exercise',
        description:
            'Generates a deterministic conservatory technical exercise (scale, arpeggio, thirds, long tones) via AlgorithmicExerciseGenerator.',
        inputSchema: const {
          'type': 'object',
          'required': ['rootNote', 'type'],
          'properties': {
            'rootNote': {
              'type': 'string',
              'description':
                  'Starting root note in solfege or scientific pitch (e.g., Do4, C4, Fa#4).',
            },
            'type': {
              'type': 'string',
              'enum': [
                'majorScale',
                'naturalMinorScale',
                'harmonicMinorScale',
                'melodicMinorScale',
                'pentatonicScale',
                'majorArpeggio',
                'minorArpeggio',
                'thirdsIntervals',
                'longTones',
              ],
            },
            'rhythm': {
              'type': 'string',
              'enum': ['quarter', 'eighth', 'sixteenth', 'half', 'whole'],
              'default': 'quarter',
            },
            'bpm': {'type': 'integer', 'default': 80},
            'loadIntoActiveScore': {
              'type': 'boolean',
              'default': false,
              'description':
                  'When true, sets the generated HierarchicalScore as ctx.facade.activeScore.',
            },
          },
        },
        handler: handlers.handleGenerateExercise,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_adapt_lesson_to_instrument',
        description:
            'Adapts a curated GuidedLessonEntity to a target instrument tessitura, transposition, and acoustic family biomechanics via InstrumentPedagogyAdapterEngine.',
        inputSchema: const {
          'type': 'object',
          'required': ['lessonId', 'instrumentId'],
          'properties': {
            'lessonId': {
              'type': 'string',
              'description':
                  'Curated lesson identifier (e.g., lesson_01_master_notes).',
            },
            'instrumentId': {
              'type': 'string',
              'description':
                  'InstrumentProfileEntity id (e.g., flute, bb_trumpet, violin, voice).',
            },
          },
        },
        handler: handlers.handleAdaptLessonToInstrument,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_guided_lesson_start',
        description:
            'Starts a guided lesson evaluation session in GuidedLessonEvaluator from a curated lessonId or customLesson payload, with optional instrument adaptation and custom cents tolerance.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'lessonId': {
              'type': 'string',
              'description': 'Curated lesson ID from CuratedGuidedLessons.',
            },
            'customLesson': {
              'type': 'object',
              'description': 'Custom GuidedLessonEntity JSON payload.',
            },
            'instrumentId': {
              'type': 'string',
              'description':
                  'Optional InstrumentProfileEntity ID to adapt tessitura and tips.',
            },
            'customToleranceCents': {
              'type': 'number',
              'description':
                  'Optional tolerance override in cents (e.g., from active learner profile).',
            },
          },
        },
        handler: handlers.handleGuidedLessonStart,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_guided_lesson_evaluate_sample',
        description:
            'Feeds a real-time or simulated pitch sample into GuidedLessonEvaluator and returns updated sustain progress and step/lesson completion status.',
        inputSchema: const {
          'type': 'object',
          'required': [
            'frequencyHz',
            'cents',
            'detectedNoteName',
            'deltaSeconds',
          ],
          'properties': {
            'frequencyHz': {'type': 'number'},
            'cents': {'type': 'number'},
            'detectedNoteName': {'type': 'string'},
            'deltaSeconds': {'type': 'number'},
          },
        },
        handler: handlers.handleGuidedLessonEvaluateSample,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_tasks_search',
        description:
            'Searches and filters the TaskCatalogIndex by free-text query, domain, level, status, instrumentId, or multi-tool synergy flag.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'query': {'type': 'string'},
            'domain': {
              'type': 'string',
              'description':
                  'TaskDomain code (EAR, RHY, PCH, SGT, HRM, TEC) or enum name.',
            },
            'level': {
              'type': 'integer',
              'description': 'TaskLevel numeric value (1..5).',
            },
            'status': {
              'type': 'string',
              'description':
                  'TaskCompletionStatus id (not_started, in_progress, completed, mastered).',
            },
            'instrumentId': {'type': 'string'},
            'multiToolOnly': {'type': 'boolean', 'default': false},
            'limit': {'type': 'integer', 'default': 20},
          },
        },
        handler: handlers.handleTasksSearch,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_tasks_get_by_code',
        description:
            'Retrieves full details of a pedagogical task by its canonical TTC code (e.g., EAR.01.INTV.001), including steps and multi-tool interconnection links.',
        inputSchema: const {
          'type': 'object',
          'required': ['code'],
          'properties': {
            'code': {
              'type': 'string',
              'description':
                  'Canonical TTC code in [DOM].[LVL].[SUB].[SEQ] format.',
            },
          },
        },
        handler: handlers.handleTasksGetByCode,
      ),
    );
  }
}
