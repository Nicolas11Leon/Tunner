import '../../../core/dsl/domain/tunner_dsl_interpreter.dart';
import '../../../core/dsl/domain/tunner_dsl_template_catalog.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'dsl_terminal_context.dart';
import 'dsl_terminal_handlers.dart';

class DslTerminalMcpResourcesPrompts {
  final DslTerminalMcpContext ctx;
  final DslTerminalMcpHandlers handlers;

  const DslTerminalMcpResourcesPrompts(this.ctx, this.handlers);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://dsl/templates',
        name: 'Tunner DSL Template Catalog',
        description:
            'Canonical offline catalog of Tunner DSL scripts ready for validation or execution.',
        mimeType: 'application/json',
        reader: () async {
          final templates = TunnerDslTemplateCatalog.allTemplates
              .map(
                (t) => {
                  'id': t.id,
                  'name': t.title,
                  'category': t.category,
                  'defaultBpm': t.defaultBpm,
                  'description': t.description,
                  'assetPath': t.assetPath,
                  'sourceCode': t.sourceCode,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://dsl/templates',
            data: {'count': templates.length, 'templates': templates},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://dsl/grammar',
        name: 'Tunner DSL Grammar Specification',
        description:
            'Structured summary of Tunner DSL statements, targets, units, pitch notations, and execution guardrails.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://dsl/grammar',
            data: {
              'statements': const [
                'tempo <bpm>;',
                'channel <name>;',
                'connect @<source> -> @<destination>;',
                'set @<target>.<param> = <value> [unit];',
                'note <pitch> <fraction>;',
                'chord [<pitch>, ...] <fraction>;',
                'rest <fraction>;',
                'play; | pause; | stop;',
                'loop <count> { <statements> }',
              ],
              'targets': const [
                '@master',
                '@eq',
                '@comp',
                '@synth',
                '@reverb',
                '@spatial',
              ],
              'units': const ['dB', 'ms', 's', 'Hz', 'BPM'],
              'pitchFormats': const [
                'C4',
                'F#5',
                'Eb3',
                'Do4',
                'Sol#4',
                'Sib3',
              ],
              'durationFractions': const [
                '1/1',
                '1/2',
                '1/4',
                '1/8',
                '1/16',
                '1/32',
              ],
              'guardrails': const {
                'defaultMaxStatements':
                    TunnerDslInterpreter.defaultMaxStatements,
                'defaultMaxLoopDepth': TunnerDslInterpreter.defaultMaxLoopDepth,
              },
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://kernel/events',
        name: 'Studio OS Audio Kernel Event History',
        description:
            'Bounded chronological history of acoustic events dispatched through StudioOsAudioKernel.',
        mimeType: 'application/json',
        reader: () async {
          final history = ctx.audioKernel.eventHistory;
          return McpResourceContent.json(
            uri: 'tunner://kernel/events',
            data: {
              'count': history.length,
              'maxHistoryLength': ctx.audioKernel.maxHistoryLength,
              'activeScheduledTimers':
                  ctx.facade.root.kernelBridge.activeScheduledTimerCount,
              'events': history
                  .map(handlers.eventToJson)
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://terminal/domains',
        name: 'Tunner OS Terminal Domains',
        description:
            'Registered command domains in TunnerOsKernel and connectivity status of attached domain ports.',
        mimeType: 'application/json',
        reader: () async {
          final domains = ctx.terminalKernel.registeredDomains.toList()..sort();
          return McpResourceContent.json(
            uri: 'tunner://terminal/domains',
            data: {
              'count': domains.length,
              'domains': domains,
              'attachedPorts': {
                'fileSystem': ctx.terminalKernel.fileSystemRepository != null,
                'matrix': ctx.terminalKernel.matrixService != null,
                'clock': ctx.terminalKernel.clockService != null,
                'synth': ctx.terminalKernel.synthVoicePool != null,
                'score': ctx.terminalKernel.scorePlaybackCoordinator != null,
                'project': ctx.terminalKernel.projectPort != null,
                'earTraining': ctx.terminalKernel.earTrainingEngine != null,
                'vocalEvaluator': ctx.terminalKernel.vocalEvaluator != null,
                'reverb': ctx.terminalKernel.reverbEngine != null,
                'spatial': ctx.terminalKernel.spatialEngine != null,
                'nativeDspBridge': ctx.terminalKernel.nativeDspBridge != null,
              },
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_dsl_compose_and_verify',
        description:
            'Guides the agent to read the Tunner DSL grammar and templates, author a script, validate syntax, dry-run verify duration, and execute safely.',
        arguments: const [
          McpPromptArgument(
            name: 'musicalIdea',
            description:
                'Musical objective (e.g., modal ambient pad in D Dorian, 128 BPM bassline).',
            required: false,
          ),
        ],
        builder: (args) async {
          final idea = args['musicalIdea']?.trim().isNotEmpty == true
              ? args['musicalIdea']!.trim()
              : 'short harmonic progression';
          return McpPromptResult(
            description:
                'Safe Tunner DSL composition and verification workflow.',
            messages: [
              McpPromptMessage.user(
                'Read tunner://dsl/grammar and tunner://dsl/templates first. '
                'Compose a clean Tunner DSL script for "$idea", validate it with tunner_dsl_validate, '
                'verify total duration and zero warnings with tunner_dsl_execute(dryRun: true), '
                'and only then execute it live with tunner_dsl_execute(dryRun: false).',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_os_cli_workflow',
        description:
            'Guides the agent to inspect available Tunner OS terminal domains and chain verified CLI commands.',
        arguments: const [
          McpPromptArgument(
            name: 'objective',
            description:
                'Operational objective (e.g., audit DSP and set clock to 124 BPM).',
            required: false,
          ),
        ],
        builder: (args) async {
          final objective = args['objective']?.trim().isNotEmpty == true
              ? args['objective']!.trim()
              : 'inspect studio status and configure master DSP';
          return McpPromptResult(
            description: 'Tunner OS terminal automation workflow.',
            messages: [
              McpPromptMessage.user(
                'Read tunner://terminal/domains to verify registered command domains and connected ports. '
                'Then execute the required commands via tunner_os_execute to accomplish "$objective", verifying each command result.',
              ),
            ],
          );
        },
      ),
    );
  }
}
