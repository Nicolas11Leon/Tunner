import '../../../features/song_library/domain/song_package_entity.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'notation_editor_context.dart';
import 'notation_handlers_editing.dart';
import 'notation_handlers_measure_ops.dart';
import 'notation_handlers_playback_export.dart';
import 'notation_handlers_project.dart';

class NotationEditorMcpTools2 {
  final NotationEditorMcpContext ctx;
  final NotationEditorMcpHandlers1 handlers1;
  final NotationEditorMcpHandlers2 handlers2;
  final NotationEditorMcpHandlers3 handlers3;
  final NotationEditorMcpHandlers4 handlers4;

  const NotationEditorMcpTools2(
    this.ctx,
    this.handlers1,
    this.handlers2,
    this.handlers3,
    this.handlers4,
  );

  void registerErgonomicCompositionTools(McpRegistry registry) {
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
              'maximum': NotationEditorMcpContext.maxScoreMeasuresCap,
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
        handler: handlers4.handleProjectNew,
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
        handler: handlers4.handlePartAdd,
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
        handler: handlers4.handleNotesWrite,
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
        handler: handlers1.handleChordsWrite,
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
        handler: handlers3.handleHarmonize,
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
        handler: handlers3.handleGrooveGenerate,
      ),
    );
  }

  McpToolDefinition buildGetMeasureTool() => McpToolDefinition(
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
    handler: handlers1.handleGetMeasure,
  );

  McpToolDefinition buildTransposeTool() => McpToolDefinition(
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
    handler: handlers2.handleTranspose,
  );

  McpToolDefinition buildQueryTool() => McpToolDefinition(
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
    handler: handlers2.handleScoreQuery,
  );

  McpToolDefinition buildValidateTool() => McpToolDefinition(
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
    handler: handlers2.handleValidate,
  );

  McpToolDefinition buildRenderTool() => McpToolDefinition(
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
    handler: handlers2.handleScoreRender,
  );

  McpToolDefinition buildUndoTool() => McpToolDefinition(
    name: 'tunner_score_undo',
    description: 'Reverts the most recent edit on the active score.',
    inputSchema: {'type': 'object', 'properties': <String, Object?>{}},
    handler: handlers2.handleUndo,
  );

  McpToolDefinition buildRedoTool() => McpToolDefinition(
    name: 'tunner_score_redo',
    description:
        'Re-applies the most recently undone edit on the active score.',
    inputSchema: {'type': 'object', 'properties': <String, Object?>{}},
    handler: handlers2.handleRedo,
  );

  McpToolDefinition buildExportMusicXmlTool() => McpToolDefinition(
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
    handler: handlers3.handleExportMusicXml,
  );

  McpToolDefinition buildExportMidiTool() => McpToolDefinition(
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
    handler: handlers3.handleExportMidi,
  );

  McpToolDefinition buildExportAbcTool() => McpToolDefinition(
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
    handler: handlers3.handleExportAbc,
  );

  McpToolDefinition buildExportPdfTool() => McpToolDefinition(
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
    handler: handlers3.handleExportPdf,
  );
}
