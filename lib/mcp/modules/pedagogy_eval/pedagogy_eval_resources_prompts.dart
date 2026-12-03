import '../../../features/pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'pedagogy_eval_context.dart';

class PedagogyEvalMcpResourcesPrompts {
  final PedagogyEvalMcpContext ctx;

  const PedagogyEvalMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://pedagogy/ebbinghaus/bank',
        name: 'Ebbinghaus Spaced Repetition Bank',
        description:
            'Complete state of all spaced repetition items with current cognitive retention R(t) and due status.',
        mimeType: 'application/json',
        reader: () async {
          final now = DateTime.now();
          final items = ctx.ebbinghaus.allItems
              .map(
                (item) => {
                  ...item.toJson(),
                  'retention': item.retentionAt(now),
                  'isDue': item.isDue(now),
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://pedagogy/ebbinghaus/bank',
            data: {
              'count': items.length,
              'overallRetention': ctx.ebbinghaus.overallRetentionAverage(now),
              'evaluatedAt': now.toIso8601String(),
              'items': items,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://pedagogy/ebbinghaus/due',
        name: 'Ebbinghaus Due Review Queue',
        description:
            'Prioritized queue of due ear-training items ordered from lowest to highest cognitive retention R(t).',
        mimeType: 'application/json',
        reader: () async {
          final now = DateTime.now();
          const targetRetention = 0.90;
          final due = ctx.ebbinghaus.getDueItems(
            now: now,
            targetRetention: targetRetention,
          );
          return McpResourceContent.json(
            uri: 'tunner://pedagogy/ebbinghaus/due',
            data: {
              'dueCount': due.length,
              'targetRetention': targetRetention,
              'evaluatedAt': now.toIso8601String(),
              'items': due
                  .map(
                    (item) => {
                      ...item.toJson(),
                      'retention': item.retentionAt(now),
                      'isDue': true,
                    },
                  )
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://pedagogy/profiles/presets',
        name: 'Learner Profile Presets',
        description:
            'Official adaptive learner profile presets (childPlayful, adultDeliberate, conservatoryMastery).',
        mimeType: 'application/json',
        reader: () async {
          final presets = [
            LearnerProfileEntity.child().toJson(),
            LearnerProfileEntity.adult().toJson(),
            LearnerProfileEntity.conservatory().toJson(),
          ];
          return McpResourceContent.json(
            uri: 'tunner://pedagogy/profiles/presets',
            data: {'count': presets.length, 'presets': presets},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://pedagogy/profiles/active',
        name: 'Active Learner Profile',
        description:
            'Currently active LearnerProfileEntity governing cents tolerance, feedback style, and scaffolding fade-out.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://pedagogy/profiles/active',
            data: ctx.activeProfile.toJson(),
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://practice/reports/latest',
        name: 'Latest Practice Evaluation Report',
        description:
            'Most recent PracticeReportEntity generated in the headless session, including per-note evaluations and critical notes.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://practice/reports/latest',
            data: {
              'hasReport': ctx.latestPracticeReport != null,
              'report': ctx.latestPracticeReport?.toMap(),
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'conservatory_vocal_exam_and_certification',
        description:
            'Conducts a formal sustained-note vocal stability exam, issues clinical-acoustic feedback, and generates a SHA-256 sealed PDF certificate.',
        arguments: const [
          McpPromptArgument(
            name: 'studentName',
            description: 'Full name of the examinee for the certificate.',
            required: false,
          ),
          McpPromptArgument(
            name: 'targetFrequencyHz',
            description: 'Target sustained pitch in Hz (e.g., 440.0 for A4).',
            required: false,
          ),
        ],
        builder: (args) async {
          final studentName = args['studentName'] ?? 'Estudiante';
          final targetHz = args['targetFrequencyHz'] ?? '440.0';
          return McpPromptResult(
            description:
                'Conservatory vocal stability examination and PDF certification workflow.',
            messages: [
              McpPromptMessage.user(
                'Conduct a vocal stability examination for "$studentName" targeting $targetHz Hz:\n'
                '1. Run "tunner_evaluate_vocal_stability" on the captured frequency and amplitude time series.\n'
                '2. Check jitterPercent (<= 1.0%), shimmerPercent (<= 3.5%), and vibrato parameters (4.5-7.0 Hz, 25-75 cents).\n'
                '3. If overallScore >= 65.0, issue an official PDF certificate via "tunner_export_vocal_certificate_pdf".\n'
                '4. If intonation or stability faults are found, diagnose biomechanical corrections using "tunner_scaffolding_evaluate_note".',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'deliberate_practice_post_mortem',
        description:
            'Analyzes a completed score practice session to diagnose rushing/dragging tendencies, critical notes, and corrective drills.',
        arguments: const [
          McpPromptArgument(
            name: 'songTitle',
            description: 'Title of the practiced piece or study.',
            required: false,
          ),
          McpPromptArgument(
            name: 'studentName',
            description: 'Student name for the final PDF report.',
            required: false,
          ),
        ],
        builder: (args) async {
          final songTitle = args['songTitle'] ?? 'Estudio de Practica';
          final studentName = args['studentName'] ?? 'Estudiante';
          return McpPromptResult(
            description:
                'Deliberate practice post-mortem and PDF report workflow.',
            messages: [
              McpPromptMessage.user(
                'Perform a deliberate practice post-mortem for "$songTitle" (student: "$studentName"):\n'
                '1. Execute "tunner_practice_evaluate_session" over all captured note events.\n'
                '2. Inspect criticalNotes, rhythmTendency (rushing/dragging/stable), and trendAnalysisText.\n'
                '3. Run "tunner_scaffolding_evaluate_note" for critical cents deviations to derive biomechanical cues and BPM adjustments.\n'
                '4. Aggregate metrics with "tunner_pedagogy_aggregate_session_report" and export the PDF via "tunner_export_pedagogical_report_pdf".',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'ebbinghaus_daily_review_planner',
        description:
            'Plans and tracks a daily ear-training review session prioritized by Ebbinghaus cognitive retention.',
        arguments: const [
          McpPromptArgument(
            name: 'maxItems',
            description: 'Maximum number of due items to schedule (default 5).',
            required: false,
          ),
        ],
        builder: (args) async {
          final maxItems = args['maxItems'] ?? '5';
          return McpPromptResult(
            description: 'Daily Ebbinghaus cognitive retention review planner.',
            messages: [
              McpPromptMessage.user(
                'Plan today\'s auditory review session (up to $maxItems items):\n'
                '1. Read "tunner://pedagogy/ebbinghaus/due" and select the top $maxItems items with the lowest retention.\n'
                '2. For each attempted item, record performance with "tunner_ebbinghaus_submit_answer".\n'
                '3. Read "tunner://pedagogy/ebbinghaus/bank" at the end and report the improvement in overallRetention.',
              ),
            ],
          );
        },
      ),
    );
  }
}
