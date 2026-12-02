import 'dart:math' as math;
import 'dart:typed_data';

import '../../sheet_music/domain/score_tree.dart';

/// Supported guitar open-string tunings (MIDI notes from string 6 to string 1).
enum GuitarTuning {
  standard(
    label: 'Standard (E A D G B E)',
    openMidiNotes: [40, 45, 50, 55, 59, 64],
  ),
  dropD(
    label: 'Drop D (D A D G B E)',
    openMidiNotes: [38, 45, 50, 55, 59, 64],
  ),
  dadgad(
    label: 'DADGAD (D A D G A D)',
    openMidiNotes: [38, 45, 50, 55, 57, 62],
  ),
  openG(
    label: 'Open G (D G D G B D)',
    openMidiNotes: [38, 43, 50, 55, 59, 62],
  );

  final String label;
  final List<int> openMidiNotes;

  const GuitarTuning({
    required this.label,
    required this.openMidiNotes,
  });
}

/// Strumming and fingerpicking patterns available in the Guitar Studio.
enum GuitarStrumPattern {
  downStrum('Down Strum'),
  upStrum('Up Strum'),
  arpeggioPima('Arpeggio P-I-M-A'),
  folkBallad('Folk Ballad');

  final String label;
  const GuitarStrumPattern(this.label);
}

/// Immutable chord fingering from string 6 (low E) to string 1 (high E).
///
/// Fret values: `-1` = muted string, `0` = open string, `>= 1` = fret offset.
class GuitarChordVoicing {
  final String name;
  final List<int> frets;

  const GuitarChordVoicing({
    required this.name,
    required this.frets,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'frets': frets,
      };
}

/// Resolved acoustic pitch for a single guitar string under a tuning and capo.
class GuitarResolvedStringNote {
  final int stringNumber; // 6 (lowest) down to 1 (highest)
  final int fret;
  final int midiNote;
  final double frequencyHz;
  final String noteName;

  const GuitarResolvedStringNote({
    required this.stringNumber,
    required this.fret,
    required this.midiNote,
    required this.frequencyHz,
    required this.noteName,
  });

  Map<String, dynamic> toJson() => {
        'stringNumber': stringNumber,
        'fret': fret,
        'midiNote': midiNote,
        'frequencyHz': frequencyHz,
        'noteName': noteName,
      };
}

/// Pure Dart engine for GarageBand-style guitar chord strips, capo transposition,
/// progressive strum PCM synthesis, and hierarchical score generation.
class GuitarStudioEngine {
  const GuitarStudioEngine._();

  static const List<String> _solfegeNames = [
    'Do',
    'Do#',
    'Re',
    'Re#',
    'Mi',
    'Fa',
    'Fa#',
    'Sol',
    'Sol#',
    'La',
    'La#',
    'Si',
  ];

  /// Standard open and barre chord library (frets from string 6 to string 1).
  static const Map<String, GuitarChordVoicing> standardChords = {
    'C': GuitarChordVoicing(name: 'C', frets: [-1, 3, 2, 0, 1, 0]),
    'Cm': GuitarChordVoicing(name: 'Cm', frets: [-1, 3, 5, 5, 4, 3]),
    'C7': GuitarChordVoicing(name: 'C7', frets: [-1, 3, 2, 3, 1, 0]),
    'D': GuitarChordVoicing(name: 'D', frets: [-1, -1, 0, 2, 3, 2]),
    'Dm': GuitarChordVoicing(name: 'Dm', frets: [-1, -1, 0, 2, 3, 1]),
    'D7': GuitarChordVoicing(name: 'D7', frets: [-1, -1, 0, 2, 1, 2]),
    'E': GuitarChordVoicing(name: 'E', frets: [0, 2, 2, 1, 0, 0]),
    'Em': GuitarChordVoicing(name: 'Em', frets: [0, 2, 2, 0, 0, 0]),
    'F': GuitarChordVoicing(name: 'F', frets: [1, 3, 3, 2, 1, 1]),
    'G': GuitarChordVoicing(name: 'G', frets: [3, 2, 0, 0, 0, 3]),
    'G7': GuitarChordVoicing(name: 'G7', frets: [3, 2, 0, 0, 0, 1]),
    'A': GuitarChordVoicing(name: 'A', frets: [-1, 0, 2, 2, 2, 0]),
    'Am': GuitarChordVoicing(name: 'Am', frets: [-1, 0, 2, 2, 1, 0]),
    'B7': GuitarChordVoicing(name: 'B7', frets: [-1, 2, 1, 2, 0, 2]),
  };

  /// Converts a MIDI note number (e.g. 69 -> 440.0 Hz) to equal-temperament Hz.
  static double midiToFrequency(int midi) {
    return 440.0 * math.pow(2.0, (midi - 69) / 12.0);
  }

  /// Converts a MIDI note number to Spanish solfege notation used by [HierarchicalNote].
  ///
  /// Example: MIDI 60 -> `Do4`, MIDI 69 -> `La4`.
  static String midiToNoteName(int midi) {
    final pitchClass = ((midi % 12) + 12) % 12;
    final octave = (midi ~/ 12) - 1;
    return '${_solfegeNames[pitchClass]}$octave';
  }

