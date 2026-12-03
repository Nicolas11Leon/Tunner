import '../../../features/chord_analyzer/domain/chord_entity.dart';
import '../../../features/harmonic_tutor/domain/harmonic_role_entity.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'harmony_chords_context.dart';
import 'harmony_chords_handlers.dart';

class HarmonyChordsMcpResourcesPrompts {
  final HarmonyChordsMcpContext ctx;
  final HarmonyChordsMcpHandlers handlers;

  const HarmonyChordsMcpResourcesPrompts(this.ctx, this.handlers);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://harmony/chord-qualities',
        name: 'Supported Chord Qualities Catalog',
        description:
            'Canonical catalog of supported harmonic chord qualities, interval formulas, and semitone offsets.',
        mimeType: 'application/json',
        reader: () async {
          final qualities = ChordQuality.values
              .map(
                (q) => {
                  'id': q.name,
                  'symbolSuffix': q.symbolSuffix,
                  'nameSpanish': q.nameSpanish,
                  'intervalsSemitones': q.intervalsInSemitones,
                  'formula': q.formulaLabel,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://harmony/chord-qualities',
            data: {'count': qualities.length, 'qualities': qualities},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://harmony/just-intonation/roles',
        name: 'Just Intonation Harmonic Roles Reference',
        description:
            'Reference table of all 12 HarmonicRole entries with pure rational p/q ratios, JI cents, and 12-TET offsets.',
        mimeType: 'application/json',
        reader: () async {
          final roles = HarmonicRole.values
              .map(
                (r) => {
                  'id': r.name,
                  'semitones': r.semitones,
                  'numerator': r.numerator,
                  'denominator': r.denominator,
                  'ratio': '${r.numerator}/${r.denominator}',
                  'ratioDecimal': r.ratio,
                  'justCents': r.justCents,
                  'tetOffsetCents': r.tetOffsetCents,
                  'symbol': r.symbol,
                  'labelEs': r.labelEs,
                  'description': r.description,
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://harmony/just-intonation/roles',
            data: {'count': roles.length, 'roles': roles},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://harmony/just-intonation/chord-types',
        name: 'Harmonic Tutor Chord Types Catalog',
        description:
            'Catalog of Just Intonation chord types supported by the Harmonic Tutor.',
        mimeType: 'application/json',
        reader: () async {
          final chordTypes = HarmonicChordType.values
              .map(
                (ct) => {
                  'id': ct.name,
                  'label': ct.label,
                  'roles': ct.roles.map((r) => r.name).toList(growable: false),
                },
              )
              .toList(growable: false);
          return McpResourceContent.json(
            uri: 'tunner://harmony/just-intonation/chord-types',
            data: {'count': chordTypes.length, 'chordTypes': chordTypes},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://harmony/tutor/session/current',
        name: 'Active Harmonic Tutor Session State',
        description:
            'Live state of the active Just Intonation Harmonic Tutor session, including root, chord type, drone state, and last analysis.',
        mimeType: 'application/json',
        reader: () async {
          return McpResourceContent.json(
            uri: 'tunner://harmony/tutor/session/current',
            data: handlers.serializeSession(),
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'conservatory_just_intonation_drill',
        description:
            'Guides a musician or singer to eliminate acoustic beating on a triad or dominant seventh chord in Just Intonation.',
        arguments: const [
          McpPromptArgument(
            name: 'rootNote',
            description:
                'Target root note and frequency (e.g., C4 = 261.63 Hz).',
            required: false,
          ),
          McpPromptArgument(
            name: 'chordType',
            description:
                'HarmonicChordType name (e.g., majorTriad, dominantSeventh).',
            required: false,
          ),
          McpPromptArgument(
            name: 'targetRole',
            description:
                'HarmonicRole to practice (e.g., majorThird, harmonicSeventh).',
            required: false,
          ),
        ],
        builder: (args) async {
          final rootNote = args['rootNote'] ?? 'C4 (261.63 Hz)';
          final chordType = args['chordType'] ?? 'majorTriad';
          final targetRole = args['targetRole'] ?? 'majorThird';
          return McpPromptResult(
            description:
                'Conservatory Just Intonation acoustic lock drill workflow.',
            messages: [
              McpPromptMessage.user(
                'Conduct a Just Intonation drill for root $rootNote, chordType "$chordType", focusing on role "$targetRole":\n'
                '1. Read resource "tunner://harmony/just-intonation/roles" to inspect the pure p/q ratio and 12-TET offset.\n'
                '2. Synthesize a reference drone (root + perfectFifth) using "tunner_synthesize_ji_reference_chord".\n'
                '3. Compute the exact JI target frequency with "tunner_calculate_ji_target_frequency".\n'
                '4. Evaluate each performed pitch iteratively with "tunner_analyze_just_intonation" until status == "pureConsonance" (|centsOffsetFromJi| <= 3.0) and beatFrequencyHz is minimized.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'polyphonic_voicing_audit',
        description:
            'Audits a polyphonic chord recording to diagnose per-voice intonation, salience balance, and bass inversion.',
        arguments: const [
          McpPromptArgument(
            name: 'wavPath',
            description: 'Workspace path to the polyphonic WAV recording.',
            required: false,
          ),
          McpPromptArgument(
            name: 'instrument',
            description:
                'Instrument context (e.g., piano, guitar, string quartet).',
            required: false,
          ),
        ],
        builder: (args) async {
          final wavPath = args['wavPath'] ?? '<workspace_wav_path>';
          final instrument = args['instrument'] ?? 'guitar/piano';
          return McpPromptResult(
            description:
                'Polyphonic chord voicing and intonation audit workflow.',
            messages: [
              McpPromptMessage.user(
                'Audit the polyphonic voicing in "$wavPath" for $instrument:\n'
                '1. Run "tunner_detect_polyphonic_voicing" with stateless=true to decompose simultaneous voices.\n'
                '2. Flag any voice with |centsDeviation| > 8.0 cents and report its harmonicRole and salience.\n'
                '3. Compare bassVoice against chord.rootNoteIndex to report whether the chord is in root position or an inversion (slash chord).\n'
                '4. Provide actionable tuning or fingering corrections per voice.',
              ),
            ],
          );
        },
      ),
    );
  }
}
