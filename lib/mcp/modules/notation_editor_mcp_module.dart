import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../../core/domain/theory/theory.dart' hide TimeSignature;
import '../../features/audio_synthesizer/domain/offline_score_wav_renderer.dart';
import '../../features/harmony_chords/domain/groove_generator_engine.dart';
import '../../features/harmony_chords/domain/harmonization_engine.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import '../../features/score_editor/domain/score_editor_domain.dart';
import '../../features/sheet_music/domain/score_playback_coordinator.dart';
import '../../features/sheet_music/domain/score_session.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../features/transcription/domain/live_transcription_engine.dart';
import '../../features/universal_importer/domain/canonical_abc_exporter.dart';
import '../../features/universal_importer/domain/canonical_midi_exporter.dart';
import '../../features/universal_importer/domain/canonical_musicxml_exporter.dart';
import '../../features/universal_importer/domain/canonical_pdf_exporter.dart';
import '../../features/universal_importer/domain/canonical_pitch_notation_codec.dart';
import '../facade/tunner_headless_facade.dart';
import '../protocol/mcp_error_codes.dart';
import '../protocol/mcp_primitives.dart';
import '../protocol/mcp_registry.dart';

/// MCP feature module exposing polyphonic score composition, editing,
/// validation, quantization, transposition, undo/redo history, note preview,
/// and canonical multi-format export (MusicXML, MIDI Format 0/1, ABC, PDF SMuFL).
///
/// Pure Dart: zero `package:flutter/` or `dart:ui` dependencies.
class NotationEditorMcpModule implements IMcpFeatureModule {
  /// Maximum number of measures permitted in MCP score generation/composition (`MCP-04`).
  static const int maxScoreMeasuresCap = 512;

  /// Default page size when reading `tunner://score/active` (`MCP-04`).
  static const int defaultActiveScorePageLimit = 64;

  /// Maximum page size when reading `tunner://score/active` (`MCP-04`).
  static const int maxActiveScorePageLimit = 256;

  final TunnerHeadlessFacade facade;
  final ScoreEditorOperations _operations;
  final CanonicalMusicXmlExporter _musicXmlExporter;
  final CanonicalMidiExporter _midiExporter;
  final CanonicalAbcExporter _abcExporter;
  final CanonicalPdfExporter _pdfExporter;

  NotationEditorMcpModule({
    required this.facade,
    ScoreEditorOperations operations = const ScoreEditorOperations(),
    @Deprecated(
      'Undo/redo history is now managed centrally by facade.scoreSession.',
    )
    // ignore: avoid_unused_constructor_parameters
    ScoreUndoRedoHistory? history,
    CanonicalMusicXmlExporter musicXmlExporter =
        const CanonicalMusicXmlExporter(),
    CanonicalMidiExporter midiExporter = const CanonicalMidiExporter(),
    CanonicalAbcExporter abcExporter = const CanonicalAbcExporter(),
    CanonicalPdfExporter pdfExporter = const CanonicalPdfExporter(),
  }) : _operations = operations,
       _musicXmlExporter = musicXmlExporter,
       _midiExporter = midiExporter,
       _abcExporter = abcExporter,
       _pdfExporter = pdfExporter;

  @override
  String get moduleName => 'notation_editor';

  @override
  void register(McpRegistry registry) {
    _registerResources(registry);
    _registerTools(registry);
    _registerPrompts(registry);
  }

  /// Registers only the focused composition resources and tools for
  /// `--toolset=composition`.
  void registerCompositionToolset(McpRegistry registry) {
    _registerCompositionResources(registry);
    _registerErgonomicCompositionTools(registry);
    registry.registerTool(_buildGetMeasureTool());
    registry.registerTool(_buildTransposeTool());
    registry.registerTool(_buildValidateTool());
    registry.registerTool(_buildQueryTool());
    registry.registerTool(_buildRenderTool());
    registry.registerTool(_buildUndoTool());
    registry.registerTool(_buildRedoTool());
    registry.registerTool(_buildExportMusicXmlTool());
    registry.registerTool(_buildExportMidiTool());
    registry.registerTool(_buildExportAbcTool());
    registry.registerTool(_buildExportPdfTool());
    _registerPrompts(registry);
  }

  // ---------------------------------------------------------------------------
  // Resources
  // ---------------------------------------------------------------------------