  /// Resolves a chord name into sounding string pitches for [tuning] and [capo].
  ///
  /// Throws [ArgumentError] if [chordName] is unknown and [RangeError] if
  /// [capo] is outside `0..12`.
  static List<GuitarResolvedStringNote> resolveChordNotes(
    String chordName, {
    GuitarTuning tuning = GuitarTuning.standard,
    int capo = 0,
  }) {
    RangeError.checkValueInInterval(capo, 0, 12, 'capo');
    final voicing = standardChords[chordName];
    if (voicing == null) {
      throw ArgumentError.value(
        chordName,
        'chordName',
        'Unknown chord. Supported chords: ${standardChords.keys.join(', ')}',
      );
    }

    final resolved = <GuitarResolvedStringNote>[];
    for (int i = 0; i < 6; i++) {
      final fret = voicing.frets[i];
      if (fret < 0) continue; // Muted string
      final stringNumber = 6 - i;
      final midi = tuning.openMidiNotes[i] + fret + capo;
      resolved.add(
        GuitarResolvedStringNote(
          stringNumber: stringNumber,
          fret: fret,
          midiNote: midi,
          frequencyHz: midiToFrequency(midi),
          noteName: midiToNoteName(midi),
        ),
      );
    }
    return resolved;
  }

  /// Synthesizes a single plucked or strummed chord into mono PCM samples (`[-1.0, 1.0]`).
  ///
  /// Uses staggered string onset (`strumDelayMs`) and damped harmonic synthesis
  /// (fundamental + 2nd + 3rd + 4th partials with exponential string decay)
  /// without external audio dependencies.
  static Float32List synthesizeStrumPcm({
    required String chordName,
    GuitarTuning tuning = GuitarTuning.standard,
    int capo = 0,
    double strumDelayMs = 18.0,
    int durationMs = 1500,
    int sampleRate = 44100,
    bool upstroke = false,
  }) {
    if (durationMs <= 0) {
      throw ArgumentError.value(durationMs, 'durationMs', 'Must be positive.');
    }
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'Must be positive.');
    }

    final notes = resolveChordNotes(chordName, tuning: tuning, capo: capo);
    final orderedNotes = upstroke ? notes.reversed.toList() : notes;
    final totalSamples = (durationMs * sampleRate) ~/ 1000;
    final buffer = Float32List(totalSamples);
    if (orderedNotes.isEmpty || totalSamples == 0) return buffer;

    final delaySamplesPerString =
        ((math.max(0.0, strumDelayMs) * sampleRate) / 1000.0).round();

    for (int nIdx = 0; nIdx < orderedNotes.length; nIdx++) {
      final note = orderedNotes[nIdx];
      final onsetSample = nIdx * delaySamplesPerString;
      if (onsetSample >= totalSamples) break;

      final f0 = note.frequencyHz;
      final twoPiF0OverSr = 2.0 * math.pi * f0 / sampleRate;
      // Lower strings sustain slightly longer than treble strings.
      final decayRate = 2.6 + (6 - note.stringNumber) * 0.35;
      final attackSamples = math.max(1, (0.004 * sampleRate).round());

      for (int s = onsetSample; s < totalSamples; s++) {
        final localSample = s - onsetSample;
        final t = localSample / sampleRate;
        final attackEnv =
            localSample < attackSamples ? localSample / attackSamples : 1.0;
        final env = attackEnv * math.exp(-decayRate * t);
        if (localSample >= attackSamples && env < 1e-4) break;

        final phase = twoPiF0OverSr * localSample;
        // Plucked-string harmonic spectrum (fundamental + damped overtones).
        final sampleVal = 0.62 * math.sin(phase) +
            0.24 * math.sin(2.0 * phase) * math.exp(-1.5 * t) +
            0.10 * math.sin(3.0 * phase) * math.exp(-3.0 * t) +
            0.04 * math.sin(4.0 * phase) * math.exp(-4.5 * t);

        buffer[s] += sampleVal * env;
      }
    }

    // Soft-normalize peak to 0.90 to avoid clipping while preserving dynamics.
    double maxAbs = 0.0;
    for (int i = 0; i < totalSamples; i++) {
      final v = buffer[i].abs();
      if (v > maxAbs) maxAbs = v;
    }
    if (maxAbs > 1e-9) {
      final gain = 0.90 / maxAbs;
      for (int i = 0; i < totalSamples; i++) {
        buffer[i] = (buffer[i] * gain).clamp(-1.0, 1.0);
      }
    }

