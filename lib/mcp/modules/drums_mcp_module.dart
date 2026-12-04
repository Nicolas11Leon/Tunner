import 'dart:convert';
import 'dart:math' as math;

import '../../features/instrument/domain/drums_studio_engine.dart';
import '../../features/instrument/domain/instrument_dsp_utils.dart';
import '../../features/sheet_music/domain/score_tree.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';

/// Dedicated per-instrument MCP module for Drums Beat Sequencer (`drums`).
class DrumsMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const DrumsMcpModule(this.facade);

  @override
  String get moduleName => 'drums';

  @override
  void register(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://drums/kit',
        name: 'Drums Kit & Groove Presets',
        description:
            'Standard 6-piece drum kit GM MIDI map and built-in 16-step groove presets.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://drums/kit',
            data: {
              'instrument': 'drums',
              'pieces': DrumPiece.values
                  .map(
                    (p) => {
                      'id': p.id,
                      'label': p.label,
                      'midiNote': p.midiNote,
                      'staffNote': p.staffNote,
                    },
                  )
                  .toList(),
              'presets': DrumGroovePreset.values.map((p) => p.name).toList(),
            },
          );
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'drums.get_groove_pattern',
        description:
            'Returns the 16-step drum grid for a built-in groove preset.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'preset': {'type': 'string'},
          },
          'required': ['preset'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final preset = _parsePreset(arguments['preset'] as String?);
          if (preset == null) {
            return McpToolResult.error(
              'Invalid preset "${arguments['preset']}".',
            );
          }
          final grid = DrumsStudioEngine.presetPattern(preset);
          return McpToolResult.json({
            'preset': preset.name,
            'steps': 16,
            'grid': {
              for (final entry in grid.entries)
                entry.key.id: entry.value.toList()..sort(),
            },
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'drums.pattern_to_score',
        description:
            'Converts a drum groove preset into valid rhythmic MeasureEntity JSON.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'preset': {'type': 'string'},
            'bars': {'type': 'integer'},
            'timeSignature': {'type': 'string'},
          },
          'required': ['preset'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final preset = _parsePreset(arguments['preset'] as String?);
          if (preset == null) return McpToolResult.error('Invalid preset.');
          final bars = (arguments['bars'] as num?)?.toInt() ?? 2;
          if (bars < 1 || bars > 16) {
            return McpToolResult.error('bars must be between 1 and 16.');
          }
          final ts = _parseTimeSignature(arguments['timeSignature'] as String?);
          if (ts == null) return McpToolResult.error('Invalid timeSignature.');

          final measures = DrumsStudioEngine.patternToMeasures(
            pattern: DrumsStudioEngine.presetPattern(preset),
            bars: bars,
            timeSignature: ts,
          );
          return McpToolResult.json({
            'measureCount': measures.length,
            'allValidMeasures': measures.every((m) => m.isValidMeasure),
            'preset': preset.name,
            'measures': measures.map((m) => m.toMap()).toList(growable: false),
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'drums.synthesize_pattern_wav',
        description:
            'Synthesizes an offline 16-bit mono WAV drum bar at BPM and returns base64 WAV + RMS.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'preset': {'type': 'string'},
            'bpm': {'type': 'number'},
            'sampleRate': {'type': 'integer'},
          },
          'required': ['preset'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final preset = _parsePreset(arguments['preset'] as String?);
          if (preset == null) return McpToolResult.error('Invalid preset.');
          final bpm = (arguments['bpm'] as num?)?.toDouble() ?? 110.0;
          if (bpm <= 0) return McpToolResult.error('bpm must be positive.');
          final sampleRate =
              (arguments['sampleRate'] as num?)?.toInt() ?? 22050;

          final pcm = DrumsStudioEngine.synthesizePatternPcm(
            pattern: DrumsStudioEngine.presetPattern(preset),
            bpm: bpm,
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
            'preset': preset.name,
            'bpm': bpm,
            'sampleRate': sampleRate,
            'wavByteLength': wav.length,
            'rmsAmplitude': rms,
            'wavBase64': base64Encode(wav),
          });
        },
      ),
    );
  }

  static DrumGroovePreset? _parsePreset(String? raw) {
    if (raw == null || raw.isEmpty) return DrumGroovePreset.rockBasic;
    for (final v in DrumGroovePreset.values) {
      if (v.name == raw) return v;
    }
    return null;
  }

  static TimeSignature? _parseTimeSignature(String? raw) {
    if (raw == null || raw.isEmpty) return TimeSignature.commonTime44;
    for (final ts in TimeSignature.standardSignatures) {
      if (ts.toString() == raw) return ts;
    }
    return null;
  }
}
