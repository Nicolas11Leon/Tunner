import 'dart:math' as math;
import 'dart:typed_data';

import '../../sheet_music/domain/score_tree.dart';
import 'instrument_dsp_utils.dart';

/// Harmonic inversion applied to a piano chord voicing.
enum PianoChordInversion {
  root('Root Position'),
  first('1st Inversion'),
  second('2nd Inversion');

  final String label;
  const PianoChordInversion(this.label);
}

/// Accompaniment pattern for Smart Piano comping and Grand Staff export.
enum PianoCompPattern {
  blockChord('Block Chords'),
  brokenArpeggio('Broken Arpeggio'),
  albertiBass('Alberti Bass'),
  waltzComping('Waltz Comping');

  final String label;
  const PianoCompPattern(this.label);
}

/// Resolved piano note with MIDI pitch, frequency, note name, and staff target.
class PianoResolvedNote {
  final int midiNote;
  final double frequencyHz;
  final String noteName;
  final int staff; // 1 = Treble, 2 = Bass

  const PianoResolvedNote({
    required this.midiNote,
    required this.frequencyHz,
    required this.noteName,
    required this.staff,
  });

  Map<String, dynamic> toJson() => {
        'midiNote': midiNote,
        'frequencyHz': frequencyHz,
        'noteName': noteName,
        'staff': staff,
      };
}

/// Pure Dart engine for GarageBand-style Smart Piano chord strips, inversions,
/// hammer-string PCM synthesis, and Grand Staff [MeasureEntity] generation.
class PianoStudioEngine {
  const PianoStudioEngine._();

  /// Semitone intervals from the root note for each supported piano chord.
  static const Map<String, List<int>> chordIntervals = {
    'C': [0, 4, 7],
    'Cm': [0, 3, 7],
    'C7': [0, 4, 7, 10],
    'Cmaj7': [0, 4, 7, 11],
    'D': [2, 6, 9],
    'Dm': [2, 5, 9],
    'D7': [2, 6, 9, 12],
    'E': [4, 8, 11],
    'Em': [4, 7, 11],
    'F': [5, 9, 12],
    'Fmaj7': [5, 9, 12, 16],
    'G': [7, 11, 14],
    'G7': [7, 11, 14, 17],
    'A': [9, 13, 16],
    'Am': [9, 12, 16],
    'Bb': [10, 14, 17],
    'B7': [11, 15, 18, 21],
    'Bdim': [11, 14, 17],
  };

  /// Resolves a chord into left-hand bass (`staff: 2`) and right-hand triad/7th
  /// (`staff: 1`) notes for [baseOctave] (`2..6`) and [inversion].
  static List<PianoResolvedNote> resolveChordNotes(
    String chordName, {
    int baseOctave = 4,
    PianoChordInversion inversion = PianoChordInversion.root,
  }) {
    RangeError.checkValueInInterval(baseOctave, 2, 6, 'baseOctave');
    final intervals = chordIntervals[chordName];
    if (intervals == null) {
      throw ArgumentError.value(
        chordName,
        'chordName',
        'Unknown piano chord. Supported: ${chordIntervals.keys.join(', ')}',
      );
    }

    final cBaseMidi = (baseOctave + 1) * 12; // C4 = 60 when baseOctave == 4
    final bassMidi = (baseOctave * 12) + (intervals.first % 12); // Octave below

    final rightHandMidis = intervals.map((i) => cBaseMidi + i).toList();
    final invSteps = inversion.index;
    for (int s = 0; s < invSteps && rightHandMidis.isNotEmpty; s++) {
      final lowest = rightHandMidis.removeAt(0);
      rightHandMidis.add(lowest + 12);
    }

    final resolved = <PianoResolvedNote>[
      PianoResolvedNote(
        midiNote: bassMidi,
        frequencyHz: InstrumentDspUtils.midiToFrequency(bassMidi),
        noteName: InstrumentDspUtils.midiToNoteName(bassMidi),
        staff: 2,
      ),
    ];

    for (final midi in rightHandMidis) {
      resolved.add(
        PianoResolvedNote(
          midiNote: midi,
          frequencyHz: InstrumentDspUtils.midiToFrequency(midi),
          noteName: InstrumentDspUtils.midiToNoteName(midi),
          staff: 1,
        ),
      );
    }
    return resolved;
  }

