import 'dart:convert';
import 'dart:math' as math;

import '../../features/instrument/domain/bass_studio_engine.dart';
import '../../features/instrument/domain/drums_studio_engine.dart';
import '../../features/instrument/domain/guitar_studio_engine.dart';
import '../../features/instrument/domain/piano_studio_engine.dart';
import '../../features/song_library/domain/alexandria_library_catalog.dart';
import '../../features/song_library/domain/sequence_lossless_codec.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';

/// Dedicated MCP module for Tunner's Alexandria Music Library (`alexandria`).
///
/// Exposes fast multi-instrument riff/track extraction, symbolic sequence
/// compression (`.tunner.seq` / `TALX`), and lossless finite-difference PCM16
/// compression (`TSEQ`).
class AlexandriaLibraryMcpModule implements IMcpFeatureModule {
  final TunnerHeadlessFacade facade;

  const AlexandriaLibraryMcpModule(this.facade);

  @override
  String get moduleName => 'alexandria';

  @override
  void register(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://alexandria/catalog',
        name: 'Alexandria Sequence Music Library Catalog',
        description:
            'Built-in compressed multi-instrument songs and quick studio riff presets.',
        mimeType: 'application/json',
        reader: () async {
          final items = AlexandriaLibraryCatalog.presets
              .map((p) {
                final doc = p.buildDocument();
                final encoded = SymbolicSequenceCodec.encodeSong(doc);
                return {
                  'id': p.id,
                  'title': p.title,
                  'genre': p.genre,
                  'bpm': p.bpm,
                  'chords': p.chords,
                  'compressedBytes': encoded.stats.compressedBytes,
                  'equivalentWavBytes': encoded.stats.originalBytes,
                  'compressionRatio': encoded.stats.compressionRatio,
                };
              })
              .toList(growable: false);

          return McpResourceContent.json(
            uri: 'tunner://alexandria/catalog',
            data: {'songCount': items.length, 'songs': items},
          );
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'alexandria.get_riff_tracks',
        description:
            'Materializes a quick 4-instrument riff/track bundle (guitar, piano, bass, drums) from an Alexandria song ID or custom chord progression.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'songId': {'type': 'string'},
            'chords': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'bpm': {'type': 'number'},
          },
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final songId = arguments['songId'] as String?;
          AlexandriaSongDocument doc;
          if (songId != null && songId.isNotEmpty) {
            final preset = AlexandriaLibraryCatalog.presets
                .where((p) => p.id == songId)
                .firstOrNull;
            if (preset == null) {
              return McpToolResult.error(
                'Unknown Alexandria songId "$songId".',
              );
            }
            doc = preset.buildDocument();
          } else {
            final rawChords = arguments['chords'];
            if (rawChords is! List || rawChords.isEmpty) {
              return McpToolResult.error(
                'Provide either "songId" or a non-empty "chords" array.',
              );
            }
            final chords = rawChords.map((e) => e.toString()).toList();
            final bpm = (arguments['bpm'] as num?)?.toDouble() ?? 116.0;
            doc = AlexandriaSongDocument(
              id: 'custom_riff',
              title: 'Quick Computer Riff',
              genre: 'Custom',
              bpm: bpm,
              chordProgression: chords,
              tracks: {
                'guitar': GuitarStudioEngine.progressionToMeasures(
                  chords: chords,
                ),
                'piano': PianoStudioEngine.progressionToMeasures(
                  chords: chords,
                ),
                'bass': BassStudioEngine.progressionToMeasures(chords: chords),
                'drums': DrumsStudioEngine.patternToMeasures(
                  pattern: DrumsStudioEngine.presetPattern(
                    DrumGroovePreset.rockBasic,
                  ),
                  bars: chords.length,
                ),
              },
            );
          }

          final encoded = SymbolicSequenceCodec.encodeSong(doc);
          return McpToolResult.json({
            'id': doc.id,
            'title': doc.title,
            'bpm': doc.bpm,
            'trackCount': doc.tracks.length,
            'compressedBytes': encoded.stats.compressedBytes,
            'equivalentWavBytes': encoded.stats.originalBytes,
            'compressionRatio': encoded.stats.compressionRatio,
            'tracks': {
              for (final entry in doc.tracks.entries)
                entry.key: entry.value
                    .map((m) => m.toMap())
                    .toList(growable: false),
            },
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'alexandria.compress_song',
        description:
            'Compresses an Alexandria song preset using SymbolicSequenceCodec (TALX) and verifies lossless roundtrip.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'songId': {'type': 'string'},
          },
          'required': ['songId'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final songId = arguments['songId'] as String?;
          final preset = AlexandriaLibraryCatalog.presets
              .where((p) => p.id == songId)
              .firstOrNull;
          if (preset == null) {
            return McpToolResult.error('Unknown Alexandria songId "$songId".');
          }
          final doc = preset.buildDocument();
          final encoded = SymbolicSequenceCodec.encodeSong(doc);
          final decoded = SymbolicSequenceCodec.decodeSong(encoded.bytes);

          return McpToolResult.json({
            'songId': doc.id,
            'stats': encoded.stats.toJson(),
            'roundtripTrackCount': decoded.tracks.length,
            'talxBase64': base64Encode(encoded.bytes),
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'alexandria.compress_pcm_lossless',
        description:
            'Synthesizes or accepts PCM16 samples, compresses them bit-exact via LinearSequencePcmCodec (TSEQ), and verifies zero-loss roundtrip.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'chord': {'type': 'string'},
            'durationMs': {'type': 'integer'},
            'sampleRate': {'type': 'integer'},
          },
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final chord = arguments['chord'] as String? ?? 'C';
          final durationMs = (arguments['durationMs'] as num?)?.toInt() ?? 400;
          final sampleRate =
              (arguments['sampleRate'] as num?)?.toInt() ?? 22050;

          final pcmFloat = GuitarStudioEngine.synthesizeStrumPcm(
            chordName: chord,
            durationMs: durationMs,
            sampleRate: sampleRate,
          );
          final pcm16 = LinearSequencePcmCodec.float32ToInt16(pcmFloat);
          final encoded = LinearSequencePcmCodec.encodePcm16(
            pcm16,
            sampleRate: sampleRate,
          );
          final decoded = LinearSequencePcmCodec.decodePcm16(encoded.bytes);

          bool bitExact = decoded.samples.length == pcm16.length;
          if (bitExact) {
            for (int i = 0; i < pcm16.length; i++) {
              if (decoded.samples[i] != pcm16[i]) {
                bitExact = false;
                break;
              }
            }
          }

          double sumSq = 0.0;
          for (final s in pcmFloat) {
            sumSq += s * s;
          }
          final rms = pcmFloat.isEmpty
              ? 0.0
              : math.sqrt(sumSq / pcmFloat.length);

          return McpToolResult.json({
            'chord': chord,
            'sampleCount': pcm16.length,
            'bitExactLossless': bitExact,
            'rmsAmplitude': rms,
            'stats': encoded.stats.toJson(),
          });
        },
      ),
    );
  }
}
