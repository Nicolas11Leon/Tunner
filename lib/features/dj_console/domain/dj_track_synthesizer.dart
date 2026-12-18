import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart';
import 'package:tunner/core/music_domain/instrument_part_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../universal_importer/domain/canonical_midi_exporter.dart';

/// Synthesizes polyphonic [SongPackage] and [InstrumentPartEntity] tracks for the DJ console.
class DjTrackSynthesizer {
  final int sampleRate;
  final double Function(double) _softLimit;

  const DjTrackSynthesizer({
    required this.sampleRate,
    required double Function(double) softLimit,
  }) : _softLimit = softLimit;

  Float32List synthesizeInstrumentPartTrack(
    SongPackage song,
    InstrumentPartEntity part, {
    required String deckId,
    int durationMs = 16000,
    bool includeBeatGroove = true,
  }) {
    final numSamples = (sampleRate * (durationMs / 1000.0)).round();
    final buffer = Float32List(numSamples);
    final double bpm = song.defaultBpm.toDouble().clamp(40.0, 240.0);
    final double secondsPerBeat = 60.0 / bpm;
    final int beatIntervalSamples = (sampleRate * secondsPerBeat).round().clamp(
      100,
      sampleRate * 10,
    );
    final int sixteenthInterval = (beatIntervalSamples / 4).round().clamp(
      10,
      sampleRate,
    );

    final concertPackage = SongPackage(
      id: '${song.id}_${part.partId}',
      title: part.score.title,
      composer: song.composer,
      genre: song.genre,
      difficulty: song.difficulty,
      defaultBpm: song.defaultBpm,
      score: part.score,
      tracks: song.tracks,
    );
    final rawNotes = _extractSongMelodyNotes(concertPackage);
    final double transposeFactor = part.transpositionSemitones == 0
        ? 1.0
        : math.pow(2.0, part.transpositionSemitones / 12.0).toDouble();

    final notes = rawNotes
        .map(
          (n) => (
            startBeat: n.startBeat,
            durationBeats: n.durationBeats,
            frequencyHz: n.frequencyHz * transposeFactor,
          ),
        )
        .toList(growable: false);

    final double phraseDurationBeats = notes.isNotEmpty
        ? notes.map((n) => n.startBeat + n.durationBeats).reduce(math.max)
        : 16.0;
    final double loopBeats = math.max(phraseDurationBeats, 8.0);
    final isWaltz = song.initialTimeSignature.numerator == 3;

    for (int i = 0; i < numSamples; i++) {
      final double t = i / sampleRate;
      final double currentBeat = t / secondsPerBeat;
      final double loopBeat = currentBeat % loopBeats;

      double voiceSignal = 0.0;
      for (final note in notes) {
        if (loopBeat >= note.startBeat &&
            loopBeat < (note.startBeat + note.durationBeats)) {
          final double noteAgeSeconds =
              (loopBeat - note.startBeat) * secondsPerBeat;
          final double noteDurationSeconds =
              note.durationBeats * secondsPerBeat;
          const double attackSeconds = 0.008;
          final double env = noteAgeSeconds < attackSeconds
              ? (noteAgeSeconds / attackSeconds)
              : math.exp(
                  -(noteAgeSeconds - attackSeconds) /
                      math.max(0.05, noteDurationSeconds * 0.85),
                );

          final double f0 = note.frequencyHz;
          final double wave = switch (part.role) {
            EnsembleVoiceRole.bassLine =>
              0.72 * math.sin(2.0 * math.pi * f0 * noteAgeSeconds) +
                  0.22 * math.sin(4.0 * math.pi * f0 * noteAgeSeconds) +
                  0.06 * math.sin(6.0 * math.pi * f0 * noteAgeSeconds),
            EnsembleVoiceRole.sopranoLead =>
              0.58 * math.sin(2.0 * math.pi * f0 * noteAgeSeconds) +
                  0.24 * math.sin(4.0 * math.pi * f0 * noteAgeSeconds) +
                  0.12 * math.sin(6.0 * math.pi * f0 * noteAgeSeconds) +
                  0.06 * math.sin(8.0 * math.pi * f0 * noteAgeSeconds),
            _ =>
              0.65 * math.sin(2.0 * math.pi * f0 * noteAgeSeconds) +
                  0.22 * math.sin(4.0 * math.pi * f0 * noteAgeSeconds) +
                  0.09 * math.sin(6.0 * math.pi * f0 * noteAgeSeconds) +
                  0.04 * math.sin(8.0 * math.pi * f0 * noteAgeSeconds),
          };
          voiceSignal += wave * env * 0.55;
        }
      }

      double groove = 0.0;
      if (includeBeatGroove) {
        final int beatPos = i % beatIntervalSamples;
        final int beatIdx = (i ~/ beatIntervalSamples) % (isWaltz ? 3 : 4);
        if (beatIdx == 0 || (!isWaltz && beatIdx == 2)) {
          final kickEnv = math.exp(-beatPos / (sampleRate * 0.065));
          final kickFreq =
              (deckId == 'A' ? 55.0 : 65.4) +
              120.0 * math.exp(-beatPos / (sampleRate * 0.02));
          groove +=
              math.sin(2.0 * math.pi * kickFreq * (beatPos / sampleRate)) *
              kickEnv *
              0.30;
        }
        final int sixteenthPos = i % sixteenthInterval;
        final hatEnv = math.exp(-sixteenthPos / (sampleRate * 0.018));
        final hatNoise =
            (((i * 1664525 + 1013904223) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 -
            1.0;
        groove += hatNoise * hatEnv * 0.10;
      }

      buffer[i] = _softLimit(voiceSignal + groove);
    }

    return buffer;
  }

  static int resolveFullSongDurationMs(
    SongPackage song, {
    int fallbackMs = 16000,
  }) {
    if (song.score.measures.isEmpty) return fallbackMs;
    final double bpm = song.defaultBpm.toDouble().clamp(40.0, 240.0);
    final double totalBeats = song.score.measures.fold<double>(
      0.0,
      (sum, m) =>
          sum + (m.timeSignature.numerator * (4.0 / m.timeSignature.denominator)),
    );
    if (totalBeats <= 0) return fallbackMs;
    return (totalBeats * 60000.0 / bpm).round().clamp(1000, 600000);
  }

  Float32List synthesizeSongPackageTrack(
    SongPackage song, {
    required String deckId,
    int? durationMs,
  }) {
    final int effectiveDurationMs =
        durationMs ?? resolveFullSongDurationMs(song);
    final numSamples = (sampleRate * (effectiveDurationMs / 1000.0)).round();
    final buffer = Float32List(numSamples);
    final double bpm = song.defaultBpm.toDouble().clamp(40.0, 240.0);
    final double secondsPerBeat = 60.0 / bpm;
    final int beatIntervalSamples = (sampleRate * secondsPerBeat).round().clamp(
      100,
      sampleRate * 10,
    );
    final int sixteenthInterval = (beatIntervalSamples / 4).round().clamp(
      10,
      sampleRate,
    );

    final notes = _extractSongMelodyNotes(song);
    final double phraseDurationBeats = notes.isNotEmpty
        ? notes.map((n) => n.startBeat + n.durationBeats).reduce(math.max)
        : 16.0;
    final double loopBeats = math.max(phraseDurationBeats, 8.0);

    final isWaltz = song.initialTimeSignature.numerator == 3;

    for (int i = 0; i < numSamples; i++) {
      final double t = i / sampleRate;
      final double currentBeat = t / secondsPerBeat;
      final double loopBeat = currentBeat % loopBeats;

      double melody = 0.0;
      for (final note in notes) {
        if (loopBeat >= note.startBeat &&
            loopBeat < (note.startBeat + note.durationBeats)) {
          final double noteAgeSeconds =
              (loopBeat - note.startBeat) * secondsPerBeat;
          final double noteDurationSeconds =
              note.durationBeats * secondsPerBeat;

          const double attackSeconds = 0.008;
          final double env = noteAgeSeconds < attackSeconds
              ? noteAgeSeconds / attackSeconds
              : math.exp(
                  -(noteAgeSeconds - attackSeconds) /
                      (noteDurationSeconds * 0.85),
                );

          final double f0 = note.frequencyHz;
          final double wave =
              0.65 * math.sin(2.0 * math.pi * f0 * noteAgeSeconds) +
              0.22 * math.sin(4.0 * math.pi * f0 * noteAgeSeconds) +
              0.09 * math.sin(6.0 * math.pi * f0 * noteAgeSeconds) +
              0.04 * math.sin(8.0 * math.pi * f0 * noteAgeSeconds);

          melody += wave * env * 0.48;
        }
      }

      final (bassFreq, chordFreqs) = _getHarmonyAtBeat(song, loopBeat);
      final double bassEnv = math.exp(
        -((i % beatIntervalSamples) / (sampleRate * 0.35)),
      );
      final double bass =
          (math.sin(2.0 * math.pi * bassFreq * t) +
              0.25 * math.sin(4.0 * math.pi * bassFreq * t)) *
          bassEnv *
          0.26;

      double chords = 0.0;
      for (final f in chordFreqs) {
        chords += math.sin(2.0 * math.pi * f * t);
      }
      chords =
          (chords / (chordFreqs.isNotEmpty ? chordFreqs.length : 1)) * 0.12;

      final int beatPos = i % beatIntervalSamples;
      final int beatIdx = (i ~/ beatIntervalSamples) % (isWaltz ? 3 : 4);

      double kick = 0.0;
      if (beatIdx == 0 || (!isWaltz && beatIdx == 2)) {
        final kickEnv = math.exp(-beatPos / (sampleRate * 0.065));
        final kickFreq =
            (deckId == 'A' ? 55.0 : 65.4) +
            120.0 * math.exp(-beatPos / (sampleRate * 0.02));
        kick =
            math.sin(2.0 * math.pi * kickFreq * (beatPos / sampleRate)) *
            kickEnv *
            0.45;
      }

      double snare = 0.0;
      if ((!isWaltz && (beatIdx == 1 || beatIdx == 3)) ||
          (isWaltz && (beatIdx == 1 || beatIdx == 2))) {
        final snareEnv = math.exp(-beatPos / (sampleRate * 0.10));
        final noise =
            (((i * 1103515245 + 12345) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 - 1.0;
        final tone = math.sin(2.0 * math.pi * 200.0 * (beatPos / sampleRate));
        snare = (noise * 0.65 + tone * 0.35) * snareEnv * 0.22;
      }

      final int sixteenthPos = i % sixteenthInterval;
      final hatEnv = math.exp(-sixteenthPos / (sampleRate * 0.018));
      final hatNoise =
          (((i * 1664525 + 1013904223) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 - 1.0;
      final hihat = hatNoise * hatEnv * 0.14;

      buffer[i] = _softLimit(melody + bass + chords + kick + snare + hihat);
    }

    return buffer;
  }

  List<_SynthesizedNote> _extractSongMelodyNotes(SongPackage song) {
    final titleLower = song.title.toLowerCase();

    if (song.id == 'beethoven_fur_elise' ||
        titleLower.contains('elisa') ||
        titleLower.contains('elise')) {
      return const [
        _SynthesizedNote('Mi5', 0.0, 0.5, 659.25),
        _SynthesizedNote('Re#5', 0.5, 0.5, 622.25),
        _SynthesizedNote('Mi5', 1.0, 0.5, 659.25),
        _SynthesizedNote('Re#5', 1.5, 0.5, 622.25),
        _SynthesizedNote('Mi5', 2.0, 0.5, 659.25),
        _SynthesizedNote('Si4', 2.5, 0.5, 493.88),
        _SynthesizedNote('Re5', 3.0, 0.5, 587.33),
        _SynthesizedNote('Do5', 3.5, 0.5, 523.25),
        _SynthesizedNote('La4', 4.0, 1.5, 440.00),
        _SynthesizedNote('Do4', 6.0, 0.5, 261.63),
        _SynthesizedNote('Mi4', 6.5, 0.5, 329.63),
        _SynthesizedNote('La4', 7.0, 0.5, 440.00),
        _SynthesizedNote('Si4', 7.5, 1.5, 493.88),
        _SynthesizedNote('Mi4', 9.0, 0.5, 329.63),
        _SynthesizedNote('Sol#4', 9.5, 0.5, 415.30),
        _SynthesizedNote('Si4', 10.0, 0.5, 493.88),
        _SynthesizedNote('Do5', 10.5, 1.5, 523.25),
        _SynthesizedNote('Mi5', 12.0, 0.5, 659.25),
        _SynthesizedNote('Re#5', 12.5, 0.5, 622.25),
        _SynthesizedNote('Mi5', 13.0, 0.5, 659.25),
        _SynthesizedNote('Re#5', 13.5, 0.5, 622.25),
        _SynthesizedNote('Mi5', 14.0, 0.5, 659.25),
        _SynthesizedNote('Si4', 14.5, 0.5, 493.88),
        _SynthesizedNote('Re5', 15.0, 0.5, 587.33),
        _SynthesizedNote('Do5', 15.5, 0.5, 523.25),
        _SynthesizedNote('La4', 16.0, 2.0, 440.00),
      ];
    }

    if (song.id == 'pachelbel_canon' || titleLower.contains('canon')) {
      return const [
        _SynthesizedNote('Fa#5', 0.0, 1.0, 739.99),
        _SynthesizedNote('Mi5', 1.0, 1.0, 659.25),
        _SynthesizedNote('Re5', 2.0, 1.0, 587.33),
        _SynthesizedNote('Do#5', 3.0, 1.0, 554.37),
        _SynthesizedNote('Si4', 4.0, 1.0, 493.88),
        _SynthesizedNote('La4', 5.0, 1.0, 440.00),
        _SynthesizedNote('Si4', 6.0, 1.0, 493.88),
        _SynthesizedNote('Do#5', 7.0, 1.0, 554.37),
        _SynthesizedNote('Re5', 8.0, 1.0, 587.33),
        _SynthesizedNote('Do#5', 9.0, 1.0, 554.37),
        _SynthesizedNote('Si4', 10.0, 1.0, 493.88),
        _SynthesizedNote('La4', 11.0, 1.0, 440.00),
        _SynthesizedNote('Sol4', 12.0, 1.0, 392.00),
        _SynthesizedNote('Fa#4', 13.0, 1.0, 369.99),
        _SynthesizedNote('Sol4', 14.0, 1.0, 392.00),
        _SynthesizedNote('Mi4', 15.0, 1.0, 329.63),
      ];
    }

    if (song.id == 'ode_to_joy' ||
        titleLower.contains('alegría') ||
        titleLower.contains('joy')) {
      return const [
        _SynthesizedNote('Si4', 0.0, 1.0, 493.88),
        _SynthesizedNote('Si4', 1.0, 1.0, 493.88),
        _SynthesizedNote('Do5', 2.0, 1.0, 523.25),
        _SynthesizedNote('Re5', 3.0, 1.0, 587.33),
        _SynthesizedNote('Re5', 4.0, 1.0, 587.33),
        _SynthesizedNote('Do5', 5.0, 1.0, 523.25),
        _SynthesizedNote('Si4', 6.0, 1.0, 493.88),
        _SynthesizedNote('La4', 7.0, 1.0, 440.00),
        _SynthesizedNote('Sol4', 8.0, 1.0, 392.00),
        _SynthesizedNote('Sol4', 9.0, 1.0, 392.00),
        _SynthesizedNote('La4', 10.0, 1.0, 440.00),
        _SynthesizedNote('Si4', 11.0, 1.0, 493.88),
        _SynthesizedNote('Si4', 12.0, 1.5, 493.88),
        _SynthesizedNote('La4', 13.5, 0.5, 440.00),
        _SynthesizedNote('La4', 14.0, 2.0, 440.00),
      ];
    }

    if (titleLower.contains('mozart') || titleLower.contains('545')) {
      return const [
        _SynthesizedNote('Do5', 0.0, 2.0, 523.25),
        _SynthesizedNote('Mi5', 2.0, 1.0, 659.25),
        _SynthesizedNote('Sol5', 3.0, 1.0, 783.99),
        _SynthesizedNote('Si4', 4.0, 1.5, 493.88),
        _SynthesizedNote('Do5', 5.5, 0.5, 523.25),
        _SynthesizedNote('Re5', 6.0, 1.0, 587.33),
        _SynthesizedNote('Do5', 7.0, 1.0, 523.25),
      ];
    }

    final result = <_SynthesizedNote>[];
    double currentBeat = 0.0;
    for (final measure in song.score.measures) {
      final beatsInMeasure = measure.timeSignature.totalTicks / 4.0;
      for (final n in measure.notes) {
        if (n.noteName.isNotEmpty &&
            n.noteName != '--' &&
            n.noteName.toLowerCase() != 'rest') {
          final midi = CanonicalMidiExporter.noteNameToMidiPitch(n.noteName);
          final f0 = PitchConverter.midiToFrequency(midi);
          result.add(
            _SynthesizedNote(
              n.noteName,
              currentBeat + (n.startTick / 4.0),
              n.durationTicks / 4.0,
              f0,
            ),
          );
        }
      }
      currentBeat += beatsInMeasure;
    }

    return result;
  }

  (double bassFreq, List<double> chordFreqs) _getHarmonyAtBeat(
    SongPackage song,
    double beat,
  ) {
    final titleLower = song.title.toLowerCase();

    if (song.id == 'beethoven_fur_elise' ||
        titleLower.contains('elisa') ||
        titleLower.contains('elise')) {
      final phraseStep = beat % 6.0;
      if (phraseStep < 3.0) {
        return (110.0, [261.63, 329.63, 440.0]);
      } else {
        return (82.41, [207.65, 246.94, 329.63]);
      }
    }

    if (song.id == 'pachelbel_canon' || titleLower.contains('canon')) {
      final step = (beat ~/ 2.0) % 8;
      switch (step) {
        case 0:
          return (73.42, [293.66, 369.99, 440.0]);
        case 1:
          return (55.00, [220.00, 277.18, 329.63]);
        case 2:
          return (61.74, [246.94, 293.66, 369.99]);
        case 3:
          return (46.25, [185.00, 220.00, 277.18]);
        case 4:
          return (49.00, [196.00, 246.94, 293.66]);
        case 5:
          return (73.42, [293.66, 369.99, 440.0]);
        case 6:
          return (49.00, [196.00, 246.94, 293.66]);
        default:
          return (55.00, [220.00, 277.18, 329.63]);
      }
    }

    if (song.id == 'ode_to_joy' ||
        titleLower.contains('alegría') ||
        titleLower.contains('joy')) {
      final step = (beat ~/ 4.0) % 4;
      if (step < 3) {
        return (73.42, [293.66, 369.99, 440.0]);
      } else {
        return (55.00, [220.00, 277.18, 329.63]);
      }
    }

    return (55.0, [220.0, 261.63, 329.63]);
  }
}

class _SynthesizedNote {
  final String noteName;
  final double startBeat;
  final double durationBeats;
  final double frequencyHz;

  const _SynthesizedNote(
    this.noteName,
    this.startBeat,
    this.durationBeats,
    this.frequencyHz,
  );
}
