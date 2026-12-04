import 'dart:convert';
import 'dart:math' as math;

import '../../features/instrument/domain/bass_studio_engine.dart';
import '../../features/instrument/domain/instrument_dsp_utils.dart';
import '../../features/sheet_music/domain/score_tree.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';

/// Dedicated per-instrument MCP module for Smart Bass (`bass`).
class BassMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const BassMcpModule(this.facade);

  @override
  String get moduleName => 'bass';

  @override
  void register(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://bass/grooves',
        name: 'Smart Bass Tunings & Grooves',
        description:
            'Supported bass chord roots, tunings, and groove patterns.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://bass/grooves',
            data: {
              'instrument': 'bass',
              'roots': BassStudioEngine.rootPitchClasses.keys.toList(),
              'tunings': BassTuning.values
                  .map((t) => {'id': t.name, 'openMidiNotes': t.openMidiNotes})
                  .toList(),
              'patterns': BassGroovePattern.values.map((p) => p.name).toList(),
            },
          );
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'bass.get_scale_positions',
        description:
            'Resolves root, third, fifth, and octave bass MIDI notes and Hz for a chord.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chord': {'type': 'string'},
            'tuning': {'type': 'string'},
          },
          'required': ['chord'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final chord = arguments['chord'] as String?;
          if (chord == null || chord.trim().isEmpty) {
            return McpToolResult.error('Missing required parameter: chord');
          }
          final tuning = _parseTuning(arguments['tuning'] as String?);
          if (tuning == null) return McpToolResult.error('Invalid tuning.');

          try {
            final notes = BassStudioEngine.resolveChordBassNotes(
              chord,
              tuning: tuning,
            );
            return McpToolResult.json({
              'chord': chord,
              'tuning': tuning.name,
              'notes': notes.map((n) => n.toJson()).toList(growable: false),
            });
          } on ArgumentError catch (e) {
            return McpToolResult.error(e.message.toString());
          }
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'bass.groove_to_score',
        description:
            'Converts a bass chord progression into valid bass-clef MeasureEntity JSON.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chords': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'tuning': {'type': 'string'},
            'pattern': {'type': 'string'},
            'timeSignature': {'type': 'string'},
          },
          'required': ['chords'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final rawChords = arguments['chords'];
          if (rawChords is! List || rawChords.isEmpty) {
            return McpToolResult.error('Parameter "chords" must be non-empty.');
          }
          final tuning = _parseTuning(arguments['tuning'] as String?);
          if (tuning == null) return McpToolResult.error('Invalid tuning.');
          final pattern = _parsePattern(arguments['pattern'] as String?);
          if (pattern == null) return McpToolResult.error('Invalid pattern.');
          final ts = _parseTimeSignature(arguments['timeSignature'] as String?);
          if (ts == null) return McpToolResult.error('Invalid timeSignature.');

          try {
            final measures = BassStudioEngine.progressionToMeasures(
              chords: rawChords.map((e) => e.toString()).toList(),
              tuning: tuning,
              pattern: pattern,
              timeSignature: ts,
            );
            return McpToolResult.json({
              'measureCount': measures.length,
              'allValidMeasures': measures.every((m) => m.isValidMeasure),
              'pattern': pattern.name,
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
        name: 'bass.synthesize_groove_wav',
        description:
            'Synthesizes an offline 16-bit mono WAV bass groove and returns base64 WAV + RMS.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chord': {'type': 'string'},
            'tuning': {'type': 'string'},
            'pattern': {'type': 'string'},
            'durationMs': {'type': 'integer'},
            'sampleRate': {'type': 'integer'},
          },
          'required': ['chord'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final chord = arguments['chord'] as String?;
          if (chord == null || chord.trim().isEmpty) {
            return McpToolResult.error('Missing required parameter: chord');
          }
          final tuning = _parseTuning(arguments['tuning'] as String?);
          if (tuning == null) return McpToolResult.error('Invalid tuning.');
          final pattern = _parsePattern(arguments['pattern'] as String?);
          if (pattern == null) return McpToolResult.error('Invalid pattern.');
          final durationMs = (arguments['durationMs'] as num?)?.toInt() ?? 800;
          final sampleRate =
              (arguments['sampleRate'] as num?)?.toInt() ?? 22050;

          try {
            final pcm = BassStudioEngine.synthesizeGroovePcm(
              chordName: chord,
              tuning: tuning,
              pattern: pattern,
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

  static BassTuning? _parseTuning(String? raw) {
    if (raw == null || raw.isEmpty) return BassTuning.standard4;
    for (final v in BassTuning.values) {
      if (v.name == raw) return v;
    }
    return null;
  }

  static BassGroovePattern? _parsePattern(String? raw) {
    if (raw == null || raw.isEmpty) return BassGroovePattern.rootEighths;
    for (final v in BassGroovePattern.values) {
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
