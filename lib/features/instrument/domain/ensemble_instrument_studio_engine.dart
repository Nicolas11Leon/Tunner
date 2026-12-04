import 'dart:math' as math;
import 'dart:typed_data';

import '../../sheet_music/domain/score_tree.dart';
import 'instrument_dsp_utils.dart';
import 'piano_studio_engine.dart';

/// Six additional GarageBand-style simulable instruments complementing Guitar,
/// Piano, Bass, and Drums for a total of 10 interactive studios.
enum SimulableStudioInstrument {
  strings('strings', 'Smart Strings', 'Violin / Viola / Cello / Bass'),
  brass('brass', 'Brass Section', 'Trumpet / Horn / Trombone / Tuba'),
  woodwinds('woodwinds', 'Woodwind Solo', 'Flute / Clarinet / Alto Sax'),
  synthPad('synth_pad', 'Analog Synth Pad', 'Poly Lead / Warm Pad'),
  worldPlucked('world_plucked', 'World Plucked', 'Ukulele / Charango / Koto'),
  latinPercussion(
    'latin_percussion',
    'Latin Percussion',
    'Congas / Bongos / Timbales / Cajon',
  );

  final String id;
  final String label;
  final String subtitle;

  const SimulableStudioInstrument(this.id, this.label, this.subtitle);
}

/// Shared articulation modes across the 6 ensemble & solo studios.
enum EnsembleArticulation {
  sustained('Sustained / Legato'),
  staccato('Staccato / Pizzicato'),
  arpeggio('Rhythmic Arpeggio');

  final String label;
  const EnsembleArticulation(this.label);
}

/// Acoustic synthesis & notation profile for a [SimulableStudioInstrument].
class EnsembleStudioProfile {
  final SimulableStudioInstrument instrument;
  final double attackSec;
  final double decayRate;
  final double vibratoHz;
  final double vibratoDepth;
  final List<double> harmonicWeights;
  final int defaultOctave;
  final bool dualStaff;
  final bool isPercussiveModal;

  const EnsembleStudioProfile({
    required this.instrument,
    required this.attackSec,
    required this.decayRate,
    required this.vibratoHz,
    required this.vibratoDepth,
    required this.harmonicWeights,
    required this.defaultOctave,
    required this.dualStaff,
    this.isPercussiveModal = false,
  });
}

/// Unified Pure Dart engine powering 6 additional simulable instruments
/// (`strings`, `brass`, `woodwinds`, `synth_pad`, `world_plucked`,
/// `latin_percussion`) with deterministic DSP synthesis and [MeasureEntity] export.
class EnsembleInstrumentStudioEngine {
  const EnsembleInstrumentStudioEngine._();

  static const Map<SimulableStudioInstrument, EnsembleStudioProfile> profiles =
      {
        SimulableStudioInstrument.strings: EnsembleStudioProfile(
          instrument: SimulableStudioInstrument.strings,
          attackSec: 0.065,
          decayRate: 0.9,
          vibratoHz: 5.2,
          vibratoDepth: 0.006,
          harmonicWeights: [0.55, 0.25, 0.13, 0.07],
          defaultOctave: 4,
          dualStaff: true,
        ),
        SimulableStudioInstrument.brass: EnsembleStudioProfile(
          instrument: SimulableStudioInstrument.brass,
          attackSec: 0.025,
          decayRate: 1.2,
          vibratoHz: 4.0,
          vibratoDepth: 0.003,
          harmonicWeights: [0.46, 0.28, 0.16, 0.10],
          defaultOctave: 4,
          dualStaff: true,
        ),
        SimulableStudioInstrument.woodwinds: EnsembleStudioProfile(
          instrument: SimulableStudioInstrument.woodwinds,
          attackSec: 0.032,
          decayRate: 1.1,
          vibratoHz: 4.8,
          vibratoDepth: 0.005,
          harmonicWeights: [0.66, 0.10, 0.19, 0.05],
          defaultOctave: 5,
          dualStaff: false,
        ),
        SimulableStudioInstrument.synthPad: EnsembleStudioProfile(
          instrument: SimulableStudioInstrument.synthPad,
          attackSec: 0.080,
          decayRate: 0.7,
          vibratoHz: 2.5,
          vibratoDepth: 0.008,
          harmonicWeights: [0.48, 0.24, 0.16, 0.12],
          defaultOctave: 4,
          dualStaff: true,
        ),
        SimulableStudioInstrument.worldPlucked: EnsembleStudioProfile(
          instrument: SimulableStudioInstrument.worldPlucked,
          attackSec: 0.003,
          decayRate: 3.4,
          vibratoHz: 0.0,
          vibratoDepth: 0.0,
          harmonicWeights: [0.60, 0.24, 0.11, 0.05],
          defaultOctave: 5,
          dualStaff: false,
        ),
        SimulableStudioInstrument.latinPercussion: EnsembleStudioProfile(
          instrument: SimulableStudioInstrument.latinPercussion,
          attackSec: 0.002,
          decayRate: 11.5,
          vibratoHz: 0.0,
          vibratoDepth: 0.0,
          harmonicWeights: [0.70, 0.20, 0.10, 0.0],
          defaultOctave: 3,
          dualStaff: false,
          isPercussiveModal: true,
        ),
      };

