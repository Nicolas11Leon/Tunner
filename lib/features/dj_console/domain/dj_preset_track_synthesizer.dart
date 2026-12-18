import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart';

/// Synthesizes genre-accurate club preset tracks and demo grooves for the DJ console.
class DjPresetTrackSynthesizer {
  final int sampleRate;
  final double Function(double) _softLimit;

  const DjPresetTrackSynthesizer({
    required this.sampleRate,
    required double Function(double) softLimit,
  }) : _softLimit = softLimit;

  Float32List generateDemoGroove({
    required double bpm,
    required double frequencyHz,
    required int durationMs,
  }) {
    final numSamples = (sampleRate * (durationMs / 1000.0)).round();
    final buffer = Float32List(numSamples);
    final beatIntervalSamples = (sampleRate * 60.0 / bpm).round().clamp(
      100,
      sampleRate * 10,
    );
    final sixteenthInterval = (beatIntervalSamples / 4).round().clamp(
      10,
      sampleRate,
    );

    final chordOffsets = [1.0, 1.189, 1.498, 1.782]; // Root, m3, 5th, m7

    for (int i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      final beatPos = i % beatIntervalSamples;
      final beatIndex = (i ~/ beatIntervalSamples) % 4;

      // 1. Kick Drum (Beats 0, 1, 2, 3)
      final kickEnv = math.exp(-beatPos / (sampleRate * 0.08));
      final kickFreq =
          frequencyHz + 110.0 * math.exp(-beatPos / (sampleRate * 0.025));
      final kick =
          math.sin(2.0 * math.pi * kickFreq * (beatPos / sampleRate)) *
          kickEnv *
          0.55;

      // 2. Snare / Clap on Beats 1 and 3 (0-indexed)
      double snare = 0.0;
      if (beatIndex == 1 || beatIndex == 3) {
        final snareEnv = math.exp(-beatPos / (sampleRate * 0.12));
        final noise =
            (((i * 1103515245 + 12345) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 - 1.0;
        final snareTone = math.sin(
          2.0 * math.pi * 210.0 * (beatPos / sampleRate),
        );
        snare = (noise * 0.6 + snareTone * 0.4) * snareEnv * 0.35;
      }

      // 3. Hi-Hat (Every 16th note)
      final sixteenthPos = i % sixteenthInterval;
      final hatEnv = math.exp(-sixteenthPos / (sampleRate * 0.02));
      final hatNoise =
          (((i * 1664525 + 1013904223) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 - 1.0;
      final hihat = hatNoise * hatEnv * 0.18;

      // 4. Bassline / Synth Stabs
      final noteIndex = ((i ~/ sixteenthInterval) % 16) ~/ 4;
      final pitchMult = chordOffsets[noteIndex % chordOffsets.length];
      final bassTone = math.sin(2.0 * math.pi * (frequencyHz * pitchMult) * t);
      final bassEnv = math.exp(
        -(beatPos % (beatIntervalSamples ~/ 2)) / (sampleRate * 0.18),
      );
      final bass =
          (bassTone +
              0.3 * math.sin(4.0 * math.pi * frequencyHz * pitchMult * t)) *
          bassEnv *
          0.28;

      buffer[i] = (kick + snare + hihat + bass).clamp(-1.0, 1.0);
    }
    return buffer;
  }

  /// Synthesizes distinct, genre-accurate audio for each club preset track.
  Float32List synthesizePresetTrack(
    String presetTitle, {
    required double bpm,
    required String deckId,
    int durationMs = 15000,
  }) {
    final titleLower = presetTitle.toLowerCase();
    final numSamples = (sampleRate * (durationMs / 1000.0)).round();
    final buffer = Float32List(numSamples);
    final double safeBpm = bpm.clamp(40.0, 240.0);
    final double secondsPerBeat = 60.0 / safeBpm;
    final int beatIntervalSamples = (sampleRate * secondsPerBeat).round().clamp(
      100,
      sampleRate * 10,
    );
    final int sixteenthInterval = (beatIntervalSamples / 4).round().clamp(
      10,
      sampleRate,
    );

    // 1. MIDNIGHT CYBER SYNTHWAVE (Am, 128 BPM)
    if (titleLower.contains('cyber') || titleLower.contains('synthwave')) {
      final arpMidi = [57, 60, 64, 67, 69, 67, 64, 60];
      for (int i = 0; i < numSamples; i++) {
        final double t = i / sampleRate;
        final int beatPos = i % beatIntervalSamples;
        final int beatIdx = (i ~/ beatIntervalSamples) % 4;

        final kickEnv = math.exp(-beatPos / (sampleRate * 0.07));
        final kick =
            math.sin(
              2.0 *
                  math.pi *
                  (55.0 + 130.0 * math.exp(-beatPos / (sampleRate * 0.02))) *
                  (beatPos / sampleRate),
            ) *
            kickEnv *
            0.60;

        double snare = 0.0;
        if (beatIdx == 1 || beatIdx == 3) {
          final snareEnv = math.exp(-beatPos / (sampleRate * 0.14));
          final noise =
              (((i * 1103515245 + 12345) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 -
              1.0;
          snare = noise * snareEnv * 0.38;
        }

        final int arpStep = (i ~/ sixteenthInterval) % arpMidi.length;
        final double fArp = PitchConverter.midiToFrequency(arpMidi[arpStep]);
        final int stepPos = i % sixteenthInterval;
        final double arpEnv = math.exp(-stepPos / (sampleRate * 0.08));
        final double sawArp =
            (2.0 * ((t * fArp) - (t * fArp).floor()) - 1.0) * arpEnv * 0.28;

        final double bass =
            math.sin(2.0 * math.pi * 55.0 * t) *
            math.exp(-stepPos / (sampleRate * 0.06)) *
            0.32;

        final hatEnv = math.exp(-stepPos / (sampleRate * 0.015));
        final hatNoise =
            (((i * 1664525 + 1013904223) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 -
            1.0;
        final hihat = hatNoise * hatEnv * 0.15;

        buffer[i] = _softLimit(kick + snare + sawArp + bass + hihat);
      }
      return buffer;
    }

    // 2. DEEP HORIZON HOUSE & GROOVE (Em, 124 BPM)
    if (titleLower.contains('deep') || titleLower.contains('house')) {
      final chordFreqs = [164.81, 196.00, 246.94, 293.66, 369.99];
      for (int i = 0; i < numSamples; i++) {
        final double t = i / sampleRate;
        final int beatPos = i % beatIntervalSamples;
        final int sixteenthStep = (i ~/ sixteenthInterval) % 16;

        final kickEnv = math.exp(-beatPos / (sampleRate * 0.06));
        final kick =
            math.sin(
              2.0 *
                  math.pi *
                  (50.0 + 90.0 * math.exp(-beatPos / (sampleRate * 0.025))) *
                  (beatPos / sampleRate),
            ) *
            kickEnv *
            0.65;

        double openHat = 0.0;
        if (sixteenthStep % 4 == 2) {
          final hatPos = i % (beatIntervalSamples ~/ 2);
          final hatEnv = math.exp(-hatPos / (sampleRate * 0.08));
          final noise =
              (((i * 1664525 + 1013904223) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 -
              1.0;
          openHat = noise * hatEnv * 0.22;
        }

        double chords = 0.0;
        if (sixteenthStep == 2 ||
            sixteenthStep == 6 ||
            sixteenthStep == 10 ||
            sixteenthStep == 14) {
          final stepPos = i % (beatIntervalSamples ~/ 2);
          final chordEnv = math.exp(-stepPos / (sampleRate * 0.15));
          for (final f in chordFreqs) {
            chords += math.sin(2.0 * math.pi * f * t);
          }
          chords = (chords / chordFreqs.length) * chordEnv * 0.32;
        }

        final double bassFreq = (sixteenthStep < 8) ? 82.41 : 98.00;
        final double bassEnv = math.exp(
          -(beatPos % (beatIntervalSamples ~/ 2)) / (sampleRate * 0.12),
        );
        final double bass =
            math.sin(2.0 * math.pi * bassFreq * t) * bassEnv * 0.35;

        buffer[i] = _softLimit(kick + openHat + chords + bass);
      }
      return buffer;
    }

    // 3. ACOUSTIC SOUL & FUNK FUSION (Dm, 116 BPM)
    if (titleLower.contains('funk') || titleLower.contains('soul')) {
      final bassMidi = [38, 41, 43, 45];
      for (int i = 0; i < numSamples; i++) {
        final double t = i / sampleRate;
        final int beatPos = i % beatIntervalSamples;
        final int beatIdx = (i ~/ beatIntervalSamples) % 4;
        final int sixteenthStep = (i ~/ sixteenthInterval) % 16;

        final kickEnv = math.exp(-beatPos / (sampleRate * 0.05));
        final kick =
            math.sin(
              2.0 *
                  math.pi *
                  (65.0 + 100.0 * math.exp(-beatPos / (sampleRate * 0.015))) *
                  (beatPos / sampleRate),
            ) *
            kickEnv *
            0.55;

        double snare = 0.0;
        if (beatIdx == 1 || beatIdx == 3) {
          final snareEnv = math.exp(-beatPos / (sampleRate * 0.09));
          final noise =
              (((i * 1103515245 + 12345) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 -
              1.0;
          snare =
              (noise * 0.7 +
                  math.sin(2.0 * math.pi * 220.0 * (beatPos / sampleRate)) *
                      0.3) *
              snareEnv *
              0.40;
        }

        final int bIdx = bassMidi[(sixteenthStep ~/ 4) % bassMidi.length];
        final double fBass = PitchConverter.midiToFrequency(bIdx);
        final int stepPos = i % sixteenthInterval;
        final double slapEnv = math.exp(-stepPos / (sampleRate * 0.10));
        final double bass =
            (math.sin(2.0 * math.pi * fBass * t) +
                0.4 * math.sin(4.0 * math.pi * fBass * t)) *
            slapEnv *
            0.34;

        double brass = 0.0;
        if (sixteenthStep == 10) {
          final stabPos = i % sixteenthInterval;
          final stabEnv = math.exp(-stabPos / (sampleRate * 0.12));
          brass =
              (math.sin(2.0 * math.pi * 293.66 * t) +
                  math.sin(2.0 * math.pi * 349.23 * t) +
                  math.sin(2.0 * math.pi * 440.0 * t)) *
              0.33 *
              stabEnv *
              0.30;
        }

        buffer[i] = _softLimit(kick + snare + bass + brass);
      }
      return buffer;
    }

    // 4. AFROBEAT ENERGY & POLY-RHYTHM (F#m, 120 BPM)
    if (titleLower.contains('afro') || titleLower.contains('rhythm')) {
      final kalimbaMidi = [66, 69, 73, 76, 78];
      for (int i = 0; i < numSamples; i++) {
        final double t = i / sampleRate;
        final int beatPos = i % beatIntervalSamples;
        final int sixteenthStep = (i ~/ sixteenthInterval) % 16;

        final kickEnv = math.exp(-beatPos / (sampleRate * 0.09));
        final kick =
            math.sin(
              2.0 *
                  math.pi *
                  (52.0 + 80.0 * math.exp(-beatPos / (sampleRate * 0.03))) *
                  (beatPos / sampleRate),
            ) *
            kickEnv *
            0.55;

        double percuss = 0.0;
        if (sixteenthStep == 0 ||
            sixteenthStep == 3 ||
            sixteenthStep == 6 ||
            sixteenthStep == 10 ||
            sixteenthStep == 12) {
          final pPos = i % (sixteenthInterval * 2);
          final pEnv = math.exp(-pPos / (sampleRate * 0.04));
          final wood = math.sin(2.0 * math.pi * 580.0 * (pPos / sampleRate));
          percuss = wood * pEnv * 0.28;
        }

        final int kNote = kalimbaMidi[sixteenthStep % kalimbaMidi.length];
        final double fKal = PitchConverter.midiToFrequency(kNote);
        final int kPos = i % sixteenthInterval;
        final double kEnv = math.exp(-kPos / (sampleRate * 0.12));
        final double kalimba =
            (math.sin(2.0 * math.pi * fKal * t) +
                0.15 * math.sin(6.0 * math.pi * fKal * t)) *
            kEnv *
            0.32;

        final double bass =
            math.sin(2.0 * math.pi * 46.25 * t) *
            math.exp(-beatPos / (sampleRate * 0.20)) *
            0.32;

        buffer[i] = _softLimit(kick + percuss + kalimba + bass);
      }
      return buffer;
    }

    // 5. LO-FI CHILLHOP & RAIN PIANO (Fm, 85 BPM)
    if (titleLower.contains('lo-fi') ||
        titleLower.contains('chill') ||
        titleLower.contains('rain')) {
      final rhodesMidi = [53, 56, 60, 63];
      for (int i = 0; i < numSamples; i++) {
        final double t = i / sampleRate;
        final int beatPos = i % beatIntervalSamples;
        final int beatIdx = (i ~/ beatIntervalSamples) % 4;

        double kick = 0.0;
        if (beatIdx == 0 ||
            (beatIdx == 2 && beatPos > beatIntervalSamples ~/ 2)) {
          final kPos = beatIdx == 0
              ? beatPos
              : (beatPos - beatIntervalSamples ~/ 2);
          final kickEnv = math.exp(-kPos / (sampleRate * 0.08));
          kick =
              math.sin(
                2.0 *
                    math.pi *
                    (48.0 + 70.0 * math.exp(-kPos / (sampleRate * 0.03))) *
                    (kPos / sampleRate),
              ) *
              kickEnv *
              0.50;
        }

        double rim = 0.0;
        if (beatIdx == 1 || beatIdx == 3) {
          final rimEnv = math.exp(-beatPos / (sampleRate * 0.06));
          final noise =
              (((i * 1103515245 + 12345) & 0x7FFFFFFF) / 0x7FFFFFFF) * 2.0 -
              1.0;
          rim =
              (noise * 0.8 +
                  math.sin(2.0 * math.pi * 320.0 * (beatPos / sampleRate)) *
                      0.2) *
              rimEnv *
              0.32;
        }

        final int chordPos = i % (beatIntervalSamples * 2);
        final double chordEnv = math.exp(-chordPos / (sampleRate * 0.80));
        double rhodes = 0.0;
        for (final m in rhodesMidi) {
          final double f = PitchConverter.midiToFrequency(m);
          rhodes +=
              math.sin(2.0 * math.pi * f * t) +
              0.2 * math.sin(4.0 * math.pi * f * t);
        }
        rhodes = (rhodes / rhodesMidi.length) * chordEnv * 0.30;

        final vinyl =
            (((i * 1664525 + 1013904223) & 0x7FFFFFFF) / 0x7FFFFFFF) * 0.035;

        final double bass =
            math.sin(2.0 * math.pi * 43.65 * t) *
            math.exp(-beatPos / (sampleRate * 0.30)) *
            0.26;

        buffer[i] = _softLimit(kick + rim + rhodes + vinyl + bass);
      }
      return buffer;
    }

    return generateDemoGroove(
      bpm: bpm,
      frequencyHz: deckId == 'A' ? 55.0 : 65.4,
      durationMs: durationMs,
    );
  }
}