    return buffer;
  }

  /// Encodes mono `Float32List` PCM samples into a standard 16-bit PCM WAV byte buffer.
  static Uint8List encodePcmToWavBytes(
    Float32List pcm, {
    int sampleRate = 44100,
  }) {
    final dataByteCount = pcm.length * 2;
    final totalBytes = 44 + dataByteCount;
    final bytes = ByteData(totalBytes);

    // RIFF header
    bytes.setUint8(0, 0x52); // 'R'
    bytes.setUint8(1, 0x49); // 'I'
    bytes.setUint8(2, 0x46); // 'F'
    bytes.setUint8(3, 0x46); // 'F'
    bytes.setUint32(4, 36 + dataByteCount, Endian.little);
    bytes.setUint8(8, 0x57); // 'W'
    bytes.setUint8(9, 0x41); // 'A'
    bytes.setUint8(10, 0x56); // 'V'
    bytes.setUint8(11, 0x45); // 'E'

    // fmt chunk
    bytes.setUint8(12, 0x66); // 'f'
    bytes.setUint8(13, 0x6D); // 'm'
    bytes.setUint8(14, 0x74); // 't'
    bytes.setUint8(15, 0x20); // ' '
    bytes.setUint32(16, 16, Endian.little); // PCM subchunk size
    bytes.setUint16(20, 1, Endian.little); // AudioFormat = 1 (PCM)
    bytes.setUint16(22, 1, Endian.little); // NumChannels = 1 (mono)
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
    bytes.setUint16(32, 2, Endian.little); // BlockAlign
    bytes.setUint16(34, 16, Endian.little); // BitsPerSample

    // data chunk
    bytes.setUint8(36, 0x64); // 'd'
    bytes.setUint8(37, 0x61); // 'a'
    bytes.setUint8(38, 0x74); // 't'
    bytes.setUint8(39, 0x61); // 'a'
    bytes.setUint32(40, dataByteCount, Endian.little);

    for (int i = 0; i < pcm.length; i++) {
      final clamped = pcm[i].clamp(-1.0, 1.0);
      final int16 = (clamped * 32767.0).round().clamp(-32768, 32767);
      bytes.setInt16(44 + i * 2, int16, Endian.little);
    }

    return bytes.buffer.asUint8List();
  }

  /// Converts a chord progression into valid [MeasureEntity] objects ready for Tunner's ScoreViewer.
  ///
  /// Every generated measure satisfies [MeasureEntity.isValidMeasure].
  static List<MeasureEntity> progressionToMeasures({
    required List<String> chords,
    GuitarTuning tuning = GuitarTuning.standard,
    int capo = 0,
    GuitarStrumPattern pattern = GuitarStrumPattern.downStrum,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    if (chords.isEmpty) return const [];

    final totalTicks = timeSignature.totalTicks;
    final beatTicks = 16 ~/ timeSignature.denominator;
    final measures = <MeasureEntity>[];

    for (int mIdx = 0; mIdx < chords.length; mIdx++) {
      final resolved = resolveChordNotes(
        chords[mIdx],
        tuning: tuning,
        capo: capo,
      );
      final notes = <HierarchicalNote>[];

      switch (pattern) {
        case GuitarStrumPattern.downStrum:
        case GuitarStrumPattern.upStrum:
          final ordered = pattern == GuitarStrumPattern.upStrum
              ? resolved.reversed.toList()
              : resolved;
          for (int tick = 0; tick < totalTicks; tick += beatTicks) {
            final dur = math.min(beatTicks, totalTicks - tick);
            for (int v = 0; v < ordered.length; v++) {
              notes.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: dur,
                  noteName: ordered[v].noteName,
                  voice: v + 1,
                  staff: 1,
                ),
              );
            }
          }
          break;

        case GuitarStrumPattern.arpeggioPima:
          // P-I-M-A-M-I-P-I style cycle across eighth-note (2-tick) subdivisions.
          final stepTicks = totalTicks >= 8 ? 2 : 1;
          final bass = resolved.first;
          final treble = resolved.length > 3
              ? resolved.sublist(resolved.length - 3)
              : resolved;
          final pimaCycle = <GuitarResolvedStringNote>[
            bass,
            treble[0],
            treble[math.min(1, treble.length - 1)],
            treble[math.min(2, treble.length - 1)],
            treble[math.min(1, treble.length - 1)],
            treble[0],
          ];
          int step = 0;
          for (int tick = 0; tick < totalTicks; tick += stepTicks) {
            final dur = math.min(stepTicks, totalTicks - tick);
            final picked = pimaCycle[step % pimaCycle.length];
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: picked.noteName,
                voice: 1,
                staff: 1,
              ),
            );
            step++;
          }
          break;

        case GuitarStrumPattern.folkBallad:
          // Subdivide measure into beat-1 quarter + remaining eighth-note strums.
          final firstDur = math.min(beatTicks, totalTicks);
          for (int v = 0; v < resolved.length; v++) {
            notes.add(
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: firstDur,
                noteName: resolved[v].noteName,
                voice: v + 1,
                staff: 1,
              ),
            );
          }
          int tick = firstDur;
          bool up = false;
          while (tick < totalTicks) {
            final dur = math.min(2, totalTicks - tick);
            final strumOrder = up ? resolved.reversed.toList() : resolved;
            for (int v = 0; v < strumOrder.length; v++) {
              notes.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: dur,
                  noteName: strumOrder[v].noteName,
                  voice: v + 1,
                  staff: 1,
                ),
              );
            }
            tick += dur;
            up = !up;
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
