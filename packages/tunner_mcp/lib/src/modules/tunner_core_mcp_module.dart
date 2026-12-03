import 'dart:io';

import 'package:tunner_core/tunner_core.dart';

import '../protocol/mcp_error_codes.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';
import '../security/workspace_path_guard.dart';

/// Pure Dart MCP feature module backed strictly by `tunner_core` musical
/// primitives and `WorkspacePathGuard` filesystem sandboxing.
class TunnerCoreMcpModule implements IMcpFeatureModule {
  final WorkspacePathGuard pathGuard;

  const TunnerCoreMcpModule({required this.pathGuard});

  @override
  String get moduleName => 'tunner_core';

  @override
  void register(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://theory/modes',
        name: 'Tunner Diatonic & Minor Modes',
        description:
            'Supported musical scale modes and semitone offsets from tunner_core.',
        mimeType: 'application/json',
        reader: () async => McpResourceContent.json(
          uri: 'tunner://theory/modes',
          data: {
            'modes': KeyMode.values
                .map(
                  (mode) => {
                    'name': mode.name,
                    'semitoneOffsets': mode.semitoneOffsets,
                    'fifthsOffset': mode.fifthsOffset,
                  },
                )
                .toList(growable: false),
          },
        ),
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_theory_note_to_hz',
        description:
            'Converts a spelled musical note (SPN, Latin solfege, or German) to MIDI and frequency in Hz.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'note': {
              'type': 'string',
              'description': 'Musical note name (e.g. A4, Bb3, Do4).',
            },
            'a4Hz': {
              'type': 'number',
              'description':
                  'Optional A4 reference pitch in Hz (default 440.0).',
            },
          },
          'required': ['note'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final rawNote = arguments['note'];
          if (rawNote is! String || rawNote.trim().isEmpty) {
            throw const McpException.invalidParams(
              'Parameter "note" must be a non-empty string.',
            );
          }

          final rawA4 = arguments['a4Hz'];
          final a4Hz = rawA4 == null
              ? PitchConverter.standardA4Hz
              : (rawA4 is num ? rawA4.toDouble() : double.nan);
          if (!a4Hz.isFinite || a4Hz <= 0.0) {
            throw const McpException.invalidParams(
              'Parameter "a4Hz" must be a positive finite number.',
            );
          }

          final SpelledPitch pitch;
          try {
            pitch = PitchConverter.parse(rawNote.trim());
          } on FormatException catch (e) {
            throw McpException.invalidMusicTheory(e.message);
          }

          final freq = PitchConverter.midiToFrequency(pitch.midi, a4: a4Hz);
          return McpToolResult.json({
            'input': rawNote.trim(),
            'spn': pitch.spn,
            'solfege': pitch.solfege,
            'midi': pitch.midi,
            'frequencyHz': freq,
            'a4Hz': a4Hz,
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_theory_hz_to_note',
        description:
            'Converts a positive frequency in Hz to the nearest 12-EDO spelled note and cents deviation.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'frequencyHz': {
              'type': 'number',
              'description': 'Positive finite frequency in Hz.',
            },
            'a4Hz': {
              'type': 'number',
              'description':
                  'Optional A4 reference pitch in Hz (default 440.0).',
            },
            'preferFlats': {
              'type': 'boolean',
              'description': 'Prefer flat spelling over sharp spelling.',
            },
          },
          'required': ['frequencyHz'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final rawFreq = arguments['frequencyHz'];
          final frequencyHz = rawFreq is num ? rawFreq.toDouble() : double.nan;
          if (!frequencyHz.isFinite || frequencyHz <= 0.0) {
            throw const McpException.invalidParams(
              'Parameter "frequencyHz" must be a positive finite number.',
            );
          }

          final rawA4 = arguments['a4Hz'];
          final a4Hz = rawA4 == null
              ? PitchConverter.standardA4Hz
              : (rawA4 is num ? rawA4.toDouble() : double.nan);
          if (!a4Hz.isFinite || a4Hz <= 0.0) {
            throw const McpException.invalidParams(
              'Parameter "a4Hz" must be a positive finite number.',
            );
          }

          final preferFlats = arguments['preferFlats'] as bool? ?? false;
          final resolved = PitchConverter.frequencyToSpelledPitch(
            frequencyHz,
            a4: a4Hz,
            preferFlats: preferFlats,
          );
          return McpToolResult.json({
            'frequencyHz': frequencyHz,
            'spn': resolved.pitch.spn,
            'solfege': resolved.pitch.solfege,
            'midi': resolved.pitch.midi,
            'cents': resolved.cents,
            'a4Hz': a4Hz,
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_theory_scale_notes',
        description:
            'Builds a 7-degree diatonic/minor scale with strict diatonic spelling from a scale spec (e.g. "C4 major", "G#4 harmonic minor").',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'scale': {
              'type': 'string',
              'description':
                  'Scale specification, e.g. "C4 major" or "D4 dorian".',
            },
          },
          'required': ['scale'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final rawScale = arguments['scale'];
          if (rawScale is! String || rawScale.trim().isEmpty) {
            throw const McpException.invalidParams(
              'Parameter "scale" must be a non-empty string.',
            );
          }

          final Scale scale;
          try {
            scale = Scale.parse(rawScale.trim());
          } on FormatException catch (e) {
            throw McpException.invalidMusicTheory(e.message);
          }

          return McpToolResult.json({
            'tonic': scale.tonic.spn,
            'mode': scale.mode.name,
            'semitoneSteps': scale.semitoneSteps,
            'degrees': scale.degrees.map((p) => p.spn).toList(growable: false),
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_workspace_read_file',
        description:
            'Reads a UTF-8 text file inside the sandboxed MCP workspace directory.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'relativePath': {
              'type': 'string',
              'description': 'Relative path inside the workspace.',
            },
          },
          'required': ['relativePath'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final rawPath = arguments['relativePath'];
          if (rawPath is! String || rawPath.trim().isEmpty) {
            throw const McpException.invalidParams(
              'Parameter "relativePath" must be a non-empty string.',
            );
          }
          final file = pathGuard.resolveFile(rawPath);
          if (!file.existsSync()) {
            throw McpException.fileNotFound(
              'File does not exist in workspace: $rawPath',
            );
          }
          final content = file.readAsStringSync();
          return McpToolResult.json({
            'relativePath': pathGuard.resolveRelativePath(rawPath),
            'content': content,
            'byteLength': content.length,
          });
        },
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_workspace_write_file',
        description:
            'Writes a UTF-8 text file inside the sandboxed MCP workspace directory.',
        inputSchema: const {
          'type': 'object',
          'properties': {
            'relativePath': {
              'type': 'string',
              'description': 'Relative path inside the workspace.',
            },
            'content': {
              'type': 'string',
              'description': 'UTF-8 content to write.',
            },
          },
          'required': ['relativePath', 'content'],
          'additionalProperties': false,
        },
        handler: (arguments) async {
          final rawPath = arguments['relativePath'];
          final content = arguments['content'];
          if (rawPath is! String || rawPath.trim().isEmpty) {
            throw const McpException.invalidParams(
              'Parameter "relativePath" must be a non-empty string.',
            );
          }
          if (content is! String) {
            throw const McpException.invalidParams(
              'Parameter "content" must be a string.',
            );
          }
          final file = pathGuard.resolveFile(rawPath);
          if (!file.parent.existsSync()) {
            file.parent.createSync(recursive: true);
          }
          file.writeAsStringSync(content);
          return McpToolResult.json({
            'relativePath': pathGuard.resolveRelativePath(rawPath),
            'bytesWritten': File(file.path).lengthSync(),
          });
        },
      ),
    );
  }
}