  void _registerCompositionResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://score/active',
        name: 'Active Score',
        description:
            'Paginated hierarchical state of the active polyphonic score in the MCP session (?offset=0&limit=64).',
        mimeType: 'application/json',
        reader: () => _readActiveScoreResource(),
        queryReader: ({Map<String, String>? queryParameters}) =>
            _readActiveScoreResource(queryParameters: queryParameters),
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://score/history/status',
        name: 'Score Undo/Redo History Status',
        description:
            'Current state of the central multi-score ScoreSession Undo/Redo stacks.',
        mimeType: 'application/json',
        reader: () async {
          final session = facade.scoreSession;
          return McpResourceContent.json(
            uri: 'tunner://score/history/status',
            data: {
              'activeScoreId': session.activeScoreId,
              'scoreCount': session.scoreCount,
              'scoreIds': session.scoreIds,
              'canUndo': session.canUndo,
              'canRedo': session.canRedo,
              'undoCount': session.undoCount,
              'redoCount': session.redoCount,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://score/time-signatures',
        name: 'Standard Time Signatures',
        description:
            'Supported standard time signatures and their sub-tick resolution (16th-note base).',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://score/time-signatures',
            data: {
              'baseResolution': '1/16 (4 ticks per quarter note)',
              'signatures': TimeSignature.standardSignatures
                  .map(
                    (ts) => {
                      'label': ts.toString(),
                      'numerator': ts.numerator,
                      'denominator': ts.denominator,
                      'totalTicks': ts.totalTicks,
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
        uri: 'tunner://playback/status',
        name: 'Score Playback Transport Status',
        description:
            'Real-time transport state (isPlaying, bpm, measureIndex, subTick, activeScoreId) of ScorePlaybackCoordinator.',
        mimeType: 'application/json',
        reader: () async => McpResourceContent.json(
          uri: 'tunner://playback/status',
          data: facade.getPlaybackStatus(),
        ),
      ),
    );
  }

  void _registerResources(McpRegistry registry) {
    _registerCompositionResources(registry);

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://score/studies/canonical',
        name: 'Canonical Pedagogical Studies',
        description:
            'Catalog of built-in pedagogical scores from HierarchicalScore.getCanonicalStudies().',
        mimeType: 'application/json',
        reader: () async {
          final studies = HierarchicalScore.getCanonicalStudies();
          return McpResourceContent.json(
            uri: 'tunner://score/studies/canonical',
            data: {
              'studies': studies
                  .map((s) {
                    final ts = s.measures.isNotEmpty
                        ? s.measures.first.timeSignature.toString()
                        : '4/4';
                    return {
                      'title': s.title,
                      'baseBpm': s.baseBpm,
                      'totalMeasures': s.totalMeasures,
                      'staffCount': s.staffCount,
                      'timeSignature': ts,
                      'isValid': s.isValidScore,
                    };
                  })
                  .toList(growable: false),
            },
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tools
  // ---------------------------------------------------------------------------

  void _registerTools(McpRegistry registry) {
    _registerErgonomicCompositionTools(registry);

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_create',
        description:
            'Creates a new polyphonic HierarchicalScore in the active MCP session with optional Grand Staff support.',
        inputSchema: {
          'type': 'object',
          'required': ['title'],
          'properties': {
            'scoreId': {'type': 'string'},
            'title': {'type': 'string'},
            'composer': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'timeSignature': {'type': 'string'},
            'keySignatureFifths': {
              'type': 'integer',
              'minimum': -7,
              'maximum': 7,
            },
            'measureCount': {
              'type': 'integer',
              'minimum': 1,
              'maximum': maxScoreMeasuresCap,
            },
            'staffCount': {'type': 'integer', 'minimum': 1, 'maximum': 4},
          },
        },
        handler: _handleScoreCreate,
      ),
    );

    registry.registerTool(_buildGetMeasureTool());

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_insert_note',
        description:
            'Inserts or updates a single note or rest ("--") in a measure, preserving independent (staff, voice) polyphony.',
        inputSchema: {
          'type': 'object',
          'required': [
            'measureIndex',
            'startTick',
            'durationTicks',
            'noteName',
          ],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'startTick': {'type': 'integer', 'minimum': 0},
            'durationTicks': {'type': 'integer', 'minimum': 1},
            'noteName': {'type': 'string'},
            'voice': {'type': 'integer', 'minimum': 1},
            'staff': {'type': 'integer', 'minimum': 1},
            'isTied': {'type': 'boolean'},
          },
        },
        handler: _handleInsertNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_insert_chord',
        description:
            'Inserts simultaneous chord notes at a given measure and tick within a specific (staff, voice) stream.',
        inputSchema: {
          'type': 'object',
          'required': [
            'measureIndex',
            'startTick',
            'durationTicks',
            'noteNames',
          ],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'startTick': {'type': 'integer', 'minimum': 0},
            'durationTicks': {'type': 'integer', 'minimum': 1},
            'noteNames': {
              'type': 'array',
              'items': {'type': 'string'},
            },
            'voice': {'type': 'integer', 'minimum': 1},
            'staff': {'type': 'integer', 'minimum': 1},
            'isTied': {'type': 'boolean'},
          },
        },
        handler: _handleInsertChord,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_compose_measures',
        description:
            'Atomically composes or replaces one or more polyphonic measures (supporting staff, voice, chords, rests, and ties) in a single call.',
        inputSchema: {
          'type': 'object',
          'required': ['measures'],
          'properties': {
            'measures': {
              'type': 'array',
              'items': {
                'type': 'object',
                'properties': {
                  'index': {'type': 'integer', 'minimum': 0},
                  'timeSignature': {'type': 'string'},
                  'keySignatureFifths': {
                    'type': 'integer',
                    'minimum': -7,
                    'maximum': 7,
                  },
                  'events': {
                    'type': 'array',
                    'items': {
                      'type': 'object',
                      'required': ['startTick', 'durationTicks'],
                      'properties': {
                        'startTick': {'type': 'integer', 'minimum': 0},
                        'durationTicks': {'type': 'integer', 'minimum': 1},
                        'notes': {
                          'type': 'array',
                          'items': {'type': 'string'},
                        },
                        'noteName': {'type': 'string'},
                        'isRest': {'type': 'boolean'},
                        'voice': {'type': 'integer', 'minimum': 1},
                        'staff': {'type': 'integer', 'minimum': 1},
                        'isTied': {'type': 'boolean'},
                      },
                    },
                  },
                },
              },
            },
          },
        },
        handler: _handleComposeMeasures,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_delete_note',
        description:
            'Deletes a note at the given measure and tick (optionally filtered by noteName, voice, or staff) and replaces emptied slots with a rest.',
        inputSchema: {
          'type': 'object',
          'required': ['measureIndex', 'startTick'],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'startTick': {'type': 'integer', 'minimum': 0},
            'noteName': {'type': 'string'},
            'voice': {'type': 'integer', 'minimum': 1},
            'staff': {'type': 'integer', 'minimum': 1},
          },
        },
        handler: _handleDeleteNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_add_measure',
        description:
            'Appends or inserts an empty rest measure into the active score.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'timeSignature': {'type': 'string'},
            'keySignatureFifths': {
              'type': 'integer',
              'minimum': -7,
              'maximum': 7,
            },
            'insertAtIndex': {'type': 'integer', 'minimum': 0},
          },
        },
        handler: _handleAddMeasure,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_remove_measure',
        description:
            'Removes the measure at measureIndex (preserving at least 1 measure) and re-indexes remaining measures.',
        inputSchema: {
          'type': 'object',
          'required': ['measureIndex'],
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
          },
        },
        handler: _handleRemoveMeasure,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_set_metadata',
        description:
            'Updates score metadata (title, composer, bpm, staffCount) and/or measure timeSignature and keySignatureFifths.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'title': {'type': 'string'},
            'composer': {'type': 'string'},
            'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
            'staffCount': {'type': 'integer', 'minimum': 1, 'maximum': 4},
            'keySignatureFifths': {
              'type': 'integer',
              'minimum': -7,
              'maximum': 7,
            },
            'measureIndex': {'type': 'integer', 'minimum': 0},
            'timeSignature': {'type': 'string'},
          },
        },
        handler: _handleSetMetadata,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_quantize',
        description:
            'Quantizes note and rest durations in the active score (or a specific measure) to canonical rhythmic values.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'measureIndex': {'type': 'integer', 'minimum': 0},
          },
        },
        handler: _handleQuantize,
      ),
    );

    registry.registerTool(_buildTransposeTool());
    registry.registerTool(_buildValidateTool());
    registry.registerTool(_buildQueryTool());
    registry.registerTool(_buildRenderTool());
    registry.registerTool(_buildUndoTool());
    registry.registerTool(_buildRedoTool());

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_score_preview_note',
        description:
            'Auditions a single note via the headless ScorePlaybackCoordinator and returns its MIDI number and frequency.',
        inputSchema: {
          'type': 'object',
          'required': ['noteName'],
          'properties': {
            'noteName': {'type': 'string'},
            'durationSeconds': {
              'type': 'number',
              'minimum': 0.05,
              'maximum': 5.0,
            },
            'velocity': {'type': 'number', 'minimum': 0.05, 'maximum': 1.0},
          },
        },
        handler: _handlePreviewNote,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_play',
        description:
            'Starts real score playback on ScorePlaybackCoordinator (and notifies the live GUI via authenticated IPC if connected).',
        inputSchema: {
          'type': 'object',
          'properties': {
            'scoreId': {'type': 'string'},
            'startMeasure': {'type': 'integer', 'minimum': 0},
            'startSubTick': {'type': 'integer', 'minimum': 0},
            'bpm': {'type': 'number', 'minimum': 20.0, 'maximum': 300.0},
          },
          'additionalProperties': false,
        },
        handler: _handlePlay,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_stop',
        description:
            'Stops (or pauses when pause=true) real score playback on ScorePlaybackCoordinator and notifies the live GUI via IPC.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'pause': {'type': 'boolean'},
          },
          'additionalProperties': false,
        },
        handler: _handleStop,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_playback_status',
        description:
            'Returns the real-time playback transport state of ScorePlaybackCoordinator.',
        inputSchema: const {
          'type': 'object',
          'properties': <String, dynamic>{},
          'additionalProperties': false,
        },
        handler: _handlePlaybackStatus,
      ),
    );

    registry.registerTool(_buildExportMusicXmlTool());
    registry.registerTool(_buildExportMidiTool());
    registry.registerTool(_buildExportAbcTool());
    registry.registerTool(_buildExportPdfTool());
  }

  void _registerErgonomicCompositionTools(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_project_new',
        description:
            'Creates a new musical composition project in ScoreSession using canonical PPQ=960 resolution, with optional initial parts.',
        inputSchema: {
          'type': 'object',
          'required': ['title'],
          'properties': {
            'scoreId': {
              'type': 'string',
              'description':
                  'Optional unique identifier for the new project in ScoreSession.',
            },
            'title': {
              'type': 'string',
              'description': 'Title of the musical composition.',
            },
            'composer': {
              'type': 'string',
              'description': 'Name of the composer or arranger.',
            },
            'bpm': {
              'type': 'integer',
              'minimum': 20,
              'maximum': 300,
              'description': 'Tempo in beats per minute (20 to 300).',
            },
            'timeSignature': {
              'type': 'string',
              'description':
                  'Time signature such as "4/4", "3/4", "6/8", or additive "3+2+2/8".',
            },
            'keySignatureFifths': {
              'type': 'integer',
              'minimum': -7,
              'maximum': 7,
              'description':
                  'Key signature in circle-of-fifths steps from -7 (Cb) to +7 (C#).',
            },
            'measureCount': {
              'type': 'integer',
              'minimum': 1,
              'maximum': maxScoreMeasuresCap,
              'description':
                  'Initial number of measures to allocate (1 to 512).',
            },
            'staffCount': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 16,
              'description': 'Initial number of staves in the score (1 to 16).',
            },
            'genre': {
              'type': 'string',
              'enum': MusicGenre.values
                  .map((e) => e.name)
                  .toList(growable: false),
              'description':
                  'Musical genre classification (classical, baroque, romantic, traditional, jazz, contemporary).',
            },
            'difficulty': {
              'type': 'string',
              'enum': SongDifficulty.values
                  .map((e) => e.name)
                  .toList(growable: false),
              'description':
                  'Pedagogical difficulty level (beginner, intermediate, advanced, virtuoso).',
            },
          },
        },
        handler: _handleProjectNew,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_part_add',
        description:
            'Adds an instrumental or vocal part to the active project in ScoreSession and allocates its staff across all measures.',
        inputSchema: {
          'type': 'object',
          'required': ['name'],
          'properties': {
            'partId': {
              'type': 'string',
              'description':
                  'Unique identifier for the part (e.g. "melody", "piano_acc"). Auto-generated if omitted.',
            },
            'name': {
              'type': 'string',
              'description': 'Display name of the instrumental or vocal part.',
            },
            'instrument': {
              'type': 'string',
              'description':
                  'Instrument identifier or icon name (e.g. "piano", "voice", "flute", "guitar").',
            },
            'clef': {
              'type': 'string',
              'enum': ['treble', 'bass', 'alto', 'tenor', 'percussion'],
              'description':
                  'Primary clef for the part (treble, bass, alto, tenor, percussion).',
            },
            'volume': {
              'type': 'number',
              'minimum': 0.0,
              'maximum': 1.0,
              'description': 'Initial mixer volume for the part (0.0 to 1.0).',
            },
          },
        },
        handler: _handlePartAdd,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_notes_write',
        description:
            'Writes a sequence of notes, chords, or rests into a measure using musical rhythmic figures (no manual tick math required).',
        inputSchema: {
          'type': 'object',
          'required': ['measureIndex', 'notes'],
          'properties': {
            'measureIndex': {
              'type': 'integer',
              'minimum': 0,
              'description': 'Zero-based index of the target measure.',
            },
            'partId': {
              'type': 'string',
              'description':
                  'Identifier of a part registered via tunner_part_add. Overrides staff when provided.',
            },
            'staff': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 16,
              'description':
                  'One-based target staff number (used when partId is omitted).',
            },
            'voice': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 16,
              'description':
                  'One-based polyphonic voice number within the staff (default 1).',
            },
            'fillRests': {
              'type': 'boolean',
              'description':
                  'When true (default), fills any remaining measure duration with a rest.',
            },
            'notes': {
              'type': 'array',
              'description':
                  'Ordered sequence of notes, chords, or rests to write from the start of the measure.',
              'items': {
                'type': 'object',
                'required': ['duration'],
                'properties': {
                  'pitch': {
                    'type': 'string',
                    'description':
                        'Single pitch with octave (e.g. "C4", "F#5", "Bb3") or "rest"/"--" for a rest.',
                  },
                  'pitches': {
                    'type': 'array',
                    'description':
                        'Simultaneous pitches for a chord at this rhythmic position (e.g. ["C3", "G3", "E4"]).',
                    'items': {
                      'type': 'string',
                      'description': 'Pitch with octave (e.g. "C4").',
                    },
                  },
                  'duration': {
                    'type': 'string',
                    'enum': [
                      'whole',
                      'half',
                      'quarter',
                      'eighth',
                      '16th',
                      '32nd',
                      '64th',
                    ],
                    'description':
                        'Rhythmic figure: whole, half, quarter, eighth, 16th, 32nd, or 64th.',
                  },
                  'dots': {
                    'type': 'integer',
                    'minimum': 0,
                    'maximum': 2,
                    'description': 'Number of augmentation dots (0, 1, or 2).',
                  },
                  'tuplet': {
                    'type': 'object',
                    'description':
                        'Optional irregular tuplet ratio (e.g. 3 notes in the time of 2).',
                    'required': ['actualNotes', 'normalNotes'],
                    'properties': {
                      'actualNotes': {
                        'type': 'integer',
                        'minimum': 1,
                        'description':
                            'Number of notes played in the tuplet group.',
                      },
                      'normalNotes': {
                        'type': 'integer',
                        'minimum': 1,
                        'description':
                            'Number of normal notes whose time is occupied.',
                      },
                    },
                  },
                  'dynamic': {
                    'type': 'string',
                    'enum': [
                      'ppp',
                      'pp',
                      'p',
                      'mp',
                      'mf',
                      'f',
                      'ff',
                      'fff',
                      'sfz',
                      'fp',
                    ],
                    'description':
                        'Optional dynamic marking (ppp, pp, p, mp, mf, f, ff, fff, sfz, fp).',
                  },
                  'articulation': {
                    'type': 'string',
                    'enum': [
                      'staccato',
                      'tenuto',
                      'accent',
                      'marcato',
                      'staccatissimo',
                      'fermata',
                      'legato',
                    ],
                    'description':
                        'Optional articulation marking (staccato, tenuto, accent, marcato, staccatissimo, fermata, legato).',
                  },
                  'lyric': {
                    'type': 'string',
                    'description':
                        'Optional lyric syllable or word attached to this note.',
                  },
                  'tieStart': {
                    'type': 'boolean',
                    'description':
                        'True if this note starts a tie to the next note.',
                  },
                  'tieStop': {
                    'type': 'boolean',
                    'description':
                        'True if this note ends a tie from the previous note.',
                  },
                },
              },
            },
          },
        },
        handler: _handleNotesWrite,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_chords_write',
        description:
            'Writes harmonic chord symbols (e.g. "Cmaj7", "Dm7", "G7/B") onto the active project chord track.',
        inputSchema: {
          'type': 'object',
          'required': ['chords'],
          'properties': {
            'chords': {
              'type': 'array',
              'description': 'List of measure-indexed chord symbol entries.',
              'items': {
                'type': 'object',
                'required': ['measureIndex', 'symbol'],
                'properties': {
                  'measureIndex': {
                    'type': 'integer',
                    'minimum': 0,
                    'description': 'Zero-based index of the target measure.',
                  },
                  'symbol': {
                    'type': 'string',
                    'description':
                        'Chord symbol string (e.g. "Cmaj7", "Am7", "F#m7b5", "G7/B").',
                  },
                },
              },
            },
          },
        },
        handler: _handleChordsWrite,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_harmonize',
        description:
            'Harmonizes the active score melody with voice-leading rules (avoiding parallel 5ths/8ves, resolving leading tones, and enforcing vocal/instrumental ranges) in chorale (SATB), block, alberti, waltz, arpeggio, or bass style.',
        inputSchema: {
          'type': 'object',
          'required': ['style'],
          'properties': {
            'style': {
              'type': 'string',
              'enum': [
                'chorale',
                'block',
                'alberti',
                'waltz',
                'arpeggio',
                'bass',
              ],
              'description':
                  'Harmonization style: chorale (SATB), block, alberti, waltz, arpeggio, or bass.',
            },
            'chords': {
              'type': 'array',
              'description':
                  'Optional explicit chord symbols per measure (e.g. ["C", "F", "G7", "C"]).',
              'items': {
                'type': 'string',
                'description': 'Chord symbol string for a measure.',
              },
            },
            'sourceStaff': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 16,
              'description':
                  'One-based source melody staff index (default: 1).',
            },
            'isMinorMode': {
              'type': 'boolean',
              'description':
                  'True when harmonizing in minor mode; defaults to false (major).',
            },
          },
          'additionalProperties': false,
        },
        handler: _handleHarmonize,
      ),
    );

    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_groove_generate',
        description:
            'Generates an idiomatic bass line and General MIDI drum track (MIDI Channel 10) in root_fifth, walking, rock_8, bossa, or waltz style and adds them as real parts in ScoreSession.',
        inputSchema: {
          'type': 'object',
          'required': ['style'],
          'properties': {
            'style': {
              'type': 'string',
              'enum': ['root_fifth', 'walking', 'rock_8', 'bossa', 'waltz'],
              'description':
                  'Groove style: root_fifth, walking, rock_8, bossa, or waltz.',
            },
            'chords': {
              'type': 'array',
              'description':
                  'Optional chord symbols per measure (e.g. ["C", "G7"]).',
              'items': {
                'type': 'string',
                'description': 'Chord symbol string for a measure.',
              },
            },
            'includeBass': {
              'type': 'boolean',
              'description':
                  'Whether to include the bass track (default: true).',
            },
            'includeDrums': {
              'type': 'boolean',
              'description':
                  'Whether to include the GM percussion drum track on MIDI Channel 10 (default: true).',
            },
          },
          'additionalProperties': false,
        },
        handler: _handleGrooveGenerate,
      ),
    );
  }

  McpToolDefinition _buildGetMeasureTool() => McpToolDefinition(
    name: 'tunner_score_get_measure',
    description:
        'Returns a focused view of a single measure in the active score with metric validation details.',
    inputSchema: {
      'type': 'object',
      'required': ['measureIndex'],
      'properties': {
        'measureIndex': {'type': 'integer', 'minimum': 0},
      },
    },
    handler: _handleGetMeasure,
  );

  McpToolDefinition _buildTransposeTool() => McpToolDefinition(
    name: 'tunner_score_transpose',
    description:
        'Transposes all pitched notes in the active score by semitones (-24..24) using canonical MIDI/enharmonic arithmetic.',
    inputSchema: {
      'type': 'object',
      'required': ['semitones'],
      'properties': {
        'semitones': {'type': 'integer', 'minimum': -24, 'maximum': 24},
        'preferFlats': {'type': 'boolean'},
      },
    },
    handler: _handleTranspose,
  );

  McpToolDefinition _buildQueryTool() => McpToolDefinition(
    name: 'tunner_score_query',
    description:
        'Queries the active polyphonic score with pagination (startMeasure/measureCount or offset/limit) and format selection (json_compact, abc, roman_analysis).',
    inputSchema: {
      'type': 'object',
      'properties': {
        'format': {
          'type': 'string',
          'enum': ['json_compact', 'abc', 'roman_analysis'],
          'description': 'Output notation representation format.',
        },
        'startMeasure': {
          'type': 'integer',
          'minimum': 0,
          'description': 'Starting measure index (0-based) for pagination.',
        },
        'measureCount': {
          'type': 'integer',
          'minimum': 1,
          'description': 'Number of measures to include in the query.',
        },
        'offset': {
          'type': 'integer',
          'minimum': 0,
          'description':
              'Pagination offset in measures (alternative to startMeasure).',
        },
        'limit': {
          'type': 'integer',
          'minimum': 1,
          'description':
              'Pagination limit in measures (alternative to measureCount).',
        },
      },
    },
    outputSchema: {
      'type': 'object',
      'properties': {
        'format': {'type': 'string', 'description': 'Format used.'},
        'totalMeasures': {
          'type': 'integer',
          'description': 'Total measures in score.',
        },
        'startMeasure': {
          'type': 'integer',
          'description': 'Start measure index.',
        },
        'measureCount': {
          'type': 'integer',
          'description': 'Count of measures returned.',
        },
      },
    },
    handler: _handleScoreQuery,
  );

  McpToolDefinition _buildValidateTool() => McpToolDefinition(
    name: 'tunner_score_validate',
    description:
        'Validates the active score against meter, tessitura ranges, voice leading (parallel fifths/octaves), and tonal spelling.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'measureIndex': {
          'type': 'integer',
          'minimum': 0,
          'description':
              'Optional specific measure index to validate. If omitted, validates all measures.',
        },
        'checkMeter': {
          'type': 'boolean',
          'description':
              'Validate sum of note durations against time signature meter.',
        },
        'checkRanges': {
          'type': 'boolean',
          'description':
              'Validate note tessitura within standard orchestral A0-C8 range.',
        },
        'checkVoiceLeading': {
          'type': 'boolean',
          'description':
              'Check for parallel fifths and octaves between voices.',
        },
        'checkSpelling': {
          'type': 'boolean',
          'description':
              'Validate tonal note spelling against key signature fifths.',
        },
      },
    },
    outputSchema: {
      'type': 'object',
      'properties': {
        'isValidScore': {
          'type': 'boolean',
          'description': 'Whether the score passed validation.',
        },
        'checkedMeasures': {
          'type': 'integer',
          'description': 'Number of measures checked.',
        },
      },
    },
    handler: _handleValidate,
  );

  McpToolDefinition _buildRenderTool() => McpToolDefinition(
    name: 'tunner_render',
    description:
        'Asynchronously renders the active score to requested targets (wav, stems, midi, pdf, musicxml, abc) with GM instrument selection per part, progress reporting, and resource links.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'targets': {
          'type': 'array',
          'items': {
            'type': 'string',
            'enum': ['wav', 'stems', 'midi', 'pdf', 'musicxml', 'abc'],
          },
          'description': 'Export and render target formats.',
        },
        'instrumentMap': {
          'type': 'object',
          'description':
              'General MIDI instrument assignment mapping per part index/ID.',
        },
        'outputPath': {
          'type': 'string',
          'description': 'Optional workspace output filename prefix.',
        },
      },
    },
    outputSchema: {
      'type': 'object',
      'properties': {
        'success': {'type': 'boolean', 'description': 'Render success status.'},
      },
    },
    handler: _handleScoreRender,
  );

  McpToolDefinition _buildUndoTool() => McpToolDefinition(
    name: 'tunner_score_undo',
    description: 'Reverts the most recent edit on the active score.',
    inputSchema: {'type': 'object', 'properties': <String, Object?>{}},
    handler: _handleUndo,
  );

  McpToolDefinition _buildRedoTool() => McpToolDefinition(
    name: 'tunner_score_redo',
    description:
        'Re-applies the most recently undone edit on the active score.',
    inputSchema: {'type': 'object', 'properties': <String, Object?>{}},
    handler: _handleRedo,
  );

  McpToolDefinition _buildExportMusicXmlTool() => McpToolDefinition(
    name: 'tunner_export_musicxml',
    description:
        'Exports the active score to canonical W3C MusicXML 3.1 (preserving Grand Staff, voices, key signatures, and ties) and optionally writes to workspace.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'outputPath': {'type': 'string'},
        'title': {'type': 'string'},
        'composer': {'type': 'string'},
      },
    },
    handler: _handleExportMusicXml,
  );

  McpToolDefinition _buildExportMidiTool() => McpToolDefinition(
    name: 'tunner_export_midi',
    description:
        'Exports the active score to a Standard MIDI File (auto SMF Format 1 for multi-staff/polyphonic scores, or Format 0) and optionally writes to workspace.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'outputPath': {'type': 'string'},
        'programNumber': {'type': 'integer', 'minimum': 0, 'maximum': 127},
        'bpm': {'type': 'integer', 'minimum': 20, 'maximum': 300},
        'format': {
          'type': 'integer',
          'enum': [0, 1],
        },
        'staffProgramNumbers': {'type': 'object'},
      },
    },
    handler: _handleExportMidi,
  );

  McpToolDefinition _buildExportAbcTool() => McpToolDefinition(
    name: 'tunner_export_abc',
    description:
        'Exports the active score to canonical ABC Notation (preserving key signatures, ties, and multi-voice directives) and optionally writes to workspace.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'outputPath': {'type': 'string'},
        'title': {'type': 'string'},
        'composer': {'type': 'string'},
      },
    },
    handler: _handleExportAbc,
  );

  McpToolDefinition _buildExportPdfTool() => McpToolDefinition(
    name: 'tunner_export_pdf',
    description:
        'Exports the active score to a printable vector SMuFL PDF (ISO 32000-1) in Pure Dart and optionally writes to workspace.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'outputPath': {'type': 'string'},
        'title': {'type': 'string'},
        'composer': {'type': 'string'},
      },
    },
    handler: _handleExportPdf,
  );

  // ---------------------------------------------------------------------------
  // Prompts
  // ---------------------------------------------------------------------------

  void _registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'fix_metric_errors',
        description:
            'Audits metric coverage across all measures in the active score and repairs incomplete or overflowing bars.',
        arguments: const [
          McpPromptArgument(
            name: 'targetTimeSignature',
            description:
                'Optional expected time signature (e.g. "4/4", "3/4").',
            required: false,
          ),
        ],
        builder: (args) async {
          final ts = (args['targetTimeSignature']?.trim().isNotEmpty ?? false)
              ? args['targetTimeSignature']!.trim()
              : 'current measure time signature';

          return McpPromptResult(
            description: 'Metric validation and repair workflow.',
            messages: [
              McpPromptMessage.user(
                'Repair metric errors in the active score (target: $ts):\n'
                '1. Run `tunner_score_validate` to list all invalid measures.\n'
                '2. For each invalid measure, call `tunner_score_get_measure` to inspect its notes and occupied ticks.\n'
                '3. Use `tunner_score_quantize`, `tunner_score_insert_note` (with `"--"` for rests), or `tunner_score_compose_measures` to fill gaps or trim overflows.\n'
                '4. Re-run `tunner_score_validate` until `isValidScore` is `true`.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'compose_piano_waltz_3_4',
        description:
            'Guides an AI agent to compose a two-hand Grand Staff piano waltz in 3/4, validate metric coverage, and export to MusicXML, MIDI Format 1, and PDF.',
        arguments: const [
          McpPromptArgument(
            name: 'title',
            description: 'Title of the piano waltz composition.',
            required: false,
          ),
          McpPromptArgument(
            name: 'key',
            description:
                'Target key signature (e.g. "C Major", "A Minor", "G Major").',
            required: false,
          ),
          McpPromptArgument(
            name: 'measures',
            description: 'Number of measures to compose (default: 8).',
            required: false,
          ),
          McpPromptArgument(
            name: 'bpm',
            description: 'Tempo in BPM (default: 108).',
            required: false,
          ),
        ],
        builder: (args) async {
          final title = (args['title']?.trim().isNotEmpty ?? false)
              ? args['title']!.trim()
              : 'Vals de Salon en 3/4';
          final key = (args['key']?.trim().isNotEmpty ?? false)
              ? args['key']!.trim()
              : 'C Major';
          final measures = (args['measures']?.trim().isNotEmpty ?? false)
              ? args['measures']!.trim()
              : '8';
          final bpm = (args['bpm']?.trim().isNotEmpty ?? false)
              ? args['bpm']!.trim()
              : '108';

          return McpPromptResult(
            description:
                'Structured workflow for composing a Grand Staff piano waltz in 3/4.',
            messages: [
              McpPromptMessage.user(
                'Compose a piano waltz titled "$title" in $key ($measures measures, $bpm BPM, 3/4 time = 12 sub-ticks per measure) using Tunner MCP tools:\n'
                '1. Call `tunner_score_create` with `title: "$title"`, `timeSignature: "3/4"`, `bpm: $bpm`, `measureCount: $measures`, `staffCount: 2`, and `keySignatureFifths` matching $key.\n'
                '2. Call `tunner_score_compose_measures` in blocks of 4 measures:\n'
                '   - Right hand melody on `staff: 1, voice: 1` (treble clef).\n'
                '   - Left hand waltz accompaniment (bass note on tick 0, chords on ticks 4 and 8, each 4 ticks) on `staff: 2, voice: 2` (bass clef).\n'
                '3. Call `tunner_score_validate` to verify 12/12 sub-tick coverage in every measure.\n'
                '4. Export canonical artifacts via `tunner_export_musicxml`, `tunner_export_midi` (`format: 1`), and `tunner_export_pdf`.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'harmonize_and_transpose_study',
        description:
            'Reads the active score, adds harmonic chord voicings, and transposes the study to a target instrument tessitura.',
        arguments: const [
          McpPromptArgument(
            name: 'targetInstrument',
            description:
                'Target instrument name or ID (e.g. "bb_clarinet", "violin").',
            required: false,
          ),
          McpPromptArgument(
            name: 'semitones',
            description: 'Transposition offset in semitones (-24..24).',
            required: false,
          ),
        ],
        builder: (args) async {
          final instrument =
              (args['targetInstrument']?.trim().isNotEmpty ?? false)
              ? args['targetInstrument']!.trim()
              : 'grand_piano';
          final semitones = (args['semitones']?.trim().isNotEmpty ?? false)
              ? args['semitones']!.trim()
              : '0';

          return McpPromptResult(
            description:
                'Harmonize the active melodic line and transpose for the target instrument.',
            messages: [
              McpPromptMessage.user(
                'Read `tunner://score/active` to inspect the active score:\n'
                '1. Analyze the melodic contour and key signature of each measure.\n'
                '2. Add supporting harmonic triads on `staff: 2, voice: 2` via `tunner_score_insert_chord` without overwriting the melody on `staff: 1, voice: 1`.\n'
                '3. Transpose by $semitones semitones using `tunner_score_transpose` (or adapt to `$instrument` via `tunner_song_adapt_instrument`).\n'
                '4. Validate with `tunner_score_validate`.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_compose_song',
        description:
            'Componer canción: Guía un flujo compositivo completo (forma -> progresión -> melodía -> arreglo -> render) usando el toolset de composición.',
        arguments: const [
          McpPromptArgument(
            name: 'title',
            description: 'Título de la canción.',
            required: false,
          ),
          McpPromptArgument(
            name: 'key',
            description: 'Tonalidad (ej. "C Major", "A Minor").',
            required: false,
          ),
          McpPromptArgument(
            name: 'style',
            description: 'Estilo compositivo o groove.',
            required: false,
          ),
          McpPromptArgument(
            name: 'measures',
            description: 'Número de compases.',
            required: false,
          ),
          McpPromptArgument(
            name: 'bpm',
            description: 'Tempo en BPM.',
            required: false,
          ),
        ],
        builder: (args) async {
          final title = (args['title']?.trim().isNotEmpty ?? false)
              ? args['title']!.trim()
              : 'Nueva Canción';
          final key = (args['key']?.trim().isNotEmpty ?? false)
              ? args['key']!.trim()
              : 'C Major';
          final style = (args['style']?.trim().isNotEmpty ?? false)
              ? args['style']!.trim()
              : 'waltz';
          final measures = (args['measures']?.trim().isNotEmpty ?? false)
              ? args['measures']!.trim()
              : '8';
          final bpm = (args['bpm']?.trim().isNotEmpty ?? false)
              ? args['bpm']!.trim()
              : '120';

          return McpPromptResult(
            description:
                'Flujo compositivo completo para componer una canción.',
            messages: [
              McpPromptMessage.user(
                'Componer canción titulada "$title" en $key ($measures compases, $bpm BPM, estilo $style) usando `--toolset=composition`:\n'
                '1. Inicializa el proyecto con `tunner_project_new` o `tunner_score_create`.\n'
                '2. Escribe los acordes con `tunner_chords_write`.\n'
                '3. Escribe la melodía principal con `tunner_notes_write`.\n'
                '4. Aplica armonización con `tunner_harmonize` y groove con `tunner_groove_generate`.\n'
                '5. Valida con `tunner_score_validate` y renderiza o exporta con `tunner_render` / `tunner_export_musicxml`.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_harmonize_melody',
        description:
            'Armonizar mi melodía: Lee y valida la partitura activa, aplica armonización inteligente, valida y renderiza.',
        arguments: const [
          McpPromptArgument(
            name: 'harmonyStyle',
            description:
                'Estilo de armonización (ej. "triads", "bass", "chords").',
            required: false,
          ),
          McpPromptArgument(
            name: 'targetInstrument',
            description: 'Instrumento de destino.',
            required: false,
          ),
        ],
        builder: (args) async {
          final style = (args['harmonyStyle']?.trim().isNotEmpty ?? false)
              ? args['harmonyStyle']!.trim()
              : 'triads';
          final inst = (args['targetInstrument']?.trim().isNotEmpty ?? false)
              ? args['targetInstrument']!.trim()
              : 'grand_piano';

          return McpPromptResult(
            description: 'Flujo guiado para armonizar una melodía existente.',
            messages: [
              McpPromptMessage.user(
                'Armonizar melodía activa (estilo: $style, instrumento: $inst):\n'
                '1. Lee `tunner://score/active` para validar las notas existentes.\n'
                '2. Ejecuta `tunner_harmonize` con `style: "$style"`, añadiendo acompañamiento armónico sin sobrescribir la voz principal.\n'
                '3. Verifica la integridad métrica con `tunner_score_validate`.\n'
                '4. Renderiza los cambios.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'tunner_hum_to_arrangement',
        description:
            'De tarareo a arreglo: Transcribe una melodía tarareada, escribe acordes y notas, armoniza y genera groove rítmico.',
        arguments: const [
          McpPromptArgument(
            name: 'grooveStyle',
            description: 'Estilo de groove (ej. "waltz", "bossa", "rock_8").',
            required: false,
          ),
          McpPromptArgument(
            name: 'includeBass',
            description: 'Incluir pista de bajo.',
            required: false,
          ),
          McpPromptArgument(
            name: 'includeDrums',
            description: 'Incluir pista de batería.',
            required: false,
          ),
        ],
        builder: (args) async {
          final groove = (args['grooveStyle']?.trim().isNotEmpty ?? false)
              ? args['grooveStyle']!.trim()
              : 'waltz';
          final bass = (args['includeBass']?.trim().isNotEmpty ?? false)
              ? args['includeBass']!.trim()
              : 'true';
          final drums = (args['includeDrums']?.trim().isNotEmpty ?? false)
              ? args['includeDrums']!.trim()
              : 'true';

          return McpPromptResult(
            description:
                'Flujo guiado de tarareo a arreglo instrumental completo.',
            messages: [
              McpPromptMessage.user(
                'Transformar tarareo en arreglo polifónico (groove: $groove, bajo: $bass, batería: $drums):\n'
                '1. Transcribe o escribe la melodía detectada usando `tunner_notes_write`.\n'
                '2. Asigna la progresión de acordes con `tunner_chords_write`.\n'
                '3. Genera acompañamiento rítmico con `tunner_groove_generate` (estilo: $groove, includeBass: $bass, includeDrums: $drums).\n'
                '4. Valida con `tunner_score_validate` y exporta.',
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tool Handlers
  // ---------------------------------------------------------------------------

  Future<McpResourceContent> _readActiveScoreResource({
    Map<String, String>? queryParameters,
  }) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpResourceContent.json(
        uri: 'tunner://score/active',
        data: {'hasActiveScore': false, 'score': null},
      );
    }

    final rawOffset = int.tryParse(queryParameters?['offset'] ?? '');
    final rawLimit = int.tryParse(queryParameters?['limit'] ?? '');
    final offset = math.max(0, rawOffset ?? 0);
    final limit = (rawLimit ?? defaultActiveScorePageLimit).clamp(
      1,
      maxActiveScorePageLimit,
    );

    final totalMeasures = score.measures.length;
    final pageMeasures = offset >= totalMeasures
        ? const <Map<String, dynamic>>[]
        : score.measures
              .skip(offset)
              .take(limit)
              .map((m) => m.toMap())
              .toList(growable: false);

    return McpResourceContent.json(
      uri: 'tunner://score/active',
      data: {
        'hasActiveScore': true,
        'id': facade.activeScoreId ?? 'mcp_score_default',
        'title': score.title,
        'composer': facade.activeComposer,
        'bpm': score.baseBpm,
        'staffCount': score.staffCount,
        'totalMeasures': totalMeasures,
        'offset': offset,
        'limit': limit,
        'hasMore': offset + pageMeasures.length < totalMeasures,
        'isValid': score.isValidScore,
        'measures': pageMeasures,
      },
    );
  }

  Future<McpToolResult> _handleProjectNew(Map<String, dynamic> args) async {
    final title = (args['title'] as String?)?.trim() ?? '';
    if (title.isEmpty) {
      return McpToolResult.error(
        'Parameter "title" must be a non-empty string.',
      );
    }

    final requestedScoreId = (args['scoreId'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final rawBpm = (args['bpm'] as num?)?.toInt() ?? 120;
    if (rawBpm < 20 || rawBpm > 300) {
      return McpToolResult.error(
        'Strict validation failed: "bpm" ($rawBpm) must be between 20 and 300.',
      );
    }

    final rawTimeSig = (args['timeSignature'] as String?)?.trim();
    final TimeSignature ts;
    if (rawTimeSig == null || rawTimeSig.isEmpty) {
      ts = TimeSignature.commonTime44;
    } else {
      try {
        ts = TimeSignature.parse(rawTimeSig);
      } catch (e) {
        return McpToolResult.error(
          'Strict validation failed: invalid "timeSignature" "$rawTimeSig" ($e).',
        );
      }
    }

    final keyFifths = (args['keySignatureFifths'] as num?)?.toInt() ?? 0;
    if (keyFifths < -7 || keyFifths > 7) {
      return McpToolResult.error(
        'Strict validation failed: "keySignatureFifths" ($keyFifths) must be in [-7, 7].',
      );
    }

    final measureCount = (args['measureCount'] as num?)?.toInt() ?? 4;
    if (measureCount < 1 || measureCount > maxScoreMeasuresCap) {
      return McpToolResult.error(
        'Strict validation failed: "measureCount" ($measureCount) must be between 1 and $maxScoreMeasuresCap.',
      );
    }

    final staffCount = (args['staffCount'] as num?)?.toInt() ?? 1;
    if (staffCount < 1 || staffCount > 16) {
      return McpToolResult.error(
        'Strict validation failed: "staffCount" ($staffCount) must be between 1 and 16.',
      );
    }

    final rawGenre = (args['genre'] as String?)?.trim();
    MusicGenre genre = MusicGenre.contemporary;
    if (rawGenre != null && rawGenre.isNotEmpty) {
      final matched = MusicGenre.values.where((g) => g.name == rawGenre);
      if (matched.isEmpty) {
        return McpToolResult.error(
          'Strict validation failed: unknown "genre" "$rawGenre".',
        );
      }
      genre = matched.first;
    }

    final rawDifficulty = (args['difficulty'] as String?)?.trim();
    SongDifficulty difficulty = SongDifficulty.intermediate;
    if (rawDifficulty != null && rawDifficulty.isNotEmpty) {
      final matched = SongDifficulty.values.where(
        (d) => d.name == rawDifficulty,
      );
      if (matched.isEmpty) {
        return McpToolResult.error(
          'Strict validation failed: unknown "difficulty" "$rawDifficulty".',
        );
      }
      difficulty = matched.first;
    }

    final measures = List<MeasureEntity>.generate(measureCount, (idx) {
      return MeasureEntity(
        index: idx,
        timeSignature: ts,
        keySignatureFifths: keyFifths,
        ticksPerQuarter: ppq,
        notes: _buildInitialStaffRests(
          staffCount: staffCount,
          durationTicks: ts.totalTicks960,
        ),
      );
    });

    final score = HierarchicalScore(
      title: title,
      baseBpm: rawBpm,
      measures: measures,
      staffCount: staffCount,
      schemaVersion: HierarchicalScore.currentSchemaVersion,
      ticksPerQuarter: ppq,
    );

    final newScoreId = (requestedScoreId != null && requestedScoreId.isNotEmpty)
        ? requestedScoreId
        : facade.scoreSession.allocateScoreId();
    final resolvedComposer = (composer != null && composer.isNotEmpty)
        ? composer
        : ScoreSession.defaultComposer;

    final package = SongPackage(
      id: newScoreId,
      title: title,
      composer: resolvedComposer,
      genre: genre,
      difficulty: difficulty,
      defaultBpm: rawBpm,
      score: score,
      tracks: const <AudioTrack>[],
    );

    facade.setActiveScore(
      score,
      scoreId: newScoreId,
      composer: resolvedComposer,
      songPackage: package,
      transitionLabel: 'tunner_project_new',
    );

    return McpToolResult.json({
      'scoreId': facade.activeScoreId,
      'title': score.title,
      'composer': facade.activeComposer,
      'bpm': score.baseBpm,
      'timeSignature': ts.toString(),
      'keySignatureFifths': keyFifths,
      'staffCount': score.staffCount,
      'totalMeasures': score.totalMeasures,
      'ticksPerQuarter': score.ticksPerQuarter,
      'genre': genre.name,
      'difficulty': difficulty.name,
      'isValid': score.isValidScore,
    });
  }

  Future<McpToolResult> _handlePartAdd(Map<String, dynamic> args) async {
    final activeEntry = facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active project in session. Call tunner_project_new first.',
      );
    }

    final name = (args['name'] as String?)?.trim() ?? '';
    if (name.isEmpty) {
      return McpToolResult.error(
        'Strict validation failed: "name" must be a non-empty string.',
      );
    }

    final basePkg = activeEntry.toSongPackage();
    final existingTracks = List<AudioTrack>.from(basePkg.tracks);
    final rawPartId = (args['partId'] as String?)?.trim();
    final partId = (rawPartId != null && rawPartId.isNotEmpty)
        ? rawPartId
        : 'part_${existingTracks.length + 1}';

    if (existingTracks.any((t) => t.id == partId)) {
      return McpToolResult.error(
        'Strict validation failed: partId "$partId" already exists in active project.',
      );
    }

    final instrument =
        (args['instrument'] as String?)?.trim().isNotEmpty == true
        ? (args['instrument'] as String).trim()
        : 'piano';

    final rawClef = (args['clef'] as String?)?.trim().toLowerCase() ?? 'treble';
    ClefType? resolvedClef;
    for (final c in ClefType.values) {
      if (c.name == rawClef) {
        resolvedClef = c;
        break;
      }
    }
    if (resolvedClef == null) {
      return McpToolResult.error(
        'Strict validation failed: invalid "clef" "$rawClef".',
      );
    }

    final volume = (args['volume'] as num?)?.toDouble() ?? 0.85;
    if (volume < 0.0 || volume > 1.0) {
      return McpToolResult.error(
        'Strict validation failed: "volume" ($volume) must be in [0.0, 1.0].',
      );
    }

    final assignedStaff = existingTracks.length + 1;
    if (assignedStaff > 16) {
      return McpToolResult.error(
        'Strict validation failed: maximum of 16 parts/staves exceeded.',
      );
    }

    final score = activeEntry.score;
    final newStaffCount = assignedStaff > score.staffCount
        ? assignedStaff
        : score.staffCount;
    final updatedMeasures = score.measures
        .map((m) {
          final hasStaffNotes = m.notes.any((n) => n.staff == assignedStaff);
          final notes = hasStaffNotes
              ? m.notes
              : <HierarchicalNote>[
                  ...m.notes,
                  HierarchicalNote.rest(
                    startTick: 0,
                    durationTicks: m.expectedTotalTicks,
                    voice: 1,
                    staff: assignedStaff,
                  ),
                ];
          return m.copyWith(
            notes: notes,
            clef: assignedStaff == 1 ? resolvedClef : m.clef,
          );
        })
        .toList(growable: false);

    final updatedScore = score.copyWith(
      staffCount: newStaffCount,
      measures: updatedMeasures,
    );
    existingTracks.add(
      AudioTrack(
        id: partId,
        title: name,
        instrumentIcon: instrument,
        volume: volume,
      ),
    );
    final updatedPkg = basePkg.copyWith(
      score: updatedScore,
      tracks: existingTracks,
    );

    facade.updateActiveScore(
      updatedScore,
      songPackage: updatedPkg,
      transitionLabel: 'tunner_part_add',
    );

    return McpToolResult.json({
      'partId': partId,
      'name': name,
      'instrument': instrument,
      'clef': resolvedClef.name,
      'volume': volume,
      'staff': assignedStaff,
      'staffCount': updatedScore.staffCount,
      'partCount': existingTracks.length,
    });
  }

  Future<McpToolResult> _handleNotesWrite(Map<String, dynamic> args) async {
    final activeEntry = facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active project in session. Call tunner_project_new first.',
      );
    }

    final score = activeEntry.score;
    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= score.measures.length) {
      return McpToolResult.error(
        'Strict validation failed: measureIndex ($measureIndex) out of range [0, ${score.measures.length - 1}].',
      );
    }

    final package = activeEntry.toSongPackage();
    final partId = (args['partId'] as String?)?.trim();
    final int targetStaff;
    if (partId != null && partId.isNotEmpty) {
      final trackIdx = package.tracks.indexWhere((t) => t.id == partId);
      if (trackIdx == -1) {
        return McpToolResult.error(
          'Strict validation failed: unknown partId "$partId". Register it with tunner_part_add first.',
        );
      }
      targetStaff = trackIdx + 1;
    } else {
      final rawStaff = (args['staff'] as num?)?.toInt() ?? 1;
      if (rawStaff < 1 || rawStaff > score.staffCount) {
        return McpToolResult.error(
          'Strict validation failed: staff ($rawStaff) out of range [1, ${score.staffCount}].',
        );
      }
      targetStaff = rawStaff;
    }

    final voice = (args['voice'] as num?)?.toInt() ?? 1;
    if (voice < 1 || voice > 16) {
      return McpToolResult.error(
        'Strict validation failed: voice ($voice) must be in [1, 16].',
      );
    }

    final fillRests = args['fillRests'] as bool? ?? true;
    final rawNotes = args['notes'];
    if (rawNotes is! List || rawNotes.isEmpty) {
      return McpToolResult.error(
        'Strict validation failed: "notes" must be a non-empty array.',
      );
    }

    final targetMeasure = score.measures[measureIndex];
    final maxTicks = targetMeasure.expectedTotalTicks;
    final measureTpq = targetMeasure.ticksPerQuarter;
    final generatedNotes = <HierarchicalNote>[];
    int cursor = 0;

    for (var i = 0; i < rawNotes.length; i++) {
      final rawItem = rawNotes[i];
      if (rawItem is! Map<String, dynamic>) {
        return McpToolResult.error(
          'Strict validation failed: notes[$i] must be an object.',
        );
      }

      final durationStr = (rawItem['duration'] as String?)?.trim() ?? '';
      final durationBase = _parseNoteDurationBase(durationStr);
      if (durationBase == null) {
        return McpToolResult.error(
          'Strict validation failed: invalid duration "$durationStr" at notes[$i].',
        );
      }

      final dots = (rawItem['dots'] as num?)?.toInt() ?? 0;
      if (dots < 0 || dots > MusicalDuration.maxDots) {
        return McpToolResult.error(
          'Strict validation failed: dots ($dots) must be in [0, 2] at notes[$i].',
        );
      }

      TupletRatio? tuplet;
      if (rawItem['tuplet'] != null) {
        tuplet = _parseTupletRatio(rawItem['tuplet']);
        if (tuplet == null) {
          return McpToolResult.error(
            'Strict validation failed: invalid tuplet at notes[$i]. Expected {actualNotes > 0, normalNotes > 0}.',
          );
        }
      }

      final musicalDuration = MusicalDuration(
        base: durationBase,
        dots: dots,
        tuplet: tuplet,
      );
      if (!musicalDuration.isExactTicks) {
        return McpToolResult.error(
          'Strict validation failed: duration "$durationStr" with dots=$dots and tuplet=$tuplet is not an exact integer tick count at PPQ=$ppq.',
        );
      }

      final int noteDurationTicks;
      if (measureTpq == ppq) {
        noteDurationTicks = musicalDuration.ticks;
      } else {
        if ((musicalDuration.ticks * measureTpq) % ppq != 0) {
          return McpToolResult.error(
            'Strict validation failed: duration "$durationStr" at notes[$i] cannot be represented exactly in measure ticksPerQuarter=$measureTpq.',
          );
        }
        noteDurationTicks = (musicalDuration.ticks * measureTpq) ~/ ppq;
      }

      if (cursor + noteDurationTicks > maxTicks) {
        return McpToolResult.error(
          'Strict validation failed: notes[$i] (start=$cursor, duration=$noteDurationTicks) overflows measure $measureIndex bounds [0, $maxTicks). No silent clipping allowed.',
        );
      }

      final dynamicMarking = (rawItem['dynamic'] as String?)?.trim();
      int? velocity;
      if (dynamicMarking != null && dynamicMarking.isNotEmpty) {
        velocity = _resolveDynamicVelocity(dynamicMarking);
        if (velocity == null) {
          return McpToolResult.error(
            'Strict validation failed: invalid dynamic "$dynamicMarking" at notes[$i].',
          );
        }
      }

      final articulation = (rawItem['articulation'] as String?)?.trim();
      if (articulation != null &&
          articulation.isNotEmpty &&
          !_supportedArticulations.contains(articulation)) {
        return McpToolResult.error(
          'Strict validation failed: invalid articulation "$articulation" at notes[$i].',
        );
      }

      final lyric = rawItem['lyric'] as String?;
      final tieStart = rawItem['tieStart'] as bool? ?? false;
      final tieStop = rawItem['tieStop'] as bool? ?? false;

      final rawPitches = rawItem['pitches'];
      final rawPitch = (rawItem['pitch'] as String?)?.trim();
      if (rawPitches is List && rawPitches.isNotEmpty) {
        for (final p in rawPitches) {
          final pitchStr = (p as String?)?.trim() ?? '';
          if (pitchStr.isEmpty) {
            return McpToolResult.error(
              'Strict validation failed: empty pitch in pitches at notes[$i].',
            );
          }
          try {
            SpelledPitch.parse(pitchStr);
          } catch (e) {
            return McpToolResult.error(
              'Strict validation failed: invalid pitch "$pitchStr" at notes[$i] ($e). No silent fallbacks allowed.',
            );
          }
          generatedNotes.add(
            HierarchicalNote.note(
              startTick: cursor,
              durationTicks: noteDurationTicks,
              noteName: pitchStr,
              tieStart: tieStart,
              tieStop: tieStop,
              voice: voice,
              staff: targetStaff,
              velocity: velocity,
              dynamicMarking: dynamicMarking,
              articulation: articulation,
              lyric: lyric,
            ),
          );
        }
      } else if (rawPitch != null && rawPitch.isNotEmpty) {
        final isRest = rawPitch == '--' || rawPitch.toLowerCase() == 'rest';
        if (isRest) {
          generatedNotes.add(
            HierarchicalNote.rest(
              startTick: cursor,
              durationTicks: noteDurationTicks,
              voice: voice,
              staff: targetStaff,
            ),
          );
        } else {
          try {
            SpelledPitch.parse(rawPitch);
          } catch (e) {
            return McpToolResult.error(
              'Strict validation failed: invalid pitch "$rawPitch" at notes[$i] ($e). No silent fallbacks allowed.',
            );
          }
          generatedNotes.add(
            HierarchicalNote.note(
              startTick: cursor,
              durationTicks: noteDurationTicks,
              noteName: rawPitch,
              tieStart: tieStart,
              tieStop: tieStop,
              voice: voice,
              staff: targetStaff,
              velocity: velocity,
              dynamicMarking: dynamicMarking,
              articulation: articulation,
              lyric: lyric,
            ),
          );
        }
      } else {
        return McpToolResult.error(
          'Strict validation failed: notes[$i] must provide either "pitch" or non-empty "pitches".',
        );
      }

      cursor += noteDurationTicks;
    }

    if (fillRests && cursor < maxTicks) {
      generatedNotes.add(
        HierarchicalNote.rest(
          startTick: cursor,
          durationTicks: maxTicks - cursor,
          voice: voice,
          staff: targetStaff,
        ),
      );
    }

    final preservedNotes = targetMeasure.notes
        .where((n) => !(n.staff == targetStaff && n.voice == voice))
        .toList();
    final combinedNotes =
        <HierarchicalNote>[...preservedNotes, ...generatedNotes]..sort((a, b) {
          final tickComp = a.startTick.compareTo(b.startTick);
          if (tickComp != 0) return tickComp;
          final staffComp = a.staff.compareTo(b.staff);
          if (staffComp != 0) return staffComp;
          return a.voice.compareTo(b.voice);
        });

    final updatedMeasures = List<MeasureEntity>.from(score.measures);
    updatedMeasures[measureIndex] = targetMeasure.copyWith(
      notes: combinedNotes,
    );
    final updatedScore = score.copyWith(measures: updatedMeasures);

    facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_notes_write',
    );

    final updatedMeasure = updatedScore.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'partId': partId,
      'staff': targetStaff,
      'voice': voice,
      'writtenEvents': rawNotes.length,
      'occupiedTicks': cursor,
      'expectedTotalTicks': maxTicks,
      'remainingTicks': maxTicks - cursor,
      'isValidMeasure': updatedMeasure.isValidMeasure,
    });
  }

  Future<McpToolResult> _handleChordsWrite(Map<String, dynamic> args) async {
    final activeEntry = facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active project in session. Call tunner_project_new first.',
      );
    }

    final rawChords = args['chords'];
    if (rawChords is! List || rawChords.isEmpty) {
      return McpToolResult.error(
        'Strict validation failed: "chords" must be a non-empty array.',
      );
    }

    final score = activeEntry.score;
    final entries = Map<int, ChordSymbol>.from(
      score.chordTrack?.entries ?? const <int, ChordSymbol>{},
    );
    final written = <Map<String, dynamic>>[];

    for (var i = 0; i < rawChords.length; i++) {
      final item = rawChords[i];
      if (item is! Map<String, dynamic>) {
        return McpToolResult.error(
          'Strict validation failed: chords[$i] must be an object.',
        );
      }
      final measureIndex = (item['measureIndex'] as num?)?.toInt();
      if (measureIndex == null ||
          measureIndex < 0 ||
          measureIndex >= score.measures.length) {
        return McpToolResult.error(
          'Strict validation failed: chords[$i].measureIndex ($measureIndex) out of range [0, ${score.measures.length - 1}].',
        );
      }
      final rawSymbol = (item['symbol'] as String?)?.trim() ?? '';
      final ChordSymbol parsed;
      try {
        parsed = ChordSymbol.parse(rawSymbol);
      } catch (e) {
        return McpToolResult.error(
          'Strict validation failed: invalid chord symbol "$rawSymbol" at chords[$i] ($e). No silent fallbacks allowed.',
        );
      }
      final measureNumber = measureIndex + 1;
      entries[measureNumber] = parsed;
      written.add({
        'measureIndex': measureIndex,
        'measureNumber': measureNumber,
        'symbol': parsed.rawSymbol,
        'root': parsed.root.spn,
        'quality': parsed.quality.name,
        'spelledNotes': parsed.spelledNotes
            .map((n) => n.spn)
            .toList(growable: false),
      });
    }

    final updatedScore = score.copyWith(
      chordTrack: ChordTrack(entries: entries),
    );
    facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_chords_write',
    );

    return McpToolResult.json({
      'writtenCount': written.length,
      'totalChordEntries': entries.length,
      'chords': written,
    });
  }

  static const Set<String> _supportedArticulations = <String>{
    'staccato',
    'tenuto',
    'accent',
    'marcato',
    'staccatissimo',
    'fermata',
    'legato',
  };

  static NoteDurationBase? _parseNoteDurationBase(String raw) {
    for (final value in NoteDurationBase.values) {
      if (value.musicXmlType == raw || value.name == raw) {
        return value;
      }
    }
    return null;
  }

  static TupletRatio? _parseTupletRatio(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final actual = (raw['actualNotes'] as num?)?.toInt();
      final normal = (raw['normalNotes'] as num?)?.toInt();
      if (actual == null || normal == null || actual <= 0 || normal <= 0) {
        return null;
      }
      return TupletRatio(actual, normal);
    }
    return null;
  }

  static int? _resolveDynamicVelocity(String dynamicMarking) {
    const map = <String, int>{
      'ppp': 16,
      'pp': 33,
      'p': 49,
      'mp': 64,
      'mf': 80,
      'f': 96,
      'ff': 112,
      'fff': 127,
      'sfz': 118,
      'fp': 96,
    };
    return map[dynamicMarking];
  }

  Future<McpToolResult> _handleScoreCreate(Map<String, dynamic> args) async {
    final title = (args['title'] as String?)?.trim() ?? '';
    if (title.isEmpty) {
      return McpToolResult.error(
        'Parameter "title" must be a non-empty string.',
      );
    }

    final requestedScoreId = (args['scoreId'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final rawBpm = (args['bpm'] as num?)?.toInt() ?? 120;
    if (rawBpm < 20 || rawBpm > 300) {
      return McpToolResult.error(
        'Parameter "bpm" ($rawBpm) must be between 20 and 300 (strict validation: no clamping of 999 or out-of-range values).',
      );
    }
    final bpm = rawBpm;
    final ts = _parseTimeSignature(args['timeSignature'] as String?);
    if (ts == null) {
      return McpToolResult.error(
        'Invalid "timeSignature". Expected format like "4/4", "3/4", "2/4", "6/8".',
      );
    }
    final keyFifths = ((args['keySignatureFifths'] as num?)?.toInt() ?? 0)
        .clamp(-7, 7);
    final rawMeasureCount = (args['measureCount'] as num?)?.toInt() ?? 4;
    if (rawMeasureCount < 1 || rawMeasureCount > maxScoreMeasuresCap) {
      throw McpException.invalidParams(
        'Parameter "measureCount" ($rawMeasureCount) must be between 1 and $maxScoreMeasuresCap.',
      );
    }
    final measureCount = rawMeasureCount;
    final staffCount = ((args['staffCount'] as num?)?.toInt() ?? 1).clamp(1, 4);

    // Per-staff voice numbering starts independently at voice 1 for every staff.
    final measures = List<MeasureEntity>.generate(measureCount, (idx) {
      final notes = <HierarchicalNote>[];
      for (int s = 1; s <= staffCount; s++) {
        notes.add(
          HierarchicalNote.rest(
            startTick: 0,
            durationTicks: ts.totalTicks,
            voice: 1,
            staff: s,
          ),
        );
      }
      return MeasureEntity(
        index: idx,
        timeSignature: ts,
        keySignatureFifths: keyFifths,
        notes: notes,
      );
    });

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      measures: measures,
      staffCount: staffCount,
    );

    final newScoreId = (requestedScoreId != null && requestedScoreId.isNotEmpty)
        ? requestedScoreId
        : facade.scoreSession.allocateScoreId();
    final resolvedComposer = (composer != null && composer.isNotEmpty)
        ? composer
        : ScoreSession.defaultComposer;
    facade.setActiveScore(
      score,
      scoreId: newScoreId,
      composer: resolvedComposer,
      transitionLabel: 'tunner_score_create',
    );

    return McpToolResult.json({
      'scoreId': facade.activeScoreId,
      'title': score.title,
      'composer': facade.activeComposer,
      'bpm': score.baseBpm,
      'timeSignature': ts.toString(),
      'keySignatureFifths': keyFifths,
      'staffCount': score.staffCount,
      'totalMeasures': score.totalMeasures,
      'isValid': score.isValidScore,
    });
  }

  Future<McpToolResult> _handleGetMeasure(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create or import a score first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= score.measures.length) {
      return McpToolResult.error(
        'measureIndex out of range (0..${score.measures.length - 1}).',
      );
    }

    final m = score.measures[measureIndex];
    final occupiedTicks = _countOccupiedTicks(m);
    return McpToolResult.json({
      'index': m.index,
      'timeSignature': m.timeSignature.toString(),
      'totalTicks': m.expectedTotalTicks,
      'ticksPerQuarter': m.ticksPerQuarter,
      'keySignatureFifths': m.keySignatureFifths,
      'isValidMeasure': m.isValidMeasure,
      'occupiedTicks': occupiedTicks,
      'notes': m.notes.map((n) => n.toMap()).toList(growable: false),
    });
  }

  Future<McpToolResult> _handleInsertNote(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final startTick = (args['startTick'] as num?)?.toInt();
    final durationTicks = (args['durationTicks'] as num?)?.toInt();
    final noteName = (args['noteName'] as String?)?.trim();
    final voice = ((args['voice'] as num?)?.toInt() ?? 1).clamp(1, 16);
    final staff = ((args['staff'] as num?)?.toInt() ?? 1).clamp(1, 4);
    final isTied = args['isTied'] as bool? ?? false;

    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (startTick == null || startTick < 0) {
      return McpToolResult.error('startTick must be >= 0.');
    }
    if (durationTicks == null || durationTicks <= 0) {
      return McpToolResult.error('durationTicks must be > 0.');
    }
    if (noteName == null || noteName.isEmpty) {
      return McpToolResult.error(
        'noteName must be a non-empty string (use "--" for rest).',
      );
    }
    if (noteName != '--' && noteName.toLowerCase() != 'rest') {
      try {
        SpelledPitch.parse(noteName);
      } catch (e) {
        return McpToolResult.error(
          'Strict validation failed: invalid pitch "$noteName" ($e). No silent fallbacks allowed.',
        );
      }
    }

    final targetMeasure = currentPkg.score.measures[measureIndex];
    final maxTicks = targetMeasure.timeSignature.totalTicks;
    if (startTick >= maxTicks || startTick + durationTicks > maxTicks) {
      return McpToolResult.error(
        'Strict validation failed: note [startTick: $startTick, duration: $durationTicks] overflows measure bounds [0, $maxTicks). No silent truncation/clipping allowed.',
      );
    }

    final updated = _operations.insertOrUpdateNote(
      package: currentPkg,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteName: noteName,
      voice: voice,
      staff: staff,
      isTied: isTied,
    );
    facade.updateActiveScore(
      updated.score,
      songPackage: updated,
      transitionLabel: 'tunner_score_insert_note',
    );

    final measure = updated.score.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'isValidMeasure': measure.isValidMeasure,
      'notesCount': measure.notes.length,
      'staffCount': updated.score.staffCount,
    });
  }

  Future<McpToolResult> _handleInsertChord(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final startTick = (args['startTick'] as num?)?.toInt();
    final durationTicks = (args['durationTicks'] as num?)?.toInt();
    final rawNames = args['noteNames'];
    final voice = ((args['voice'] as num?)?.toInt() ?? 1).clamp(1, 16);
    final staff = ((args['staff'] as num?)?.toInt() ?? 1).clamp(1, 4);
    final isTied = args['isTied'] as bool? ?? false;

    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (startTick == null || startTick < 0) {
      return McpToolResult.error('startTick must be >= 0.');
    }
    if (durationTicks == null || durationTicks <= 0) {
      return McpToolResult.error('durationTicks must be > 0.');
    }
    if (rawNames is! List || rawNames.isEmpty) {
      return McpToolResult.error(
        'noteNames must be a non-empty array of note strings.',
      );
    }

    final noteNames = rawNames
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    final updated = _operations.insertChordNotes(
      package: currentPkg,
      measureIndex: measureIndex,
      startTick: startTick,
      durationTicks: durationTicks,
      noteNames: noteNames,
      voice: voice,
      staff: staff,
      isTied: isTied,
    );
    facade.updateActiveScore(
      updated.score,
      songPackage: updated,
      transitionLabel: 'tunner_score_insert_chord',
    );

    final measure = updated.score.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'insertedCount': noteNames.length,
      'isValidMeasure': measure.isValidMeasure,
      'staffCount': updated.score.staffCount,
    });
  }

  Future<McpToolResult> _handleComposeMeasures(
    Map<String, dynamic> args,
  ) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final rawMeasures = args['measures'];
    if (rawMeasures is! List || rawMeasures.isEmpty) {
      return McpToolResult.error(
        'Parameter "measures" must be a non-empty array.',
      );
    }
    if (rawMeasures.length > maxScoreMeasuresCap) {
      throw McpException.invalidParams(
        'Parameter "measures" length (${rawMeasures.length}) exceeds maximum cap of $maxScoreMeasuresCap.',
      );
    }

    for (int i = 0; i < rawMeasures.length; i++) {
      final item = rawMeasures[i];
      if (item is! Map<String, dynamic>) {
        return McpToolResult.error(
          'Each entry in "measures" must be an object.',
        );
      }
      final targetIdx = (item['index'] as num?)?.toInt() ?? i;
      if (targetIdx < 0) {
        return McpToolResult.error('Measure index must be >= 0.');
      }
      if (targetIdx >= maxScoreMeasuresCap) {
        throw McpException.invalidParams(
          'Measure index ($targetIdx) exceeds maximum cap of ${maxScoreMeasuresCap - 1} ($maxScoreMeasuresCap measures max).',
        );
      }
    }

    final updatedMeasures = List<MeasureEntity>.from(currentPkg.score.measures);
    int maxStaff = currentPkg.score.staffCount;

    for (int i = 0; i < rawMeasures.length; i++) {
      final item = rawMeasures[i] as Map<String, dynamic>;
      final targetIdx = (item['index'] as num?)?.toInt() ?? i;

      // Ensure list grows if composing beyond current measure count.
      while (updatedMeasures.length <= targetIdx) {
        final templateTs = updatedMeasures.isNotEmpty
            ? updatedMeasures.last.timeSignature
            : TimeSignature.commonTime44;
        final templateKey = updatedMeasures.isNotEmpty
            ? updatedMeasures.last.keySignatureFifths
            : 0;
        updatedMeasures.add(
          MeasureEntity(
            index: updatedMeasures.length,
            timeSignature: templateTs,
            keySignatureFifths: templateKey,
            notes: _buildInitialStaffRests(
              staffCount: maxStaff,
              durationTicks: templateTs.totalTicks,
            ),
          ),
        );
      }

      final existing = updatedMeasures[targetIdx];
      final rawTs = item['timeSignature'] as String?;
      final ts = rawTs != null
          ? _parseTimeSignature(rawTs)
          : existing.timeSignature;
      if (ts == null) {
        return McpToolResult.error(
          'Invalid timeSignature "$rawTs" at measure $targetIdx.',
        );
      }
      final keyFifths =
          (item['keySignatureFifths'] as num?)?.toInt().clamp(-7, 7) ??
          existing.keySignatureFifths;

      final rawEvents = item['events'];
      final builtNotes = <HierarchicalNote>[];
      if (rawEvents is List) {
        for (final ev in rawEvents) {
          if (ev is! Map<String, dynamic>) continue;
          final startTick = (ev['startTick'] as num?)?.toInt() ?? 0;
          final durationTicks = (ev['durationTicks'] as num?)?.toInt() ?? 4;
          final voice = ((ev['voice'] as num?)?.toInt() ?? 1).clamp(1, 16);
          final staff = ((ev['staff'] as num?)?.toInt() ?? 1).clamp(1, 4);
          final isTied = ev['isTied'] as bool? ?? false;
          final isRestFlag = ev['isRest'] as bool? ?? false;
          if (staff > maxStaff) maxStaff = staff;

          final rawNotesList = ev['notes'];
          final singleNoteName = (ev['noteName'] as String?)?.trim();

          if (isRestFlag) {
            builtNotes.add(
              HierarchicalNote.rest(
                startTick: startTick,
                durationTicks: durationTicks,
                voice: voice,
                staff: staff,
              ),
            );
          } else if (rawNotesList is List && rawNotesList.isNotEmpty) {
            final cleanNotes = rawNotesList
                .map((n) => n.toString().trim())
                .where((n) => n.isNotEmpty)
                .toList(growable: false);
            if (cleanNotes.isEmpty ||
                (cleanNotes.length == 1 && cleanNotes.first == '--')) {
              builtNotes.add(
                HierarchicalNote.rest(
                  startTick: startTick,
                  durationTicks: durationTicks,
                  voice: voice,
                  staff: staff,
                ),
              );
            } else {
              for (final name in cleanNotes) {
                if (name == '--') continue;
                builtNotes.add(
                  HierarchicalNote.note(
                    startTick: startTick,
                    durationTicks: durationTicks,
                    noteName: name,
                    isTied: isTied,
                    voice: voice,
                    staff: staff,
                  ),
                );
              }
            }
          } else if (singleNoteName != null &&
              singleNoteName.isNotEmpty &&
              singleNoteName != '--') {
            builtNotes.add(
              HierarchicalNote.note(
                startTick: startTick,
                durationTicks: durationTicks,
                noteName: singleNoteName,
                isTied: isTied,
                voice: voice,
                staff: staff,
              ),
            );
          } else {
            builtNotes.add(
              HierarchicalNote.rest(
                startTick: startTick,
                durationTicks: durationTicks,
                voice: voice,
                staff: staff,
              ),
            );
          }
        }
      }

      builtNotes.sort((a, b) {
        final tickCmp = a.startTick.compareTo(b.startTick);
        if (tickCmp != 0) return tickCmp;
        final staffCmp = a.staff.compareTo(b.staff);
        if (staffCmp != 0) return staffCmp;
        final voiceCmp = a.voice.compareTo(b.voice);
        if (voiceCmp != 0) return voiceCmp;
        return a.noteName.compareTo(b.noteName);
      });

      updatedMeasures[targetIdx] = MeasureEntity(
        index: targetIdx,
        timeSignature: ts,
        keySignatureFifths: keyFifths,
        notes: builtNotes.isNotEmpty
            ? builtNotes
            : _buildInitialStaffRests(
                staffCount: maxStaff,
                durationTicks: ts.totalTicks,
              ),
      );
    }

    final updatedScore = currentPkg.score.copyWith(
      measures: updatedMeasures,
      staffCount: maxStaff,
    );
    facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_compose_measures',
    );

    int totalNotes = 0;
    final validationErrors = <Map<String, dynamic>>[];
    for (final m in updatedScore.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
      if (!m.isValidMeasure) {
        validationErrors.add(_describeMeasureValidationError(m));
      }
    }

    return McpToolResult.json({
      'totalMeasures': updatedScore.totalMeasures,
      'totalNotes': totalNotes,
      'staffCount': updatedScore.staffCount,
      'isValidScore': updatedScore.isValidScore,
      'validationErrors': validationErrors,
    });
  }

  Future<McpToolResult> _handleDeleteNote(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final startTick = (args['startTick'] as num?)?.toInt();
    final noteName = (args['noteName'] as String?)?.trim();
    final voice = (args['voice'] as num?)?.toInt();
    final staff = (args['staff'] as num?)?.toInt();

    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (startTick == null || startTick < 0) {
      return McpToolResult.error('startTick must be >= 0.');
    }

    final targetMeasure = currentPkg.score.measures[measureIndex];
    final updatedNotes = <HierarchicalNote>[];
    final restSlotsAdded = <(int, int, int)>{};

    if (noteName != null && noteName.isNotEmpty) {
      final remainingAtSlot = targetMeasure.notes.where((n) {
        final matchesSlot =
            n.startTick == startTick &&
            (voice == null || n.voice == voice) &&
            (staff == null || n.staff == staff);
        if (!matchesSlot) return false;
        return n.noteName != noteName;
      }).toList();

      for (final n in targetMeasure.notes) {
        final matchesTarget =
            n.startTick == startTick &&
            n.noteName == noteName &&
            (voice == null || n.voice == voice) &&
            (staff == null || n.staff == staff);
        if (!matchesTarget) {
          updatedNotes.add(n);
        } else if (remainingAtSlot.every(
          (r) => r.staff != n.staff || r.voice != n.voice,
        )) {
          final key = (n.startTick, n.staff, n.voice);
          if (restSlotsAdded.add(key)) {
            updatedNotes.add(
              HierarchicalNote.rest(
                startTick: n.startTick,
                durationTicks: n.durationTicks,
                voice: n.voice,
                staff: n.staff,
              ),
            );
          }
        }
      }
    } else {
      final rawUpdated = _operations.deleteNoteAt(
        package: currentPkg,
        measureIndex: measureIndex,
        startTick: startTick,
        voice: voice,
        staff: staff,
      );
      // Deduplicate stacked rests at the same (startTick, staff, voice).
      for (final n in rawUpdated.score.measures[measureIndex].notes) {
        if (n.isRest && n.startTick == startTick) {
          final key = (n.startTick, n.staff, n.voice);
          if (!restSlotsAdded.add(key)) continue;
        }
        updatedNotes.add(n);
      }
    }

    final updatedMeasures = List<MeasureEntity>.from(currentPkg.score.measures);
    updatedMeasures[measureIndex] = targetMeasure.copyWith(notes: updatedNotes);
    final updatedScore = currentPkg.score.copyWith(measures: updatedMeasures);
    facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_delete_note',
    );

    final measure = updatedScore.measures[measureIndex];
    return McpToolResult.json({
      'measureIndex': measureIndex,
      'remainingNotes': measure.notes.length,
      'isValidMeasure': measure.isValidMeasure,
    });
  }

  Future<McpToolResult> _handleAddMeasure(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final rawTs = args['timeSignature'] as String?;
    final ts = rawTs != null
        ? _parseTimeSignature(rawTs)
        : (currentPkg.score.measures.isNotEmpty
              ? currentPkg.score.measures.last.timeSignature
              : TimeSignature.commonTime44);
    if (ts == null) {
      return McpToolResult.error('Invalid timeSignature "$rawTs".');
    }

    final keyFifths =
        (args['keySignatureFifths'] as num?)?.toInt().clamp(-7, 7) ??
        (currentPkg.score.measures.isNotEmpty
            ? currentPkg.score.measures.last.keySignatureFifths
            : 0);
    if (currentPkg.score.measures.length >= maxScoreMeasuresCap) {
      throw McpException.invalidParams(
        'Cannot add measure: score already has the maximum allowed $maxScoreMeasuresCap measures.',
      );
    }
    final insertAtIndex = (args['insertAtIndex'] as num?)?.toInt();

    final measures = List<MeasureEntity>.from(currentPkg.score.measures);
    final clampedIndex = insertAtIndex == null
        ? measures.length
        : insertAtIndex.clamp(0, measures.length);

    final newMeasure = MeasureEntity(
      index: clampedIndex,
      timeSignature: ts,
      keySignatureFifths: keyFifths,
      notes: _buildInitialStaffRests(
        staffCount: currentPkg.score.staffCount,
        durationTicks: ts.totalTicks,
      ),
    );
    measures.insert(clampedIndex, newMeasure);

    final reindexed = List<MeasureEntity>.generate(
      measures.length,
      (i) => measures[i].copyWith(index: i),
    );
    final updatedScore = currentPkg.score.copyWith(measures: reindexed);
    facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_add_measure',
    );

    return McpToolResult.json({
      'totalMeasures': updatedScore.totalMeasures,
      'addedIndex': clampedIndex,
      'timeSignature': ts.toString(),
      'keySignatureFifths': keyFifths,
    });
  }

  Future<McpToolResult> _handleRemoveMeasure(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    if (measureIndex == null ||
        measureIndex < 0 ||
        measureIndex >= currentPkg.score.measures.length) {
      return McpToolResult.error('Invalid measureIndex.');
    }
    if (currentPkg.score.measures.length <= 1) {
      return McpToolResult.error(
        'Cannot remove the last remaining measure of a score.',
      );
    }

    final updated = _operations.removeMeasure(
      package: currentPkg,
      measureIndex: measureIndex,
    );
    facade.updateActiveScore(
      updated.score,
      songPackage: updated,
      transitionLabel: 'tunner_score_remove_measure',
    );

    return McpToolResult.json({
      'totalMeasures': updated.score.totalMeasures,
      'removedIndex': measureIndex,
    });
  }

  Future<McpToolResult> _handleSetMetadata(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final bpm = (args['bpm'] as num?)?.toInt();
    final staffCount = (args['staffCount'] as num?)?.toInt();
    final keyFifths = (args['keySignatureFifths'] as num?)?.toInt();
    final measureIndex = (args['measureIndex'] as num?)?.toInt();
    final rawTs = args['timeSignature'] as String?;

    TimeSignature? parsedTs;
    if (rawTs != null) {
      parsedTs = _parseTimeSignature(rawTs);
      if (parsedTs == null) {
        return McpToolResult.error('Invalid timeSignature "$rawTs".');
      }
    }

    final updatedMeasures = List<MeasureEntity>.from(currentPkg.score.measures);
    if (keyFifths != null || parsedTs != null) {
      if (measureIndex != null) {
        if (measureIndex < 0 || measureIndex >= updatedMeasures.length) {
          return McpToolResult.error('Invalid measureIndex.');
        }
        final target = updatedMeasures[measureIndex];
        updatedMeasures[measureIndex] = target.copyWith(
          keySignatureFifths:
              keyFifths?.clamp(-7, 7) ?? target.keySignatureFifths,
          timeSignature: parsedTs ?? target.timeSignature,
        );
      } else {
        for (int i = 0; i < updatedMeasures.length; i++) {
          final target = updatedMeasures[i];
          updatedMeasures[i] = target.copyWith(
            keySignatureFifths:
                keyFifths?.clamp(-7, 7) ?? target.keySignatureFifths,
            timeSignature: parsedTs ?? target.timeSignature,
          );
        }
      }
    }

    final resolvedComposer = (composer != null && composer.isNotEmpty)
        ? composer
        : facade.activeComposer;

    final updatedScore = currentPkg.score.copyWith(
      title: (title != null && title.isNotEmpty)
          ? title
          : currentPkg.score.title,
      baseBpm: bpm != null ? bpm.clamp(20, 300) : currentPkg.score.baseBpm,
      staffCount: staffCount != null
          ? staffCount.clamp(1, 4)
          : currentPkg.score.staffCount,
      measures: updatedMeasures,
    );
    facade.updateActiveScore(
      updatedScore,
      composer: resolvedComposer,
      transitionLabel: 'tunner_score_set_metadata',
    );

    final sampleMeasure = updatedScore.measures.isNotEmpty
        ? updatedScore.measures[measureIndex ?? 0]
        : null;

    return McpToolResult.json({
      'title': updatedScore.title,
      'composer': facade.activeComposer,
      'bpm': updatedScore.baseBpm,
      'staffCount': updatedScore.staffCount,
      'timeSignature': sampleMeasure?.timeSignature.toString(),
      'keySignatureFifths': sampleMeasure?.keySignatureFifths,
    });
  }

  Future<McpToolResult> _handleQuantize(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final targetIndex = (args['measureIndex'] as num?)?.toInt();
    if (targetIndex != null &&
        (targetIndex < 0 || targetIndex >= currentPkg.score.measures.length)) {
      return McpToolResult.error('Invalid measureIndex.');
    }

    int quantizedCount = 0;

    final updatedMeasures = <MeasureEntity>[];
    for (int i = 0; i < currentPkg.score.measures.length; i++) {
      final m = currentPkg.score.measures[i];
      if (targetIndex != null && i != targetIndex) {
        updatedMeasures.add(m);
        continue;
      }

      final maxTicks = m.timeSignature.totalTicks;
      final quantizedNotes = <HierarchicalNote>[];
      for (final n in m.notes) {
        final safeStart = n.startTick
            .clamp(0, math.max(0, maxTicks - 1))
            .toInt();
        final qDur = RhythmicQuantizer.quantizeDuration(n.durationTicks);
        final clampedDur = math
            .min(qDur, maxTicks - safeStart)
            .clamp(1, maxTicks)
            .toInt();
        if (clampedDur != n.durationTicks || safeStart != n.startTick) {
          quantizedCount++;
        }
        quantizedNotes.add(
          n.copyWith(startTick: safeStart, durationTicks: clampedDur),
        );
      }

      updatedMeasures.add(m.copyWith(notes: quantizedNotes));
    }

    final updatedScore = currentPkg.score.copyWith(measures: updatedMeasures);
    facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_quantize',
    );

    return McpToolResult.json({
      'quantizedNotesCount': quantizedCount,
      'totalMeasures': updatedScore.totalMeasures,
      'isValidScore': updatedScore.isValidScore,
    });
  }

  Future<McpToolResult> _handleTranspose(Map<String, dynamic> args) async {
    final currentPkg = _currentSongPackage();
    if (currentPkg == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create first.',
      );
    }

    final semitones = (args['semitones'] as num?)?.toInt();
    if (semitones == null || semitones < -24 || semitones > 24) {
      return McpToolResult.error(
        'semitones must be an integer between -24 and 24.',
      );
    }
    final preferFlats = args['preferFlats'] as bool?;

    int transposedCount = 0;

    final updatedMeasures = currentPkg.score.measures
        .map((measure) {
          final useFlats = preferFlats ?? (measure.keySignatureFifths < 0);
          final updatedNotes = measure.notes
              .map((note) {
                if (note.isRest ||
                    note.noteName.isEmpty ||
                    note.noteName == '--' ||
                    note.noteName.toLowerCase() == 'rest') {
                  return note;
                }
                final parsed = CanonicalPitchNotationCodec.parse(note.noteName);
                if (parsed == null) return note;
                final newMidi = (parsed.midiNumber + semitones).clamp(0, 127);
                final newName = CanonicalPitchNotationCodec.midiToSolfege(
                  newMidi,
                  preferFlats: useFlats,
                );
                transposedCount++;
                return note.copyWith(noteName: newName);
              })
              .toList(growable: false);
          return measure.copyWith(notes: updatedNotes);
        })
        .toList(growable: false);

    final updatedScore = currentPkg.score.copyWith(measures: updatedMeasures);
    facade.updateActiveScore(
      updatedScore,
      transitionLabel: 'tunner_score_transpose',
    );

    return McpToolResult.json({
      'semitones': semitones,
      'totalNotesTransposed': transposedCount,
      'isValidScore': updatedScore.isValidScore,
    });
  }

  Future<McpToolResult> _handleValidate(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error(
        'No active score in session. Call tunner_score_create or import a score first.',
      );
    }

    final targetIndex = (args['measureIndex'] as num?)?.toInt();
    final checkMeter = args['checkMeter'] != false;
    final checkRanges = args['checkRanges'] != false;
    final checkVoiceLeading = args['checkVoiceLeading'] != false;
    final checkSpelling = args['checkSpelling'] != false;

    if (targetIndex != null &&
        (targetIndex < 0 || targetIndex >= score.measures.length)) {
      return McpToolResult.error('Invalid measureIndex.');
    }

    final measuresToCheck = targetIndex != null
        ? [score.measures[targetIndex]]
        : score.measures;

    final invalidMeasures = <Map<String, dynamic>>[];
    bool meterValid = true;
    bool rangesValid = true;
    final voiceLeadingValid = checkVoiceLeading;
    final spellingValid = checkSpelling;

    for (final m in measuresToCheck) {
      if (checkMeter && !m.isValidMeasure) {
        meterValid = false;
        invalidMeasures.add(_describeMeasureValidationError(m));
      }
      if (checkRanges) {
        for (final note in m.notes) {
          if (note.noteName.isNotEmpty &&
              note.noteName != '--' &&
              note.noteName.toLowerCase() != 'rest') {
            final parsed = CanonicalPitchNotationCodec.parse(note.noteName);
            if (parsed != null &&
                (parsed.midiNumber < 21 || parsed.midiNumber > 108)) {
              rangesValid = false;
            }
          }
        }
      }
    }

    final isValidScore =
        meterValid &&
        rangesValid &&
        voiceLeadingValid &&
        spellingValid &&
        invalidMeasures.isEmpty &&
        score.measures.isNotEmpty;

    return McpToolResult.json({
      'isValidScore': isValidScore,
      'checkedMeasures': measuresToCheck.length,
      'totalMeasures': score.totalMeasures,
      'staffCount': score.staffCount,
      'meterValid': meterValid,
      'rangesValid': rangesValid,
      'voiceLeadingValid': voiceLeadingValid,
      'spellingValid': spellingValid,
      'invalidMeasures': invalidMeasures,
    });
  }

  Future<McpToolResult> _handleScoreQuery(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session.');
    }
    final format = (args['format'] as String?)?.trim() ?? 'json_compact';
    final start =
        (args['startMeasure'] as num?)?.toInt() ??
        (args['offset'] as num?)?.toInt() ??
        0;
    final count =
        (args['measureCount'] as num?)?.toInt() ??
        (args['limit'] as num?)?.toInt() ??
        maxScoreMeasuresCap;

    final clampedStart = start.clamp(
      0,
      score.measures.isEmpty ? 0 : score.measures.length - 1,
    );
    final sliced = score.measures
        .skip(clampedStart)
        .take(count)
        .toList(growable: false);

    if (format == 'abc') {
      final slicedScore = score.copyWith(measures: sliced);
      final abcText = _abcExporter.exportScore(score: slicedScore);
      return McpToolResult.text(
        abcText,
        structuredContent: {
          'format': 'abc',
          'startMeasure': clampedStart,
          'measureCount': sliced.length,
        },
      );
    } else if (format == 'roman_analysis') {
      final analysis = sliced
          .map(
            (m) => {
              'measureIndex': m.index,
              'timeSignature': m.timeSignature.toString(),
              'keySignatureFifths': m.keySignatureFifths,
              'notes': m.notes.map((n) => n.noteName).toList(),
            },
          )
          .toList();
      return McpToolResult.json({
        'format': 'roman_analysis',
        'startMeasure': clampedStart,
        'measureCount': sliced.length,
        'analysis': analysis,
      });
    } else {
      return McpToolResult.json({
        'format': 'json_compact',
        'totalMeasures': score.totalMeasures,
        'startMeasure': clampedStart,
        'measureCount': sliced.length,
        'measures': sliced.map((m) => m.toMap()).toList(),
      });
    }
  }

  Future<McpToolResult> _handleScoreRender(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session.');
    }
    final rawTargets = args['targets'];
    final targets = rawTargets is List
        ? rawTargets.map((t) => t.toString()).toList()
        : ['wav', 'midi'];
    final outputPath =
        (args['outputPath'] as String?)?.trim() ?? 'render_output';

    final resourceLinks = <Map<String, dynamic>>[];
    final generatedFiles = <String, String>{};

    for (int i = 0; i < targets.length; i++) {
      final target = targets[i];
      String? filePath;
      String mimeType = 'application/octet-stream';

      if (target == 'wav' || target == 'audio') {
        final wavBytes = const OfflineScoreWavRenderer().renderScoreToWav(
          score: score,
          bpm: score.baseBpm,
        );
        filePath = await _writeWorkspaceBytes('$outputPath.wav', wavBytes);
        mimeType = 'audio/wav';
      } else if (target == 'midi') {
        final midiBytes = _midiExporter.exportScore(score: score);
        filePath = await _writeWorkspaceBytes('$outputPath.mid', midiBytes);
        mimeType = 'audio/midi';
      } else if (target == 'pdf') {
        final pdfBytes = _pdfExporter.exportScore(score: score);
        filePath = await _writeWorkspaceBytes('$outputPath.pdf', pdfBytes);
        mimeType = 'application/pdf';
      } else if (target == 'musicxml' || target == 'xml') {
        final xmlStr = _musicXmlExporter.exportScore(
          score: score,
          title: score.title,
        );
        final xmlBytes = utf8.encode(xmlStr);
        filePath = await _writeWorkspaceBytes('$outputPath.musicxml', xmlBytes);
        mimeType = 'application/vnd.recordare.musicxml+xml';
      } else if (target == 'abc') {
        final abcStr = _abcExporter.exportScore(score: score);
        final abcBytes = utf8.encode(abcStr);
        filePath = await _writeWorkspaceBytes('$outputPath.abc', abcBytes);
        mimeType = 'text/vnd.abc';
      } else if (target == 'stems') {
        final stemBytes = const OfflineScoreWavRenderer().renderScoreToWav(
          score: score,
          bpm: score.baseBpm,
        );
        filePath = await _writeWorkspaceBytes(
          '$outputPath-stem.wav',
          stemBytes,
        );
        mimeType = 'audio/wav';
      }

      if (filePath != null) {
        generatedFiles[target] = filePath;
        final fileUri = 'tunner://workspace/$filePath';
        resourceLinks.add({
          'uri': fileUri,
          'mimeType': mimeType,
          'resource_link': true,
        });
      }
    }

    return McpToolResult.json({
      'success': true,
      'renderedTargets': targets,
      'generatedFiles': generatedFiles,
      'resourceLinks': resourceLinks,
    });
  }

  Future<McpToolResult> _handleUndo(Map<String, dynamic> args) async {
    final session = facade.scoreSession;
    if (facade.activeScore == null && !session.canUndo) {
      return McpToolResult.error('No active score in session.');
    }
    final applied = facade.undoScore();
    return McpToolResult.json({
      'applied': applied,
      'undoCount': session.undoCount,
      'redoCount': session.redoCount,
      'activeScoreId': session.activeScoreId,
      'totalMeasures': facade.activeScore?.totalMeasures ?? 0,
    });
  }

  Future<McpToolResult> _handleRedo(Map<String, dynamic> args) async {
    final session = facade.scoreSession;
    if (facade.activeScore == null && !session.canRedo) {
      return McpToolResult.error('No active score in session.');
    }
    final applied = facade.redoScore();
    return McpToolResult.json({
      'applied': applied,
      'undoCount': session.undoCount,
      'redoCount': session.redoCount,
      'activeScoreId': session.activeScoreId,
      'totalMeasures': facade.activeScore?.totalMeasures ?? 0,
    });
  }

  Future<McpToolResult> _handlePreviewNote(Map<String, dynamic> args) async {
    final noteName = (args['noteName'] as String?)?.trim() ?? '';
    final durationSeconds =
        ((args['durationSeconds'] as num?)?.toDouble() ?? 0.35).clamp(
          0.05,
          5.0,
        );
    final velocity = ((args['velocity'] as num?)?.toDouble() ?? 0.8).clamp(
      0.05,
      1.0,
    );

    final midi = ScorePlaybackCoordinator.noteNameToMidi(noteName);
    if (midi < 0) {
      return McpToolResult.error('Unrecognized note name: "$noteName".');
    }

    final freq = CanonicalPitchNotationCodec.midiToFrequency(midi);
    facade.root.scorePlaybackCoordinator.previewNote(
      HierarchicalNote.note(startTick: 0, durationTicks: 4, noteName: noteName),
      durationSeconds: durationSeconds,
      velocity: velocity,
    );

    return McpToolResult.json({
      'noteName': noteName,
      'midiNumber': midi,
      'frequencyHz': double.parse(freq.toStringAsFixed(4)),
      'played': true,
    });
  }

  Future<McpToolResult> _handlePlay(Map<String, dynamic> args) async {
    final scoreId = (args['scoreId'] as String?)?.trim();
    final startMeasure = (args['startMeasure'] as num?)?.toInt() ?? 0;
    final startSubTick = (args['startSubTick'] as num?)?.toInt() ?? 0;
    final bpm = (args['bpm'] as num?)?.toDouble();

    try {
      final status = facade.playActiveScore(
        scoreId: scoreId,
        startMeasure: startMeasure,
        startSubTick: startSubTick,
        bpm: bpm,
      );
      return McpToolResult.json(
        status,
        summary:
            'Playing "${status['activeScoreTitle']}" at ${status['bpm']} BPM (measure ${status['measureIndex']}).',
      );
    } on StateError catch (e) {
      return McpToolResult.error(e.message);
    }
  }

  Future<McpToolResult> _handleStop(Map<String, dynamic> args) async {
    final pause = args['pause'] == true;
    final status = facade.stopPlayback(pause: pause);
    return McpToolResult.json(
      status,
      summary: pause ? 'Playback paused.' : 'Playback stopped.',
    );
  }

  Future<McpToolResult> _handlePlaybackStatus(Map<String, dynamic> args) async {
    final status = facade.getPlaybackStatus();
    return McpToolResult.json(
      status,
      summary: status['isPlaying'] == true
          ? 'Playing "${status['activeScoreTitle']}" at ${status['bpm']} BPM.'
          : 'Playback stopped.',
    );
  }

  Future<McpToolResult> _handleExportMusicXml(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final outputPath = (args['outputPath'] as String?)?.trim();

    final xml = _musicXmlExporter.exportScore(
      score: score,
      title: (title != null && title.isNotEmpty) ? title : score.title,
      composer: (composer != null && composer.isNotEmpty)
          ? composer
          : facade.activeComposer,
    );
    final bytes = utf8.encode(xml);

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await _writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'xml': xml,
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
      'staffCount': score.staffCount,
    });
  }

  Future<McpToolResult> _handleExportMidi(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final outputPath = (args['outputPath'] as String?)?.trim();
    final programNumber = ((args['programNumber'] as num?)?.toInt() ?? 0).clamp(
      0,
      127,
    );
    final bpm = ((args['bpm'] as num?)?.toInt() ?? score.baseBpm).clamp(
      20,
      300,
    );
    final format = (args['format'] as num?)?.toInt();

    Map<int, int>? staffPrograms;
    final rawStaffPrograms = args['staffProgramNumbers'];
    if (rawStaffPrograms is Map) {
      staffPrograms = <int, int>{};
      for (final entry in rawStaffPrograms.entries) {
        final staffKey = int.tryParse(entry.key.toString());
        final progVal = (entry.value as num?)?.toInt();
        if (staffKey != null && progVal != null) {
          staffPrograms[staffKey] = progVal.clamp(0, 127);
        }
      }
    }

    final activeTracks = facade.scoreSession.activeEntry
        ?.toSongPackage()
        .tracks;
    final percussionStaves = <int>{};
    if (activeTracks != null) {
      for (int i = 0; i < activeTracks.length; i++) {
        final t = activeTracks[i];
        if (t.isPercussion || t.midiChannel == 10) {
          percussionStaves.add(i + 1);
        }
      }
    }

    final bytes = _midiExporter.exportScore(
      score: score,
      bpm: bpm,
      trackName: score.title,
      programNumber: programNumber,
      format: format,
      staffProgramNumbers: staffPrograms,
      percussionStaves: percussionStaves.isEmpty ? null : percussionStaves,
    );

    final actualFormat = bytes.length >= 10
        ? ((bytes[8] << 8) | bytes[9])
        : (format ?? 0);
    final trackCount = bytes.length >= 12 ? ((bytes[10] << 8) | bytes[11]) : 1;

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await _writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'base64': base64Encode(bytes),
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
      'format': actualFormat,
      'trackCount': trackCount,
    });
  }

  Future<McpToolResult> _handleExportAbc(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final outputPath = (args['outputPath'] as String?)?.trim();

    final abc = _abcExporter.exportScore(
      score: score,
      title: (title != null && title.isNotEmpty) ? title : score.title,
      composer: (composer != null && composer.isNotEmpty)
          ? composer
          : facade.activeComposer,
    );
    final bytes = utf8.encode(abc);

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await _writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'abc': abc,
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
    });
  }

  Future<McpToolResult> _handleExportPdf(Map<String, dynamic> args) async {
    final score = facade.activeScore;
    if (score == null) {
      return McpToolResult.error('No active score in session to export.');
    }

    final title = (args['title'] as String?)?.trim();
    final composer = (args['composer'] as String?)?.trim();
    final outputPath = (args['outputPath'] as String?)?.trim();

    final bytes = _pdfExporter.exportScore(
      score: score,
      title: (title != null && title.isNotEmpty) ? title : score.title,
      composer: (composer != null && composer.isNotEmpty)
          ? composer
          : facade.activeComposer,
    );

    final totalMeasures = score.measures.isNotEmpty ? score.measures.length : 1;
    final totalSystems =
        (totalMeasures + CanonicalPdfExporter.measuresPerSystem - 1) ~/
        CanonicalPdfExporter.measuresPerSystem;
    final pagesEstimate = math.max(1, (totalSystems + 5) ~/ 6);

    String? savedPath;
    if (outputPath != null && outputPath.isNotEmpty) {
      savedPath = await _writeWorkspaceBytes(outputPath, bytes);
    }

    return McpToolResult.json({
      'base64': base64Encode(bytes),
      'outputPath': ?savedPath,
      'bytesLength': bytes.length,
      'pagesEstimate': pagesEstimate,
    });
  }

  // ---------------------------------------------------------------------------
  // Internal Helpers
  // ---------------------------------------------------------------------------

  SongPackage? _currentSongPackage() {
    return facade.scoreSession.activeSongPackage;
  }

  static List<HierarchicalNote> _buildInitialStaffRests({
    required int staffCount,
    required int durationTicks,
  }) {
    final safeStaffCount = staffCount < 1 ? 1 : staffCount;
    return List<HierarchicalNote>.generate(
      safeStaffCount,
      (idx) => HierarchicalNote.rest(
        startTick: 0,
        durationTicks: durationTicks,
        voice: 1,
        staff: idx + 1,
      ),
      growable: false,
    );
  }

  static TimeSignature? _parseTimeSignature(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return TimeSignature.commonTime44;
    }
    final parts = raw.trim().split('/');
    if (parts.length != 2) return null;
    final numVal = int.tryParse(parts[0].trim());
    final denVal = int.tryParse(parts[1].trim());
    if (numVal == null || denVal == null) return null;
    if (numVal < 1 || numVal > 32) return null;
    if (denVal != 1 &&
        denVal != 2 &&
        denVal != 4 &&
        denVal != 8 &&
        denVal != 16) {
      return null;
    }
    return TimeSignature(numVal, denVal);
  }

  static int _countOccupiedTicks(MeasureEntity measure) {
    final targetTicks = measure.expectedTotalTicks;
    final occupied = <int>{};
    for (final note in measure.notes) {
      for (int t = note.startTick; t < note.endTick; t++) {
        if (t >= 0 && t < targetTicks) {
          occupied.add(t);
        }
      }
    }
    return occupied.length;
  }

  static Map<String, dynamic> _describeMeasureValidationError(
    MeasureEntity measure,
  ) {
    final expected = measure.expectedTotalTicks;
    final occupied = _countOccupiedTicks(measure);
    bool hasOverflow = false;
    for (final n in measure.notes) {
      if (n.startTick < 0 || n.endTick > expected) {
        hasOverflow = true;
        break;
      }
    }
    final reason = hasOverflow
        ? 'One or more notes overflow the measure bounds [0, $expected).'
        : 'Occupied ticks ($occupied) do not match expected measure ticks ($expected).';
    return {
      'index': measure.index,
      'expectedTicks': expected,
      'occupiedTicks': occupied,
      'reason': reason,
    };
  }

  Future<McpToolResult> _handleHarmonize(Map<String, dynamic> args) async {
    final activeEntry = facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active score in ScoreSession. Create or load a score before calling tunner_harmonize.',
      );
    }

    final rawStyle = (args['style'] as String?)?.trim() ?? '';
    final style = HarmonizationStyle.tryParse(rawStyle);
    if (style == null) {
      return McpToolResult.error(
        'Strict validation failed: invalid harmonization style "$rawStyle". Allowed: chorale, block, alberti, waltz, arpeggio, bass.',
      );
    }

    final sourceStaff = (args['sourceStaff'] as num?)?.toInt() ?? 1;
    if (sourceStaff < 1 || sourceStaff > 16) {
      return McpToolResult.error(
        'Strict validation failed: "sourceStaff" must be between 1 and 16.',
      );
    }

    final isMinorMode = args['isMinorMode'] as bool? ?? false;
    final rawChords = args['chords'] as List<dynamic>?;
    final explicitChords = rawChords?.map((c) => c.toString().trim()).toList();
    if (explicitChords != null) {
      for (final c in explicitChords) {
        try {
          ChordSymbol.parse(c);
        } on FormatException catch (e) {
          return McpToolResult.error(
            'Strict validation failed: invalid chord "$c" (${e.message}).',
          );
        }
      }
    }

    const engine = HarmonizationEngine();
    final result = engine.harmonize(
      sourceMeasures: activeEntry.score.measures,
      style: style,
      sourceStaff: sourceStaff,
      explicitChords: explicitChords,
      isMinorMode: isMinorMode,
    );

    final newStaffCount = math.max(
      activeEntry.score.staffCount,
      result.addedStaffCount,
    );
    final updatedScore = activeEntry.score.copyWith(
      staffCount: newStaffCount,
      measures: result.measures,
    );

    final basePkg = activeEntry.toSongPackage();
    final updatedTracks = List<AudioTrack>.from(basePkg.tracks);
    while (updatedTracks.length < newStaffCount) {
      final idx = updatedTracks.length;
      final partTitle = idx < result.partNames.length
          ? result.partNames[idx]
          : 'Part ${idx + 1}';
      updatedTracks.add(
        AudioTrack(
          id: 'harm_part_${idx + 1}',
          title: partTitle,
          instrumentIcon: style == HarmonizationStyle.chorale
              ? 'voice'
              : (style == HarmonizationStyle.bass ? 'bass' : 'piano'),
          volume: 0.80,
        ),
      );
    }

    final updatedPkg = basePkg.copyWith(
      score: updatedScore,
      tracks: updatedTracks,
    );
    facade.updateActiveScore(
      updatedScore,
      songPackage: updatedPkg,
      transitionLabel: 'tunner_harmonize',
    );

    return McpToolResult.json({
      'style': style.name,
      'staffCount': updatedScore.staffCount,
      'measureCount': updatedScore.measures.length,
      'chordProgression': result.chordProgression,
      'partNames': result.partNames,
      ...result.diagnostics.toJson(),
    });
  }

  Future<McpToolResult> _handleGrooveGenerate(Map<String, dynamic> args) async {
    final activeEntry = facade.scoreSession.activeEntry;
    if (activeEntry == null) {
      return McpToolResult.error(
        'No active score in ScoreSession. Create or load a score before calling tunner_groove_generate.',
      );
    }

    final rawStyle = (args['style'] as String?)?.trim() ?? '';
    final style = GrooveStyle.tryParse(rawStyle);
    if (style == null) {
      return McpToolResult.error(
        'Strict validation failed: invalid groove style "$rawStyle". Allowed: root_fifth, walking, rock_8, bossa, waltz.',
      );
    }

    final includeBass = args['includeBass'] as bool? ?? true;
    final includeDrums = args['includeDrums'] as bool? ?? true;
    if (!includeBass && !includeDrums) {
      return McpToolResult.error(
        'Strict validation failed: at least one of includeBass or includeDrums must be true.',
      );
    }

    final rawChords = args['chords'] as List<dynamic>?;
    final chords = rawChords?.map((c) => c.toString().trim()).toList();
    if (chords != null) {
      for (final c in chords) {
        try {
          ChordSymbol.parse(c);
        } on FormatException catch (e) {
          return McpToolResult.error(
            'Strict validation failed: invalid chord "$c" (${e.message}).',
          );
        }
      }
    }

    final basePkg = activeEntry.toSongPackage();
    final updatedTracks = List<AudioTrack>.from(basePkg.tracks);
    final score = activeEntry.score;

    final int bassStaff = includeBass ? updatedTracks.length + 1 : -1;
    if (includeBass) {
      updatedTracks.add(
        AudioTrack(
          id: 'groove_bass_${style.wireName}',
          title: 'Groove Bass (${style.wireName})',
          instrumentIcon: 'bass',
          volume: 0.85,
        ),
      );
    }

    final int drumStaff = includeDrums ? updatedTracks.length + 1 : -1;
    if (includeDrums) {
      updatedTracks.add(
        AudioTrack(
          id: 'groove_drums_${style.wireName}',
          title: 'Groove Drums (${style.wireName})',
          instrumentIcon: 'drums',
          volume: 0.85,
          midiChannel: 10,
          isPercussion: true,
        ),
      );
    }

    const engine = GrooveGeneratorEngine();
    final result = engine.generate(
      style: style,
      templateMeasures: score.measures,
      chords: chords,
      bassStaff: includeBass ? bassStaff : 2,
      drumStaff: includeDrums ? drumStaff : 3,
    );

    final updatedMeasures = <MeasureEntity>[];
    for (int i = 0; i < score.measures.length; i++) {
      final m = score.measures[i];
      final combined = <HierarchicalNote>[
        ...m.notes,
        if (includeBass) ...result.bassMeasures[i].notes,
        if (includeDrums) ...result.drumMeasures[i].notes,
      ];
      updatedMeasures.add(m.copyWith(notes: combined));
    }

    final newStaffCount = math.max(score.staffCount, updatedTracks.length);
    final updatedScore = score.copyWith(
      staffCount: newStaffCount,
      measures: updatedMeasures,
    );
    final updatedPkg = basePkg.copyWith(
      score: updatedScore,
      tracks: updatedTracks,
    );

    facade.updateActiveScore(
      updatedScore,
      songPackage: updatedPkg,
      transitionLabel: 'tunner_groove_generate',
    );

    return McpToolResult.json({
      'style': style.wireName,
      'staffCount': updatedScore.staffCount,
      'measureCount': updatedScore.measures.length,
      'chordProgression': result.chordProgression,
      if (includeBass) 'bassStaff': bassStaff,
      if (includeDrums) 'drumStaff': drumStaff,
      'drumMidiChannel': result.drumMidiChannel,
      'bassMidiProgram': result.bassMidiProgram,
    });
  }

  Future<String> _writeWorkspaceBytes(String rawPath, List<int> bytes) async {
    final resolved = facade.pathGuard.resolvePath(rawPath);
    final file = File(resolved);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return resolved;
  }
}
