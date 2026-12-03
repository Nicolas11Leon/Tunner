import '../../../features/acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../features/tuner/domain/acoustic_rigor_profile.dart';
import '../../../features/tuner/domain/note_entity.dart';
import '../../../features/tuner/domain/temperament_engine.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'tuner_acoustic_context.dart';

class TunerAcousticMcpResourcesPrompts {
  final TunerAcousticMcpContext ctx;

  const TunerAcousticMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://tuner/temperaments',
        name: 'Historical Temperaments Catalog',
        description:
            'Complete catalog of the 11 historical and microtonal temperaments in TemperamentEngine.',
        mimeType: 'application/json',
        reader: () async {
          final items = TemperamentEngine.allTemperaments
              .map(
                (t) => {
                  'id': t.id,
                  'name': t.name,
                  'historicalEra': t.historicalEra,
                  'description': t.description,
                  'centsOffsets': t.centsOffsets,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://tuner/temperaments',
            data: {'count': items.length, 'temperaments': items},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://tuner/rigor-presets',
        name: 'Acoustic Rigor Presets',
        description:
            'Catalog of the 6 acoustic rigor profiles (AcousticRigorPreset) with DSP sensitivity parameters.',
        mimeType: 'application/json',
        reader: () async {
          final presets = AcousticRigorPreset.values
              .map((preset) {
                final profile = AcousticRigorProfile.fromPreset(preset);
                return {
                  ...profile.toJson(),
                  'displayName': preset.displayName,
                  'subtitle': preset.subtitle,
                  'description': preset.description,
                };
              })
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://tuner/rigor-presets',
            data: {'count': presets.length, 'presets': presets},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://tuner/note-reference',
        name: 'Chromatic Note Reference (Octave 4, A4=440 Hz)',
        description:
            'Canonical chromatic reference table mapping solfege and English note names to MIDI numbers and 12-EDO frequencies at A4=440 Hz.',
        mimeType: 'application/json',
        reader: () async {
          final notes = <Map<String, dynamic>>[];
          for (int i = 0; i < 12; i++) {
            final midi = 60 + i; // C4..B4
            final english =
                '${TemperamentEngine.chromaticNoteNamesEnglish[i]}4';
            final solfege = '${TemperamentEngine.chromaticNoteNames[i]}4';
            final freq = NoteEntity.frequencyForNote(english, a4Ref: 440.0);
            notes.add({
              'degree': i,
              'solfegeName': solfege,
              'englishName': english,
              'midiNumber': midi,
              'frequencyHz': freq,
            });
          }
          return McpResourceContent.json(
            uri: 'tunner://tuner/note-reference',
            data: {'a4Ref': 440.0, 'octave': 4, 'notes': notes},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://acoustic-lab/harmonic-intervals',
        name: 'Harmonic Series Partials and THD Thresholds',
        description:
            'Canonical table of the first 8 harmonic series partials and Total Harmonic Distortion (THD) timbre classification thresholds.',
        mimeType: 'application/json',
        reader: () async {
          final harmonics = List.generate(
            8,
            (idx) => {
              'k': idx + 1,
              'label': HarmonicBarEntity.getLabelForHarmonic(idx + 1),
            },
            growable: false,
          );
          return McpResourceContent.json(
            uri: 'tunner://acoustic-lab/harmonic-intervals',
            data: {
              'harmonics': harmonics,
              'thdThresholds': const [
                {
                  'maxPercent': 8.0,
                  'classification':
                      'Puro y Suave (Tipo Senoidal / Flauta Dulce)',
                },
                {
                  'maxPercent': 25.0,
                  'classification':
                      'Cálido y Redondo (Flauta Traversa / Voz Media)',
                },
                {
                  'maxPercent': 55.0,
                  'classification':
                      'Brillante y Resonante (Violín / Vientos Madera)',
                },
                {
                  'maxPercent': 100.0,
                  'classification':
                      'Penetrante y Armónico (Trompeta / Caña Doble)',
                },
              ],
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'audit_recording_intonation_and_timbre',
        description:
            'Guided acoustic audit pipeline combining noise-floor analysis, pitch contour detection under a temperament, and harmonic series timbre analysis.',
        arguments: const [
          McpPromptArgument(
            name: 'wavFilePath',
            description: 'Workspace-relative path to the WAV recording.',
            required: true,
          ),
          McpPromptArgument(
            name: 'temperamentId',
            description: 'Target temperament ID (default equal).',
            required: false,
          ),
          McpPromptArgument(
            name: 'a4Ref',
            description: 'Concert pitch A4 in Hz (default 440.0).',
            required: false,
          ),
        ],
        builder: (args) async {
          final wavPath = args['wavFilePath']!;
          final temperamentId = args['temperamentId'] ?? 'equal';
          final a4Ref = args['a4Ref'] ?? '440.0';
          return McpPromptResult(
            description: 'Intonation and timbre forensic audit workflow.',
            messages: [
              McpPromptMessage.user(
                'Perform a full acoustic intonation and timbre audit on "$wavPath" '
                '(temperament: "$temperamentId", A4=$a4Ref Hz):\n'
                '1. Call `tunner_analyze_noise_floor_wav` to inspect RMS noise floor and DC offset.\n'
                '2. Call `tunner_detect_pitch_wav` with `temperamentId: "$temperamentId"` and `a4Ref: $a4Ref`.\n'
                '3. Call `tunner_analyze_harmonics_wav` to measure THD %, spectral centroid, and timbre quality.\n'
                '4. Summarize pitch stability, cents deviation, and overtone profile.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'compare_historical_temperaments',
        description:
            'Guided comparison of 12-EDO, Just Intonation, Werckmeister III, and Vallotti frequency tables in a target key.',
        arguments: const [
          McpPromptArgument(
            name: 'rootKey',
            description: 'Chromatic tonic index 0..11 (default 0 = C/Do).',
            required: false,
          ),
          McpPromptArgument(
            name: 'octave',
            description: 'Target octave 0..8 (default 4).',
            required: false,
          ),
          McpPromptArgument(
            name: 'a4Ref',
            description: 'Concert pitch A4 in Hz (default 440.0).',
            required: false,
          ),
        ],
        builder: (args) async {
          final rootKey = args['rootKey'] ?? '0';
          final octave = args['octave'] ?? '4';
          final a4Ref = args['a4Ref'] ?? '440.0';
          return McpPromptResult(
            description: 'Historical temperament comparison workflow.',
            messages: [
              McpPromptMessage.user(
                'Compare historical temperaments for rootKey=$rootKey, octave=$octave, A4=$a4Ref Hz:\n'
                '1. Read `tunner://tuner/temperaments`.\n'
                '2. Call `tunner_temperament_table` for "equal", "just_intonation", "werckmeister_iii", and "vallotti".\n'
                '3. Contrast major thirds, pure fifths, and wolf intervals across the four systems.',
              ),
            ],
          );
        },
      ),
    );
  }
}
