import 'dart:convert';
import 'dart:math' as math;

import '../../features/instrument/domain/guitar_studio_engine.dart';
import '../../features/sheet_music/domain/score_tree.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';

/// Dedicated per-instrument MCP module for Acoustic/Electric Guitar (`guitar`).
///
/// Serves as the canonical template for per-instrument MCP modules in Tunner,
/// exposing chord voicings, tuning/capo resolution, score measure generation,
/// and offline WAV strum synthesis.
class GuitarMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const GuitarMcpModule(this.facade);

  @override
  String get moduleName => 'guitar';

  @override
  void register(McpRegistry registry) {
    _registerResources(registry);
    _registerTools(registry);
  }

  void _registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://guitar/chords',
        name: 'Guitar Studio Chord Library',
        description:
            'Standard guitar chord voicings, supported alternate tunings, and strum/arpeggio patterns.',
        mimeType: 'application/json',
        reader: () async {
          final chords = GuitarStudioEngine.standardChords.values
              .map((c) => c.toJson())
              .toList(growable: false);
          final tunings = GuitarTuning.values
              .map(
                (t) => {
                  'id': t.name,
                  'label': t.label,
                  'openMidiNotes': t.openMidiNotes,
                },
              )
              .toList(growable: false);
          final patterns = GuitarStrumPattern.values
              .map((p) => {'id': p.name, 'label': p.label})
              .toList(growable: false);

          return McpResourceContent.json(
            uri: 'tunner://guitar/chords',
            data: {
              'instrument': 'guitar',
              'chordCount': chords.length,
              'chords': chords,
              'tunings': tunings,
              'patterns': patterns,
            },
          );
        },
      ),
    );
  }

  void _registerTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'guitar.get_chord_voicing',
        description:
            'Resolves fret positions, MIDI notes, frequencies (Hz), and note names for a guitar chord under a tuning and capo.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chord': {
              'type': 'string',
              'description': 'Chord symbol (e.g., C, G, Am, F, Em, D, B7).',
            },
            'tuning': {
              'type': 'string',
              'description':
                  'Tuning id: standard, dropD, dadgad, or openG (default: standard).',
            },
            'capo': {
              'type': 'integer',
              'description': 'Capo fret offset from 0 to 12 (default: 0).',
            },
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
          if (tuning == null) {
            return McpToolResult.error(
              'Invalid tuning "${arguments['tuning']}". Expected one of: ${GuitarTuning.values.map((t) => t.name).join(', ')}',
            );
          }

          final capo = (arguments['capo'] as num?)?.toInt() ?? 0;
          if (capo < 0 || capo > 12) {
            return McpToolResult.error(
              'Invalid capo "$capo". Must be between 0 and 12.',
            );
          }

          try {
            final voicing = GuitarStudioEngine.standardChords[chord];
            final notes = GuitarStudioEngine.resolveChordNotes(
              chord,
              tuning: tuning,
              capo: capo,
            );
            return McpToolResult.json(
              {
                'chord': chord,
                'tuning': tuning.name,
                'capo': capo,
                'frets': voicing?.frets ?? const <int>[],
                'soundingNotes': notes
                    .map((n) => n.toJson())
                    .toList(growable: false),
              },
              summary:
                  'Resolved $chord (${tuning.name}, capo $capo) -> ${notes.length} sounding strings.',
            );
          } on ArgumentError catch (e) {
            return McpToolResult.error(e.message.toString());
          }
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'guitar.strum_to_score',
        description:
            'Converts a guitar chord progression into valid MeasureEntity JSON measures for Tunner ScoreViewer.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chords': {
              'type': 'array',
              'items': {'type': 'string'},
              'description': 'Ordered list of chord symbols.',
            },
            'tuning': {
              'type': 'string',
              'description': 'Tuning id (default: standard).',
            },
            'capo': {
              'type': 'integer',
              'description': 'Capo fret offset 0..12 (default: 0).',
            },
            'pattern': {
              'type': 'string',
              'description':
                  'Strum pattern: downStrum, upStrum, arpeggioPima, or folkBallad.',
            },
            'timeSignature': {
              'type': 'string',
              'description': 'Time signature such as 4/4, 3/4, or 2/4.',
            },
          },
          'required': ['chords'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final rawChords = arguments['chords'];
          if (rawChords is! List || rawChords.isEmpty) {
            return McpToolResult.error(
              'Parameter "chords" must be a non-empty array of chord symbols.',
            );
          }
          final chords = rawChords.map((e) => e.toString()).toList();

          final tuning = _parseTuning(arguments['tuning'] as String?);
          if (tuning == null) {
            return McpToolResult.error(
              'Invalid tuning "${arguments['tuning']}".',
            );
          }

          final pattern = _parsePattern(arguments['pattern'] as String?);
          if (pattern == null) {
            return McpToolResult.error(
              'Invalid pattern "${arguments['pattern']}".',
            );
          }

          final capo = (arguments['capo'] as num?)?.toInt() ?? 0;
          if (capo < 0 || capo > 12) {
            return McpToolResult.error('Capo must be between 0 and 12.');
          }

          final ts = _parseTimeSignature(arguments['timeSignature'] as String?);
          if (ts == null) {
            return McpToolResult.error(
              'Invalid timeSignature "${arguments['timeSignature']}".',
            );
          }

          try {
            final measures = GuitarStudioEngine.progressionToMeasures(
              chords: chords,
              tuning: tuning,
              capo: capo,
              pattern: pattern,
              timeSignature: ts,
            );
            return McpToolResult.json(
              {
                'measureCount': measures.length,
                'allValidMeasures': measures.every((m) => m.isValidMeasure),
                'timeSignature': ts.toString(),
                'pattern': pattern.name,
                'measures': measures
                    .map((m) => m.toMap())
                    .toList(growable: false),
              },
              summary:
                  'Generated ${measures.length} valid guitar score measures (${pattern.name}).',
            );
          } on ArgumentError catch (e) {
            return McpToolResult.error(e.message.toString());
          }
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'guitar.synthesize_chord_wav',
        description:
            'Synthesizes an offline 16-bit mono WAV strum of a guitar chord and returns base64 WAV + acoustic stats.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chord': {'type': 'string'},
            'tuning': {'type': 'string'},
            'capo': {'type': 'integer'},
            'strumDelayMs': {'type': 'number'},
            'durationMs': {'type': 'integer'},
            'sampleRate': {'type': 'integer'},
            'upstroke': {'type': 'boolean'},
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
          if (tuning == null) {
            return McpToolResult.error(
              'Invalid tuning "${arguments['tuning']}".',
            );
          }

          final capo = (arguments['capo'] as num?)?.toInt() ?? 0;
          if (capo < 0 || capo > 12) {
            return McpToolResult.error('Capo must be between 0 and 12.');
          }

          final strumDelayMs =
              (arguments['strumDelayMs'] as num?)?.toDouble() ?? 18.0;
          final durationMs = (arguments['durationMs'] as num?)?.toInt() ?? 1000;
          final sampleRate =
              (arguments['sampleRate'] as num?)?.toInt() ?? 44100;
          final upstroke = arguments['upstroke'] as bool? ?? false;

          try {
            final pcm = GuitarStudioEngine.synthesizeStrumPcm(
              chordName: chord,
              tuning: tuning,
              capo: capo,
              strumDelayMs: strumDelayMs,
              durationMs: durationMs,
              sampleRate: sampleRate,
              upstroke: upstroke,
            );
            final wavBytes = GuitarStudioEngine.encodePcmToWavBytes(
              pcm,
              sampleRate: sampleRate,
            );

            double sumSq = 0.0;
            double peak = 0.0;
            for (final s in pcm) {
              sumSq += s * s;
              final a = s.abs();
              if (a > peak) peak = a;
            }
            final rms = pcm.isEmpty ? 0.0 : math.sqrt(sumSq / pcm.length);

            return McpToolResult.json(
              {
                'chord': chord,
                'tuning': tuning.name,
                'capo': capo,
                'sampleRate': sampleRate,
                'sampleCount': pcm.length,
                'wavByteLength': wavBytes.length,
                'peakAmplitude': peak,
                'rmsAmplitude': rms,
                'wavBase64': base64Encode(wavBytes),
              },
              summary:
                  'Synthesized $chord strum (${wavBytes.length} bytes WAV, RMS ${rms.toStringAsFixed(4)}).',
            );
          } on ArgumentError catch (e) {
            return McpToolResult.error(e.message.toString());
          }
        },
      ),
    );
  }

  static GuitarTuning? _parseTuning(String? raw) {
    if (raw == null || raw.isEmpty) return GuitarTuning.standard;
    for (final t in GuitarTuning.values) {
      if (t.name == raw) return t;
    }
    return null;
  }

  static GuitarStrumPattern? _parsePattern(String? raw) {
    if (raw == null || raw.isEmpty) return GuitarStrumPattern.downStrum;
    for (final p in GuitarStrumPattern.values) {
      if (p.name == raw) return p;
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
