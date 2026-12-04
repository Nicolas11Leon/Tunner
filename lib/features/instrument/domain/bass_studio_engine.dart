import 'dart:math' as math;
import 'dart:typed_data';

import '../../sheet_music/domain/score_tree.dart';
import 'instrument_dsp_utils.dart';

/// Supported electric/acoustic bass tunings (MIDI notes from lowest to highest string).
enum BassTuning {
  standard4(
    label: '4-String Standard (E A D G)',
    openMidiNotes: [28, 33, 38, 43],
  ),
  dropD4(label: '4-String Drop D (D A D G)', openMidiNotes: [26, 33, 38, 43]),
  fiveString(
    label: '5-String Standard (B E A D G)',
    openMidiNotes: [23, 28, 33, 38, 43],
  );

  final String label;
  final List<int> openMidiNotes;

  const BassTuning({required this.label, required this.openMidiNotes});
}

/// Bass groove articulation patterns for Smart Bass and score export.
enum BassGroovePattern {
  rootEighths('Root Eighth Drive'),
  octaveBounce('Octave Disco Bounce'),
  walkingQuarter('Walking Quarter'),
  funkSyncopated('Funk Syncopated');

  final String label;
  const BassGroovePattern(this.label);
}

/// Resolved bass note for a chord root, fifth, or octave.
class BassResolvedNote {
  final String role; // 'root', 'fifth', 'octave', 'third'
  final int midiNote;
  final double frequencyHz;
  final String noteName;

  const BassResolvedNote({
    required this.role,
    required this.midiNote,
    required this.frequencyHz,
    required this.noteName,
  });

  Map<String, dynamic> toJson() => {
    'role': role,
    'midiNote': midiNote,
    'frequencyHz': frequencyHz,
    'noteName': noteName,
  };
}

/// Pure Dart engine for GarageBand-style Smart Bass strips, tuning resolution,
/// warm fingerstyle PCM synthesis, and bass-clef [MeasureEntity] generation.
class BassStudioEngine {
  const BassStudioEngine._();

  /// Pitch class offsets (0..11 from C) for standard chord roots.
  static const Map<String, int> rootPitchClasses = {
    'C': 0,
    'Cm': 0,
    'C#': 1,
    'D': 2,
    'Dm': 2,
    'Eb': 3,
    'E': 4,
    'Em': 4,
    'F': 5,
    'Fm': 5,
    'F#': 6,
    'G': 7,
    'Gm': 7,
    'Ab': 8,
    'A': 9,
    'Am': 9,
    'Bb': 10,
    'B': 11,
    'Bm': 11,
  };

  /// Resolves root, third, fifth, and octave bass pitches within [tuning]'s lowest octave.
  static List<BassResolvedNote> resolveChordBassNotes(
    String chordName, {
    BassTuning tuning = BassTuning.standard4,
  }) {
    int? pc = rootPitchClasses[chordName];
    if (pc == null) {
      final match = RegExp(r'^([A-G][#b]?)(.*)$').firstMatch(chordName.trim());
      if (match != null) {
        pc = rootPitchClasses[match.group(1)];
      }
    }
    if (pc == null) {
      throw ArgumentError.value(
        chordName,
        'chordName',
        'Unknown bass chord root. Supported: ${rootPitchClasses.keys.join(', ')}',
      );
    }

    final lowestOpen = tuning.openMidiNotes.first;
    // Place root in the lowest playable octave >= lowestOpen (supports B0 = 23).
    int rootMidi = 12 + pc; // C0 = 12, B0 = 23
    while (rootMidi < lowestOpen) {
      rootMidi += 12;
    }

    final isMinor = chordName.contains('m') && !chordName.contains('maj');
    final thirdMidi = rootMidi + (isMinor ? 3 : 4);
    final fifthMidi = rootMidi + 7;
    final octaveMidi = rootMidi + 12;

    return [
      _build('root', rootMidi),
      _build('third', thirdMidi),
      _build('fifth', fifthMidi),
      _build('octave', octaveMidi),
    ];
  }

  static BassResolvedNote _build(String role, int midi) {
    return BassResolvedNote(
      role: role,
      midiNote: midi,
      frequencyHz: InstrumentDspUtils.midiToFrequency(midi),
      noteName: InstrumentDspUtils.midiToNoteName(midi),
    );
  }