  /// Synthesizes a piano chord with hammer-strike transient and frequency-dependent
  /// harmonic damping into mono `Float32List` PCM (`[-1.0, 1.0]`).
  static Float32List synthesizeChordPcm({
    required String chordName,
    int baseOctave = 4,
    PianoChordInversion inversion = PianoChordInversion.root,
    int durationMs = 1400,
    int sampleRate = 44100,
    bool includeBassHand = true,
  }) {
    if (durationMs <= 0) {
      throw ArgumentError.value(durationMs, 'durationMs', 'Must be positive.');
    }
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'Must be positive.');
    }

    final allNotes = resolveChordNotes(
      chordName,
      baseOctave: baseOctave,
      inversion: inversion,
    );
    final notes = includeBassHand
        ? allNotes
        : allNotes.where((n) => n.staff == 1).toList();

    final totalSamples = (durationMs * sampleRate) ~/ 1000;
    final buffer = Float32List(totalSamples);
    if (notes.isEmpty || totalSamples == 0) return buffer;

    final attackSamples = math.max(1, (0.0025 * sampleRate).round());

    for (final note in notes) {
      final f0 = note.frequencyHz;
      final twoPiF0OverSr = 2.0 * math.pi * f0 / sampleRate;
      // Higher piano strings decay faster than bass strings.
      final decayRate = 1.8 + (f0 / 440.0) * 1.1;

      for (int s = 0; s < totalSamples; s++) {
        final t = s / sampleRate;
        final attackEnv = s < attackSamples ? s / attackSamples : 1.0;
        final env = attackEnv * math.exp(-decayRate * t);
        if (s >= attackSamples && env < 1e-4) break;

        final phase = twoPiF0OverSr * s;
        final sampleVal = 0.58 * math.sin(phase) +
            0.25 * math.sin(2.0 * phase) * math.exp(-1.8 * t) +
            0.12 * math.sin(3.0 * phase) * math.exp(-3.4 * t) +
            0.05 * math.sin(4.0 * phase) * math.exp(-5.0 * t);

        buffer[s] += sampleVal * env;
      }
    }

    InstrumentDspUtils.normalizePeak(buffer);
    return buffer;
  }

  /// Generates valid Grand Staff [MeasureEntity] objects for a piano progression.
  static List<MeasureEntity> progressionToMeasures({
    required List<String> chords,
    int baseOctave = 4,
    PianoChordInversion inversion = PianoChordInversion.root,
    PianoCompPattern pattern = PianoCompPattern.blockChord,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    if (chords.isEmpty) return const [];

    final totalTicks = timeSignature.totalTicks;
    final beatTicks = 16 ~/ timeSignature.denominator;
    final measures = <MeasureEntity>[];

    for (int mIdx = 0; mIdx < chords.length; mIdx++) {
      final resolved = resolveChordNotes(
        chords[mIdx],
        baseOctave: baseOctave,
        inversion: inversion,
      );
      final bassNote = resolved.firstWhere((n) => n.staff == 2);
      final rightNotes = resolved.where((n) => n.staff == 1).toList();
      final notes = <HierarchicalNote>[];

      switch (pattern) {
        case PianoCompPattern.blockChord:
          for (int tick = 0; tick < totalTicks; tick += beatTicks) {
            final dur = math.min(beatTicks, totalTicks - tick);
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: bassNote.noteName,
                voice: 1,
                staff: 2,
              ),
            );
            for (int v = 0; v < rightNotes.length; v++) {
              notes.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: dur,
                  noteName: rightNotes[v].noteName,
                  voice: v + 1,
                  staff: 1,
                ),
              );
            }
          }
          break;

        case PianoCompPattern.brokenArpeggio:
          final stepTicks = totalTicks >= 8 ? 2 : 1;
          notes.add(
            HierarchicalNote.note(
              startTick: 0,
              durationTicks: totalTicks,
              noteName: bassNote.noteName,
              voice: 1,
              staff: 2,
            ),
          );
          int step = 0;
          for (int tick = 0; tick < totalTicks; tick += stepTicks) {
            final dur = math.min(stepTicks, totalTicks - tick);
            final n = rightNotes[step % rightNotes.length];
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: n.noteName,
                voice: 1,
                staff: 1,
              ),
            );
            step++;
          }
          break;

        case PianoCompPattern.albertiBass:
          final stepTicks = totalTicks >= 8 ? 2 : 1;
          final low = rightNotes[0];
          final mid = rightNotes[math.min(1, rightNotes.length - 1)];
          final high = rightNotes[math.min(2, rightNotes.length - 1)];
          final albertiCycle = [low, high, mid, high];
          int step = 0;
          for (int tick = 0; tick < totalTicks; tick += stepTicks) {
            final dur = math.min(stepTicks, totalTicks - tick);
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: albertiCycle[step % albertiCycle.length].noteName,
                voice: 1,
                staff: 2,
              ),
            );
            step++;
          }
          for (int v = 0; v < rightNotes.length; v++) {
            notes.add(
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: totalTicks,
                noteName: rightNotes[v].noteName,
                voice: v + 1,
                staff: 1,
              ),
            );
          }
          break;

        case PianoCompPattern.waltzComping:
          // Beat 1: Bass on staff 2 (and rest on staff 1); remaining beats: chord on staff 1.
          final firstDur = math.min(beatTicks, totalTicks);
          notes.add(
            HierarchicalNote.note(
              startTick: 0,
              durationTicks: firstDur,
              noteName: bassNote.noteName,
              voice: 1,
              staff: 2,
            ),
          );
          notes.add(
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: firstDur,
              voice: 1,
              staff: 1,
            ),
          );
          for (int tick = firstDur; tick < totalTicks; tick += beatTicks) {
            final dur = math.min(beatTicks, totalTicks - tick);
            notes.add(
              HierarchicalNote.rest(
                startTick: tick,
                durationTicks: dur,
                voice: 1,
                staff: 2,
              ),
            );
            for (int v = 0; v < rightNotes.length; v++) {
              notes.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: dur,
                  noteName: rightNotes[v].noteName,
                  voice: v + 1,
                  staff: 1,
                ),
              );
            }
          }
          break;
      }

      measures.add(
        MeasureEntity(
          index: mIdx,
          timeSignature: timeSignature,
          notes: notes,
        ),
      );
    }

    return measures;
  }
}
