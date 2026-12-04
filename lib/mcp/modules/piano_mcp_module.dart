import 'dart:convert';
import 'dart:math' as math;

import '../../features/instrument/domain/instrument_dsp_utils.dart';
import '../../features/instrument/domain/piano_studio_engine.dart';
import '../../features/sheet_music/domain/score_tree.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';

/// Dedicated per-instrument MCP module for Smart Piano (`piano`).
class PianoMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const PianoMcpModule(this.facade);

  @override
  String get moduleName => 'piano';

  @override
  void register(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://piano/chords',
        name: 'Smart Piano Chord Library',
        description:
            'Supported piano chords, inversions, and accompaniment patterns.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://piano/chords',
            data: {
              'instrument': 'piano',
              'chordCount': PianoStudioEngine.chordIntervals.length,
              'chords': PianoStudioEngine.chordIntervals.keys.toList(),
              'inversions': PianoChordInversion.values
                  .map((e) => e.name)
                  .toList(),
              'patterns': PianoCompPattern.values.map((e) => e.name).toList(),
            },
          );
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'piano.get_chord_voicing',
        description:
            'Resolves left-hand bass and right-hand triad/7th MIDI notes, Hz, and solfege names.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chord': {'type': 'string'},
            'baseOctave': {'type': 'integer'},
            'inversion': {'type': 'string'},
          },
          'required': ['chord'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final chord = arguments['chord'] as String?;
          if (chord == null || chord.trim().isEmpty) {
            return McpToolResult.error('Missing required parameter: chord');
          }
          final baseOctave = (arguments['baseOctave'] as num?)?.toInt() ?? 4;
          if (baseOctave < 2 || baseOctave > 6) {
            return McpToolResult.error('baseOctave must be between 2 and 6.');
          }
          final inv = _parseInversion(arguments['inversion'] as String?);
          if (inv == null) {
            return McpToolResult.error(
              'Invalid inversion "${arguments['inversion']}".',
            );
          }
          try {
            final notes = PianoStudioEngine.resolveChordNotes(
              chord,
              baseOctave: baseOctave,
              inversion: inv,
            );
            return McpToolResult.json(
              {
                'chord': chord,
                'baseOctave': baseOctave,
                'inversion': inv.name,
                'notes': notes.map((n) => n.toJson()).toList(growable: false),
              },
              summary:
                  'Resolved piano $chord (${inv.name}, octave $baseOctave).',
            );
          } on ArgumentError catch (e) {
            return McpToolResult.error(e.message.toString());
          }
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'piano.comp_to_score',
        description:
            'Converts a piano chord progression into valid Grand Staff MeasureEntity JSON.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chords': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'baseOctave': {'type': 'integer'},
            'inversion': {'type': 'string'},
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
          final baseOctave = (arguments['baseOctave'] as num?)?.toInt() ?? 4;
          if (baseOctave < 2 || baseOctave > 6) {
            return McpToolResult.error('baseOctave must be between 2 and 6.');
          }
          final inv = _parseInversion(arguments['inversion'] as String?);
          if (inv == null) return McpToolResult.error('Invalid inversion.');
          final pattern = _parsePattern(arguments['pattern'] as String?);
          if (pattern == null) return McpToolResult.error('Invalid pattern.');
          final ts = _parseTimeSignature(arguments['timeSignature'] as String?);
          if (ts == null) return McpToolResult.error('Invalid timeSignature.');

          try {
            final measures = PianoStudioEngine.progressionToMeasures(
              chords: rawChords.map((e) => e.toString()).toList(),
              baseOctave: baseOctave,
              inversion: inv,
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
        name: 'piano.synthesize_chord_wav',
        description:
            'Synthesizes an offline 16-bit mono WAV piano chord and returns base64 WAV + RMS.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chord': {'type': 'string'},
            'baseOctave': {'type': 'integer'},
            'inversion': {'type': 'string'},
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
          final baseOctave = (arguments['baseOctave'] as num?)?.toInt() ?? 4;
          if (baseOctave < 2 || baseOctave > 6) {
            return McpToolResult.error('baseOctave must be between 2 and 6.');
          }
          final inv = _parseInversion(arguments['inversion'] as String?);
          if (inv == null) return McpToolResult.error('Invalid inversion.');
          final durationMs = (arguments['durationMs'] as num?)?.toInt() ?? 800;
          final sampleRate =
              (arguments['sampleRate'] as num?)?.toInt() ?? 22050;

          try {
            final pcm = PianoStudioEngine.synthesizeChordPcm(
              chordName: chord,
              baseOctave: baseOctave,
              inversion: inv,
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

  static PianoChordInversion? _parseInversion(String? raw) {
    if (raw == null || raw.isEmpty) return PianoChordInversion.root;
    for (final v in PianoChordInversion.values) {
      if (v.name == raw) return v;
    }
    return null;
  }

  static PianoCompPattern? _parsePattern(String? raw) {
    if (raw == null || raw.isEmpty) return PianoCompPattern.blockChord;
    for (final v in PianoCompPattern.values) {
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