  /// Synthesizes a chord or percussive hit for [instrument] into mono `Float32List` PCM.
  static Float32List synthesizePcm({
    required SimulableStudioInstrument instrument,
    String chordName = 'C',
    EnsembleArticulation articulation = EnsembleArticulation.sustained,
    int durationMs = 900,
    int sampleRate = 44100,
  }) {
    if (durationMs <= 0) {
      throw ArgumentError.value(durationMs, 'durationMs', 'Must be positive.');
    }
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'Must be positive.');
    }

    final profile = profiles[instrument]!;
    final totalSamples = (durationMs * sampleRate) ~/ 1000;
    final buffer = Float32List(totalSamples);
    if (totalSamples == 0) return buffer;

    if (profile.isPercussiveModal) {
      return _synthesizeLatinPercussion(
        chordName: chordName,
        totalSamples: totalSamples,
        sampleRate: sampleRate,
      );
    }

    final notes = PianoStudioEngine.resolveChordNotes(
      chordName,
      baseOctave: profile.defaultOctave,
    );
    final activeNotes = profile.dualStaff
        ? notes
        : notes.where((n) => n.staff == 1).toList();

    final effectiveDecay = articulation == EnsembleArticulation.staccato
        ? profile.decayRate * 3.5
        : profile.decayRate;
    final attackSamples = math.max(1, (profile.attackSec * sampleRate).round());
    final staggerSamples = articulation == EnsembleArticulation.arpeggio
        ? math.max(1, (0.045 * sampleRate).round())
        : 0;

    for (int nIdx = 0; nIdx < activeNotes.length; nIdx++) {
      final f0 = activeNotes[nIdx].frequencyHz;
      final onset = nIdx * staggerSamples;
      if (onset >= totalSamples) break;

      for (int s = onset; s < totalSamples; s++) {
        final local = s - onset;
        final t = local / sampleRate;
        final attackEnv = local < attackSamples ? local / attackSamples : 1.0;
        final env = attackEnv * math.exp(-effectiveDecay * t);
        if (local >= attackSamples && env < 1e-4) break;

        final vib = profile.vibratoDepth > 0
            ? 1.0 +
                  profile.vibratoDepth *
                      math.sin(2.0 * math.pi * profile.vibratoHz * t)
            : 1.0;
        final phase = 2.0 * math.pi * f0 * vib * t;

        double sampleVal = 0.0;
        for (int h = 0; h < profile.harmonicWeights.length; h++) {
          final weight = profile.harmonicWeights[h];
          if (weight <= 0.0) continue;
          sampleVal +=
              weight * math.sin((h + 1) * phase) * math.exp(-0.5 * h * t);
        }
        buffer[s] += sampleVal * env;
      }
    }

    InstrumentDspUtils.normalizePeak(buffer);
    return buffer;
  }

  static Float32List _synthesizeLatinPercussion({
    required String chordName,
    required int totalSamples,
    required int sampleRate,
  }) {
    final buffer = Float32List(totalSamples);
    // Map chord root hash to Conga/Bongo/Timbale/Clave modal frequencies.
    final baseFreq = 160.0 + (chordName.codeUnitAt(0) % 7) * 35.0;
    final rng = math.Random(chordName.hashCode);

    for (int s = 0; s < totalSamples; s++) {
      final t = s / sampleRate;
      final pitchSweep = baseFreq + 90.0 * math.exp(-26.0 * t);
      final membrane =
          math.sin(2.0 * math.pi * pitchSweep * t) * math.exp(-10.0 * t);
      final slapNoise = (rng.nextDouble() * 2.0 - 1.0) * math.exp(-32.0 * t);
      buffer[s] = 0.72 * membrane + 0.28 * slapNoise;
    }

    InstrumentDspUtils.normalizePeak(buffer);
    return buffer;
  }

  /// Converts a chord progression into valid [MeasureEntity] objects for [instrument].
  static List<MeasureEntity> progressionToMeasures({
    required SimulableStudioInstrument instrument,
    required List<String> chords,
    EnsembleArticulation articulation = EnsembleArticulation.sustained,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    if (chords.isEmpty) return const [];

    final profile = profiles[instrument]!;
    final totalTicks = timeSignature.totalTicks;
    final beatTicks = 16 ~/ timeSignature.denominator;
    final measures = <MeasureEntity>[];

    for (int mIdx = 0; mIdx < chords.length; mIdx++) {
      final notes = <HierarchicalNote>[];
      final resolved = PianoStudioEngine.resolveChordNotes(
        chords[mIdx],
        baseOctave: profile.defaultOctave,
      );
      final activeNotes = profile.dualStaff
          ? resolved
          : resolved.where((n) => n.staff == 1).toList();

      switch (articulation) {
        case EnsembleArticulation.sustained:
          for (int v = 0; v < activeNotes.length; v++) {
            notes.add(
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: totalTicks,
                noteName: activeNotes[v].noteName,
                voice: v + 1,
                staff: activeNotes[v].staff,
              ),
            );
          }
          break;

        case EnsembleArticulation.staccato:
          for (int tick = 0; tick < totalTicks; tick += beatTicks) {
            final dur = math.min(beatTicks, totalTicks - tick);
            for (int v = 0; v < activeNotes.length; v++) {
              notes.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: dur,
                  noteName: activeNotes[v].noteName,
                  voice: v + 1,
                  staff: activeNotes[v].staff,
                ),
              );
            }
          }
          break;

        case EnsembleArticulation.arpeggio:
          final step = totalTicks >= 8 ? 2 : 1;
          int idx = 0;
          for (int tick = 0; tick < totalTicks; tick += step) {
            final dur = math.min(step, totalTicks - tick);
            final picked = activeNotes[idx % activeNotes.length];
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: picked.noteName,
                voice: 1,
                staff: picked.staff,
              ),
            );
            idx++;
          }
          break;
      }

      measures.add(
        MeasureEntity(index: mIdx, timeSignature: timeSignature, notes: notes),
      );
    }

    return measures;
  }
}
