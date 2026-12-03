import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'pedagogy_eval_context.dart';
import 'pedagogy_eval_handlers.dart';

class PedagogyEvalMcpTools {
  final PedagogyEvalMcpContext ctx;
  final PedagogyEvalMcpHandlers handlers;

  const PedagogyEvalMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ebbinghaus_submit_answer',
        description:
            'Records an ear-training answer in EbbinghausSpacedRepetitionEngine and recalculates stability, ease factor, and next review date.',
        inputSchema: const {
          'type': 'object',
          'required': [
            'itemId',
            'isCorrect',
            'centsError',
            'responseTimeSeconds',
          ],
          'properties': {
            'itemId': {'type': 'string'},
            'isCorrect': {'type': 'boolean'},
            'centsError': {'type': 'number'},
            'responseTimeSeconds': {'type': 'number'},
            'timestamp': {
              'type': 'string',
              'description': 'Optional ISO-8601 evaluation timestamp.',
            },
          },
        },
        handler: handlers.handleEbbinghausSubmitAnswer,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ebbinghaus_add_item',
        description:
            'Adds or updates a custom EarTrainingItemEntity in the EbbinghausSpacedRepetitionEngine bank.',
        inputSchema: const {
          'type': 'object',
          'required': ['id', 'name', 'category', 'semitones', 'centsDeviation'],
          'properties': {
            'id': {'type': 'string'},
            'name': {'type': 'string'},
            'category': {
              'type': 'string',
              'enum': ['interval', 'chord', 'microtone', 'pitch'],
            },
            'semitones': {'type': 'number'},
            'centsDeviation': {'type': 'number'},
          },
        },
        handler: handlers.handleEbbinghausAddItem,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_pedagogy_set_active_profile',
        description:
            'Switches the active LearnerProfileEntity by preset name (child, adult, conservatory) or custom JSON profile.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'preset': {
              'type': 'string',
              'enum': ['child', 'adult', 'conservatory'],
            },
            'customProfile': {
              'type': 'object',
              'description': 'Custom LearnerProfileEntity JSON object.',
            },
          },
        },
        handler: handlers.handleSetActiveProfile,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_evaluate_vocal_stability',
        description:
            'Evaluates sustained vocal phonation series (frequenciesHz and amplitudes) for cents deviation, jitter%, shimmer%, vibrato rate/depth, overall score, and SHA-256 verification hash.',
        inputSchema: const {
          'type': 'object',
          'required': ['frequenciesHz', 'amplitudes', 'targetFrequencyHz'],
          'properties': {
            'frequenciesHz': {
              'type': 'array',
              'items': {'type': 'number'},
            },
            'amplitudes': {
              'type': 'array',
              'items': {'type': 'number'},
            },
            'targetFrequencyHz': {'type': 'number'},
            'analysisFrameRateHz': {'type': 'number', 'default': 50.0},
            'evaluationId': {'type': 'string'},
          },
        },
        handler: handlers.handleEvaluateVocalStability,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_scaffolding_evaluate_note',
        description:
            'Runs AdaptiveScaffoldingEngine.evaluateNote() to compute effective tolerance (with fade-out), biomechanical cues, motivational feedback, and BPM adjustment suggestions.',
        inputSchema: const {
          'type': 'object',
          'required': ['centsDeviation'],
          'properties': {
            'centsDeviation': {'type': 'number'},
            'profile': {
              'description':
                  'Optional preset string ("child", "adult", "conservatory") or LearnerProfileEntity JSON object. Defaults to active profile.',
            },
            'consecutiveSuccesses': {'type': 'integer', 'default': 0},
            'consecutiveErrors': {'type': 'integer', 'default': 0},
          },
        },
        handler: handlers.handleScaffoldingEvaluateNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_practice_evaluate_session',
        description:
            'Evaluates a full practice session note-by-note against expected score notes via PracticeEvaluatorService and produces a multidimensional PracticeReportEntity.',
        inputSchema: const {
          'type': 'object',
          'required': ['songTitle', 'notes'],
          'properties': {
            'songTitle': {'type': 'string'},
            'instrumentName': {
              'type': 'string',
              'default': 'Instrumento Estandar',
            },
            'toleranceCents': {
              'type': 'number',
              'description':
                  'Cents tolerance window (defaults to active learner profile tolerance).',
            },
            'notes': {
              'type': 'array',
              'items': {
                'type': 'object',
                'required': [
                  'expectedNoteName',
                  'detectedNoteName',
                  'detectedFrequency',
                  'detectedCents',
                  'timingDeltaMs',
                ],
                'properties': {
                  'expectedNoteName': {'type': 'string'},
                  'soundingExpectedNoteName': {'type': 'string'},
                  'isRest': {'type': 'boolean', 'default': false},
                  'startTick': {'type': 'integer', 'default': 0},
                  'durationTicks': {'type': 'integer', 'default': 4},
                  'detectedNoteName': {'type': 'string'},
                  'detectedFrequency': {'type': 'number'},
                  'detectedCents': {'type': 'number'},
                  'timingDeltaMs': {'type': 'integer'},
                  'sustainRatio': {'type': 'number', 'default': 1.0},
                },
              },
            },
            'previousSession': {
              'type': 'object',
              'description':
                  'Optional previous PracticeReportEntity JSON for trend analysis.',
            },
          },
        },
        handler: handlers.handlePracticeEvaluateSession,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_pedagogy_aggregate_session_report',
        description:
            'Aggregates a PracticeReportEntity and optional spectral/vocal telemetry into a canonical PedagogicalSessionData JSON report via PedagogicalSessionAggregator.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'sessionTitle': {'type': 'string'},
            'useLatestPracticeReport': {'type': 'boolean', 'default': true},
            'practiceReport': {
              'type': 'object',
              'description':
                  'Optional PracticeReportEntity JSON overriding the latest cached report.',
            },
            'durationSeconds': {'type': 'integer', 'default': 0},
            'spectralCentroidHz': {'type': 'number', 'default': 0.0},
            'thdPercentage': {'type': 'number', 'default': 0.0},
            'harmonicRatios': {
              'type': 'array',
              'items': {'type': 'number'},
            },
            'rhythmMeanBpm': {'type': 'number', 'default': 120.0},
            'includeVocalEvaluation': {'type': 'boolean', 'default': true},
          },
        },
        handler: handlers.handleAggregateSessionReport,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_export_vocal_certificate_pdf',
        description:
            'Generates a Pure Dart ISO 32000-1 PDF 1.4 vocal stability certificate with SHA-256 verification seal and writes it inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'required': ['studentName', 'outputPath'],
          'properties': {
            'studentName': {'type': 'string'},
            'evaluation': {
              'type': 'object',
              'description':
                  'VocalEvaluationResult JSON (optional when tunner_evaluate_vocal_stability was already called).',
            },
            'outputPath': {
              'type': 'string',
              'description':
                  'Workspace-contained destination path for the PDF file.',
            },
          },
        },
        handler: handlers.handleExportVocalCertificatePdf,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_export_pedagogical_report_pdf',
        description:
            'Compiles a Pure Dart ISO 32000-1 PDF 1.4 analytical pedagogical report (and optional conservatory certificate page) and writes it inside the workspace.',
        inputSchema: const {
          'type': 'object',
          'required': ['outputPath'],
          'properties': {
            'session': {
              'type': 'object',
              'description':
                  'PedagogicalSessionData JSON. If omitted, auto-aggregates from latest PracticeReportEntity or sample data.',
            },
            'config': {
              'type': 'object',
              'description': 'Optional PedagogicalReportConfig JSON.',
            },
            'outputPath': {
              'type': 'string',
              'description':
                  'Workspace-contained destination path for the PDF file.',
            },
          },
        },
        handler: handlers.handleExportPedagogicalReportPdf,
      ),
    );
  }
}