  /// Synthesizes a single bass note or root-fifth-octave groove snippet into mono PCM.
  static Float32List synthesizeGroovePcm({
    required String chordName,
    BassTuning tuning = BassTuning.standard4,
    BassGroovePattern pattern = BassGroovePattern.rootEighths,
    int durationMs = 1200,
    int sampleRate = 44100,
  }) {
    if (durationMs <= 0) {
      throw ArgumentError.value(durationMs, 'durationMs', 'Must be positive.');
    }
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'Must be positive.');
    }

    final palette = resolveChordBassNotes(chordName, tuning: tuning);
    final root = palette[0];
    final third = palette[1];
    final fifth = palette[2];
    final octave = palette[3];

    final sequence = switch (pattern) {
      BassGroovePattern.rootEighths => [root, root, root, root],
      BassGroovePattern.octaveBounce => [root, octave, root, octave],
      BassGroovePattern.walkingQuarter => [root, third, fifth, octave],
      BassGroovePattern.funkSyncopated => [root, root, fifth, octave],
    };

    final totalSamples = (durationMs * sampleRate) ~/ 1000;
    final buffer = Float32List(totalSamples);
    if (totalSamples == 0) return buffer;

    final stepSamples = math.max(1, totalSamples ~/ sequence.length);
    final attackSamples = math.max(1, (0.005 * sampleRate).round());

    for (int i = 0; i < sequence.length; i++) {
      final start = i * stepSamples;
      final end = (i == sequence.length - 1)
          ? totalSamples
          : start + stepSamples;
      final f0 = sequence[i].frequencyHz;
      final twoPiF0OverSr = 2.0 * math.pi * f0 / sampleRate;

      for (int s = start; s < end; s++) {
        final local = s - start;
        final t = local / sampleRate;
        final attackEnv = local < attackSamples ? local / attackSamples : 1.0;
        final env = attackEnv * math.exp(-3.8 * t);
        if (local >= attackSamples && env < 1e-4) break;

        final phase = twoPiF0OverSr * local;
        // Warm electric bass spectrum: strong fundamental + 2nd & 3rd harmonics.
        final val =
            0.72 * math.sin(phase) +
            0.22 * math.sin(2.0 * phase) * math.exp(-2.0 * t) +
            0.06 * math.sin(3.0 * phase) * math.exp(-4.0 * t);
        buffer[s] += val * env;
      }
    }

    InstrumentDspUtils.normalizePeak(buffer);
    return buffer;
  }

  /// Converts a chord progression into valid bass-clef (`staff: 2`) [MeasureEntity] objects.
  static List<MeasureEntity> progressionToMeasures({
    required List<String> chords,
    BassTuning tuning = BassTuning.standard4,
    BassGroovePattern pattern = BassGroovePattern.rootEighths,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    if (chords.isEmpty) return const [];

    final totalTicks = timeSignature.totalTicks;
    final beatTicks = 16 ~/ timeSignature.denominator;
    final measures = <MeasureEntity>[];

    for (int mIdx = 0; mIdx < chords.length; mIdx++) {
      final palette = resolveChordBassNotes(chords[mIdx], tuning: tuning);
      final root = palette[0];
      final third = palette[1];
      final fifth = palette[2];
      final octave = palette[3];
      final notes = <HierarchicalNote>[];

      switch (pattern) {
        case BassGroovePattern.rootEighths:
          final step = totalTicks >= 8 ? 2 : 1;
          for (int tick = 0; tick < totalTicks; tick += step) {
            final dur = math.min(step, totalTicks - tick);
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: root.noteName,
                voice: 1,
                staff: 2,
              ),
            );
          }
          break;

        case BassGroovePattern.octaveBounce:
          final step = totalTicks >= 8 ? 2 : 1;
          int idx = 0;
          for (int tick = 0; tick < totalTicks; tick += step) {
            final dur = math.min(step, totalTicks - tick);
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: (idx % 2 == 0 ? root : octave).noteName,
                voice: 1,
                staff: 2,
              ),
            );
            idx++;
          }
          break;

        case BassGroovePattern.walkingQuarter:
          final walk = [root, third, fifth, octave];
          int idx = 0;
          for (int tick = 0; tick < totalTicks; tick += beatTicks) {
            final dur = math.min(beatTicks, totalTicks - tick);
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: walk[idx % walk.length].noteName,
                voice: 1,
                staff: 2,
              ),
            );
            idx++;
          }
          break;

        case BassGroovePattern.funkSyncopated:
          final step = totalTicks >= 8 ? 2 : 1;
          final funkCycle = [
            root,
            root,
            fifth,
            octave,
            root,
            fifth,
            octave,
            fifth,
          ];
          int idx = 0;
          for (int tick = 0; tick < totalTicks; tick += step) {
            final dur = math.min(step, totalTicks - tick);
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: funkCycle[idx % funkCycle.length].noteName,
                voice: 1,
                staff: 2,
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
