import 'dart:convert';
import 'dart:math' as math;

import '../../features/instrument/domain/ensemble_instrument_studio_engine.dart';
import '../../features/instrument/domain/instrument_dsp_utils.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';

/// MCP module exposing the 6 extended GarageBand-style simulable instruments
/// (`strings`, `brass`, `woodwinds`, `synth_pad`, `world_plucked`,
/// `latin_percussion`), bringing Tunner to 10 interactive studios.
class EnsembleStudiosMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const EnsembleStudiosMcpModule(this.facade);

  @override
  String get moduleName => 'ensemble_studios';

  @override
  void register(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://ensemble_studios/catalog',
        name: 'Extended Simulable Instrument Studios Catalog',
        description:
            'Profiles, default octaves, articulations, and acoustic parameters for Tunner 6 extended studios.',
        mimeType: 'application/json',
        reader: () async {
          final items = SimulableStudioInstrument.values
              .map((inst) {
                final p = EnsembleInstrumentStudioEngine.profiles[inst]!;
                return {
                  'id': inst.id,
                  'label': inst.label,
                  'subtitle': inst.subtitle,
                  'defaultOctave': p.defaultOctave,
                  'dualStaff': p.dualStaff,
                  'isPercussiveModal': p.isPercussiveModal,
                };
              })
              .toList(growable: false);

          return McpResourceContent.json(
            uri: 'tunner://ensemble_studios/catalog',
            data: {
              'extendedStudioCount': items.length,
              'totalGarageBandStudios': 4 + items.length,
              'studios': items,
              'articulations': EnsembleArticulation.values
                  .map((a) => a.name)
                  .toList(),
            },
          );
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'ensemble_studios.list_instruments',
        description:
            'Lists all 10 interactive GarageBand-style studios available in Tunner.',
        inputSchema: const {
          'type': 'object',
          'properties': <String, dynamic>{},
          'additionalProperties': false,
        },
        handler: (_) async {
          return McpToolResult.json({
            'coreStudios': ['guitar', 'piano', 'bass', 'drums'],
            'extendedStudios': SimulableStudioInstrument.values
                .map(
                  (e) => {'id': e.id, 'label': e.label, 'subtitle': e.subtitle},
                )
                .toList(growable: false),
            'totalCount': 4 + SimulableStudioInstrument.values.length,
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'ensemble_studios.play_to_score',
        description:
            'Converts a chord progression into valid MeasureEntity JSON for any extended simulable studio.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'instrument': {'type': 'string'},
            'chords': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'articulation': {'type': 'string'},
          },
          'required': ['instrument', 'chords'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final inst = _parseInstrument(arguments['instrument'] as String?);
          if (inst == null) {
            return McpToolResult.error(
              'Invalid instrument "${arguments['instrument']}".',
            );
          }
          final rawChords = arguments['chords'];
          if (rawChords is! List || rawChords.isEmpty) {
            return McpToolResult.error('Parameter "chords" must be non-empty.');
          }
          final art = _parseArticulation(arguments['articulation'] as String?);
          if (art == null) {
            return McpToolResult.error('Invalid articulation.');
          }

          try {
            final measures =
                EnsembleInstrumentStudioEngine.progressionToMeasures(
                  instrument: inst,
                  chords: rawChords.map((e) => e.toString()).toList(),
                  articulation: art,
                );
            return McpToolResult.json({
              'instrument': inst.id,
              'measureCount': measures.length,
              'allValidMeasures': measures.every((m) => m.isValidMeasure),
              'measures': measures
                  .map((m) => m.toMap())
                  .toList(growable: false),
            });
          } on ArgumentError catch (e) {
            return McpToolResult.error(e.message.toString());
          }
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'ensemble_studios.synthesize_wav',
        description:
            'Synthesizes offline 16-bit mono WAV audio for an extended simulable studio.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'instrument': {'type': 'string'},
            'chord': {'type': 'string'},
            'articulation': {'type': 'string'},
            'durationMs': {'type': 'integer'},
            'sampleRate': {'type': 'integer'},
          },
          'required': ['instrument'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final inst = _parseInstrument(arguments['instrument'] as String?);
          if (inst == null) {
            return McpToolResult.error(
              'Invalid instrument "${arguments['instrument']}".',
            );
          }
          final chord = arguments['chord'] as String? ?? 'C';
          final art = _parseArticulation(arguments['articulation'] as String?);
          if (art == null) return McpToolResult.error('Invalid articulation.');
          final durationMs = (arguments['durationMs'] as num?)?.toInt() ?? 400;
          final sampleRate =
              (arguments['sampleRate'] as num?)?.toInt() ?? 22050;

          try {
            final pcm = EnsembleInstrumentStudioEngine.synthesizePcm(
              instrument: inst,
              chordName: chord,
              articulation: art,
              durationMs: durationMs,
              sampleRate: sampleRate,
            );
            final wav = InstrumentDspUtils.encodePcmToWavBytes(
              pcm,
              sampleRate: sampleRate,
            );
            double sumSq = 0.0;
            for (final s in pcm) {
              sumSq += s * s;
            }
            final rms = pcm.isEmpty ? 0.0 : math.sqrt(sumSq / pcm.length);
            return McpToolResult.json({
              'instrument': inst.id,
              'chord': chord,
              'sampleRate': sampleRate,
              'wavByteLength': wav.length,
              'rmsAmplitude': rms,
              'wavBase64': base64Encode(wav),
            });
          } on ArgumentError catch (e) {
            return McpToolResult.error(e.message.toString());
          }
        },
      ),
    );
  }

  static SimulableStudioInstrument? _parseInstrument(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final v in SimulableStudioInstrument.values) {
      if (v.id == raw || v.name == raw) return v;
    }
    return null;
  }

  static EnsembleArticulation? _parseArticulation(String? raw) {
    if (raw == null || raw.isEmpty) return EnsembleArticulation.sustained;
    for (final v in EnsembleArticulation.values) {
      if (v.name == raw) return v;
    }
    return null;
  }
}
