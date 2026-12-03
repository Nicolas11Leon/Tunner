import '../../../core/dsl/domain/tunner_dsl_diagnostic.dart';
import '../../../core/dsl/domain/tunner_dsl_interpreter.dart';
import '../../../core/dsl/domain/tunner_dsl_lexer.dart';
import '../../../core/dsl/domain/tunner_dsl_parser.dart';
import '../../../core/dsl/domain/tunner_dsl_semantic_validator.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'dsl_terminal_context.dart';
import 'dsl_terminal_handlers.dart';

class DslTerminalMcpTools {
  final DslTerminalMcpContext ctx;
  final DslTerminalMcpHandlers handlers;

  const DslTerminalMcpTools(this.ctx, this.handlers);

  void registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsl_validate',
        description:
            'Lexes and parses Tunner DSL source code without executing side effects, returning AST statement count and diagnostics.',
        inputSchema: {
          'type': 'object',
          'required': ['sourceCode'],
          'properties': {
            'sourceCode': {'type': 'string'},
          },
        },
        handler: (args) async {
          final sourceCode = DslTerminalMcpContext.requireString(
            args,
            'sourceCode',
          );
          final lexer = TunnerDslLexer();
          final tokens = lexer.tokenize(sourceCode);
          final parser = TunnerDslParser();
          final parseResult = parser.parseTokens(tokens);
          final semanticDiagnostics = parseResult.program != null
              ? TunnerDslSemanticValidator()
                    .validate(parseResult.program!)
                    .diagnostics
              : const <TunnerDslDiagnostic>[];
          final allDiagnostics = <TunnerDslDiagnostic>[
            ...lexer.diagnostics,
            ...parseResult.diagnostics,
            ...semanticDiagnostics,
          ];
          final hasErrors = allDiagnostics.any(
            (d) => d.severity == TunnerDslDiagnosticSeverity.error,
          );

          return McpToolResult.json({
            'isValid': !hasErrors && parseResult.program != null,
            'tokenCount': tokens.length,
            'statementCount': parseResult.program?.statements.length ?? 0,
            'diagnostics': allDiagnostics
                .map((d) => d.toJson())
                .toList(growable: false),
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsl_execute',
        description:
            'Parses and executes a Tunner DSL script against StudioOsAudioKernel with configurable dry-run mode and anti-DoS guardrails (maxStatements, maxLoopDepth).',
        inputSchema: {
          'type': 'object',
          'required': ['sourceCode'],
          'properties': {
            'sourceCode': {'type': 'string'},
            'dryRun': {'type': 'boolean', 'default': false},
            'initialBpm': {
              'type': 'number',
              'minimum': 20.0,
              'maximum': 300.0,
              'default': 120.0,
            },
            'maxStatements': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 50000,
              'default': TunnerDslInterpreter.defaultMaxStatements,
            },
            'maxLoopDepth': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 16,
              'default': TunnerDslInterpreter.defaultMaxLoopDepth,
            },
          },
        },
        handler: (args) async {
          final sourceCode = DslTerminalMcpContext.requireString(
            args,
            'sourceCode',
          );
          if (sourceCode.trim().isEmpty) {
            throw const McpException.invalidParams(
              'Parameter "sourceCode" must not be empty.',
            );
          }

          final dryRun = (args['dryRun'] as bool?) ?? false;
          final initialBpm =
              DslTerminalMcpContext.optionalDouble(args, 'initialBpm') ?? 120.0;
          final maxStatements =
              DslTerminalMcpContext.optionalInt(args, 'maxStatements') ??
              TunnerDslInterpreter.defaultMaxStatements;
          final maxLoopDepth =
              DslTerminalMcpContext.optionalInt(args, 'maxLoopDepth') ??
              TunnerDslInterpreter.defaultMaxLoopDepth;

          if (!initialBpm.isFinite || initialBpm < 20.0 || initialBpm > 300.0) {
            throw const McpException.invalidParams(
              'Parameter "initialBpm" must be finite and within [20.0, 300.0].',
            );
          }
          if (maxStatements < 1 || maxStatements > 50000) {
            throw const McpException.invalidParams(
              'Parameter "maxStatements" must be within [1, 50000].',
            );
          }
          if (maxLoopDepth < 1 || maxLoopDepth > 16) {
            throw const McpException.invalidParams(
              'Parameter "maxLoopDepth" must be within [1, 16].',
            );
          }

          final parser = TunnerDslParser();
          final parseResult = parser.parse(sourceCode);
          if (!parseResult.isSuccess || parseResult.program == null) {
            throw McpException.dslExecutionError(
              'Tunner DSL syntax error: ${parseResult.diagnostics.map((d) => d.message).join("; ")}',
              data: {
                'diagnostics': parseResult.diagnostics
                    .map((d) => d.toJson())
                    .toList(growable: false),
              },
            );
          }

          final interpreter = TunnerDslInterpreter(
            defaultKernel: ctx.audioKernel,
            maxStatements: maxStatements,
            maxLoopDepth: maxLoopDepth,
          );
          final report = await interpreter.interpret(
            parseResult.program!,
            kernel: ctx.audioKernel,
            isDryRun: dryRun,
            initialBpm: initialBpm,
            maxStatements: maxStatements,
            maxLoopDepth: maxLoopDepth,
          );

          if (!report.isSuccess) {
            final isSecurityLimit = report.diagnostics.any(
              (d) =>
                  d.message.contains('MAX_STATEMENTS_EXCEEDED') ||
                  d.message.contains('MAX_LOOP_DEPTH_EXCEEDED'),
            );
            if (isSecurityLimit) {
              throw McpException.securityViolation(
                report.warnings.isNotEmpty
                    ? report.warnings.first
                    : 'DSL security guardrail exceeded.',
                data: report.toJson(),
              );
            }
            throw McpException.dslExecutionError(
              report.warnings.isNotEmpty
                  ? report.warnings.first
                  : 'DSL execution failed.',
              data: report.toJson(),
            );
          }

          final payload = <String, dynamic>{
            ...report.toJson(),
            'dryRun': dryRun,
            'activeScheduledTimers':
                ctx.facade.root.kernelBridge.activeScheduledTimerCount,
          };

          if (!dryRun) {
            ctx.facade.emitIpcEvent('dsl.script.executed', {
              'totalStatementsExecuted': report.totalStatementsExecuted,
              'totalScheduledDurationMs': report.totalScheduledDurationMs,
              'generatedEventsCount': report.generatedEvents.length,
            });
          }

          return McpToolResult.json(payload);
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsl_stop_scheduled',
        description:
            'Cancels all active scheduled DSL note/chord timers and dispatches a global stop transport event.',
        inputSchema: const {
          'type': 'object',
          'properties': <String, Object?>{},
        },
        handler: (args) async {
          final before = ctx.facade.root.kernelBridge.activeScheduledTimerCount;
          await ctx.audioKernel.dispatchTransport('stop');
          final remaining =
              ctx.facade.root.kernelBridge.activeScheduledTimerCount;

          final data = {
            'cancelledTimers': before,
            'remainingTimers': remaining,
            'status': 'stopped',
          };
          ctx.facade.emitIpcEvent('dsl.playback.stopped', data);
          return McpToolResult.json(data);
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_dsl_pitch_math',
        description:
            'Computes MIDI note number, equal-temperament frequency in Hz, and optional rhythmic duration in milliseconds.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'pitch': {'type': 'string'},
            'midiNote': {'type': 'integer', 'minimum': 0, 'maximum': 127},
            'referencePitchHz': {
              'type': 'number',
              'minimum': 200.0,
              'maximum': 1000.0,
              'default': 440.0,
            },
            'fraction': {'type': 'string'},
            'bpm': {
              'type': 'number',
              'minimum': 20.0,
              'maximum': 300.0,
              'default': 120.0,
            },
          },
        },
        handler: (args) async {
          final pitch = DslTerminalMcpContext.optionalString(args, 'pitch');
          final midiArg = DslTerminalMcpContext.optionalInt(args, 'midiNote');
          final refHz =
              DslTerminalMcpContext.optionalDouble(args, 'referencePitchHz') ??
              440.0;
          final fraction = DslTerminalMcpContext.optionalString(
            args,
            'fraction',
          );
          final bpm =
              DslTerminalMcpContext.optionalDouble(args, 'bpm') ?? 120.0;

          if (pitch == null && midiArg == null && fraction == null) {
            throw const McpException.invalidParams(
              'Provide at least one of "pitch", "midiNote", or "fraction".',
            );
          }
          if (!refHz.isFinite || refHz < 200.0 || refHz > 1000.0) {
            throw const McpException.invalidParams(
              'Parameter "referencePitchHz" must be finite and within [200.0, 1000.0].',
            );
          }
          if (!bpm.isFinite || bpm < 20.0 || bpm > 300.0) {
            throw const McpException.invalidParams(
              'Parameter "bpm" must be finite and within [20.0, 300.0].',
            );
          }
          if (midiArg != null && (midiArg < 0 || midiArg > 127)) {
            throw const McpException.invalidParams(
              'Parameter "midiNote" must be within [0, 127].',
            );
          }

          int? resolvedMidi = midiArg;
          if (resolvedMidi == null && pitch != null) {
            resolvedMidi = TunnerDslInterpreter.tryPitchToMidi(pitch);
            if (resolvedMidi == null) {
              throw McpException.invalidParams(
                'Invalid pitch "$pitch". Expected scientific or solfege notation (e.g. "C4", "A#4", "Do4").',
              );
            }
          }
          final frequencyHz = resolvedMidi != null
              ? TunnerDslInterpreter.midiToFrequency(
                  resolvedMidi,
                  referencePitchHz: refHz,
                )
              : null;
          double? durationMs;
          if (fraction != null) {
            durationMs = TunnerDslInterpreter.tryCalculateDurationMs(
              fraction,
              bpm,
            );
            if (durationMs == null) {
              throw McpException.invalidParams(
                'Invalid rhythmic fraction "$fraction". Expected a positive fraction with non-zero denominator (e.g. "1/4").',
              );
            }
          }

          return McpToolResult.json({
            'pitch': ?pitch,
            'midiNote': ?resolvedMidi,
            'frequencyHz': ?frequencyHz,
            'referencePitchHz': refHz,
            'fraction': ?fraction,
            'durationMs': ?durationMs,
            if (fraction != null) 'bpm': bpm,
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_os_execute',
        description:
            'Executes a command line through the TunnerOsKernel O(1) domain dispatcher.',
        inputSchema: {
          'type': 'object',
          'required': ['commandLine'],
          'properties': {
            'commandLine': {'type': 'string'},
          },
        },
        handler: (args) async {
          final commandLine = DslTerminalMcpContext.requireString(
            args,
            'commandLine',
          ).trim();
          if (commandLine.isEmpty) {
            throw const McpException.invalidParams(
              'Parameter "commandLine" must be a non-empty string.',
            );
          }

          final result = await ctx.terminalKernel.execute(commandLine);
          final data = {
            'commandLine': commandLine,
            'isSuccess': result.isSuccess,
            'output': result.message,
            'rawOutput': ?result.rawOutput,
            'data': ?result.structuredData,
            'executedAt': result.executedAt.toIso8601String(),
          };

          ctx.facade.emitIpcEvent('terminal.command.executed', {
            'commandLine': commandLine,
            'isSuccess': result.isSuccess,
          });

          return McpToolResult.json(data, summary: result.message);
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_kernel_clear_history',
        description:
            'Clears the in-memory StudioOsAudioKernel acoustic event history.',
        inputSchema: const {
          'type': 'object',
          'properties': <String, Object?>{},
        },
        handler: (args) async {
          ctx.audioKernel.clearHistory();
          return McpToolResult.json({'cleared': true});
        },
      ),
    );
  }
}
