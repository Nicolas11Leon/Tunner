import 'dart:math' as math;
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'notation_editor_context.dart';

class NotationEditorMcpResourcesPrompts {
  final NotationEditorMcpContext ctx;

  const NotationEditorMcpResourcesPrompts(this.ctx);

  void registerCompositionResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://score/active',
        name: 'Active Score',
        description:
            'Paginated hierarchical state of the active polyphonic score in the MCP session (?offset=0&limit=64).',
        mimeType: 'application/json',
        reader: () => readActiveScoreResource(),
        queryReader: ({Map<String, String>? queryParameters}) =>
            readActiveScoreResource(queryParameters: queryParameters),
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
          final session = ctx.facade.scoreSession;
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
          data: ctx.facade.getPlaybackStatus(),
        ),
      ),
    );
  }

  void registerResources(McpRegistry registry) {
    registerCompositionResources(registry);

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

  void registerPrompts(McpRegistry registry) {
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

  Future<McpResourceContent> readActiveScoreResource({
    Map<String, String>? queryParameters,
  }) async {
    final score = ctx.facade.activeScore;
    if (score == null) {
      return McpResourceContent.json(
        uri: 'tunner://score/active',
        data: {'hasActiveScore': false, 'score': null},
      );
    }

    final rawOffset = int.tryParse(queryParameters?['offset'] ?? '');
    final rawLimit = int.tryParse(queryParameters?['limit'] ?? '');
    final offset = math.max(0, rawOffset ?? 0);
    final limit =
        (rawLimit ?? NotationEditorMcpContext.defaultActiveScorePageLimit)
            .clamp(1, NotationEditorMcpContext.maxActiveScorePageLimit);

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
        'id': ctx.facade.activeScoreId ?? 'mcp_score_default',
        'title': score.title,
        'composer': ctx.facade.activeComposer,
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
}
