import 'dart:math' as math;
import 'dart:typed_data';

import '../../sheet_music/domain/score_tree.dart';
import 'instrument_dsp_utils.dart';

/// Standard 6-piece drum kit mapped to General MIDI percussion note numbers.
enum DrumPiece {
  kick(id: 'kick', label: 'Kick', midiNote: 36, staffNote: 'Fa3'),
  snare(id: 'snare', label: 'Snare', midiNote: 38, staffNote: 'Do4'),
  closedHiHat(
    id: 'closedHiHat',
    label: 'Closed HH',
    midiNote: 42,
    staffNote: 'Sol4',
  ),
  openHiHat(id: 'openHiHat', label: 'Open HH', midiNote: 46, staffNote: 'La4'),
  tomMid(id: 'tomMid', label: 'Mid Tom', midiNote: 47, staffNote: 'Mi4'),
  crash(id: 'crash', label: 'Crash', midiNote: 49, staffNote: 'Si4');

  final String id;
  final String label;
  final int midiNote;
  final String staffNote;

  const DrumPiece({
    required this.id,
    required this.label,
    required this.midiNote,
    required this.staffNote,
  });
}

/// Built-in GarageBand-style drum groove presets (16-step grid).
enum DrumGroovePreset {
  rockBasic('Rock Basic'),
  popFourOnFloor('Pop 4-on-Floor'),
  funkGroove('Funk Syncopated'),
  latinBossa('Latin Bossa'),
  jazzSwing('Jazz Ride');

  final String label;
  const DrumGroovePreset(this.label);
}

/// Pure Dart engine for GarageBand-style Beat Sequencer drums, offline drum
/// DSP synthesis, and valid rhythmic [MeasureEntity] score export.
class DrumsStudioEngine {
  const DrumsStudioEngine._();

  /// Returns a 16-step map of `DrumPiece -> Set<int>` active step indices (`0..15`).
  static Map<DrumPiece, Set<int>> presetPattern(DrumGroovePreset preset) {
    return switch (preset) {
      DrumGroovePreset.rockBasic => {
        DrumPiece.kick: {0, 8},
        DrumPiece.snare: {4, 12},
        DrumPiece.closedHiHat: {0, 2, 4, 6, 8, 10, 12, 14},
        DrumPiece.openHiHat: const {},
        DrumPiece.tomMid: const {},
        DrumPiece.crash: {0},
      },
      DrumGroovePreset.popFourOnFloor => {
        DrumPiece.kick: {0, 4, 8, 12},
        DrumPiece.snare: {4, 12},
        DrumPiece.closedHiHat: {2, 6, 10, 14},
        DrumPiece.openHiHat: {14},
        DrumPiece.tomMid: const {},
        DrumPiece.crash: const {},
      },
      DrumGroovePreset.funkGroove => {
        DrumPiece.kick: {0, 3, 6, 10},
        DrumPiece.snare: {4, 12, 15},
        DrumPiece.closedHiHat: {0, 2, 4, 6, 8, 10, 12, 14},
        DrumPiece.openHiHat: {14},
        DrumPiece.tomMid: {11},
        DrumPiece.crash: const {},
      },
      DrumGroovePreset.latinBossa => {
        DrumPiece.kick: {0, 3, 4, 7, 8, 11, 12, 15},
        DrumPiece.snare: {0, 3, 6, 10, 12},
        DrumPiece.closedHiHat: {0, 2, 4, 6, 8, 10, 12, 14},
        DrumPiece.openHiHat: const {},
        DrumPiece.tomMid: const {},
        DrumPiece.crash: const {},
      },
      DrumGroovePreset.jazzSwing => {
        DrumPiece.kick: {0, 8},
        DrumPiece.snare: {6, 14},
        DrumPiece.closedHiHat: {4, 12},
        DrumPiece.openHiHat: {0, 3, 4, 8, 11, 12},
        DrumPiece.tomMid: const {},
        DrumPiece.crash: {0},
      },
    };
  }

  /// Synthesizes a single [DrumPiece] hit offline into mono `Float32List` PCM.
  static Float32List synthesizePiecePcm(
    DrumPiece piece, {
    int durationMs = 350,
    int sampleRate = 44100,
  }) {
    if (durationMs <= 0) {
      throw ArgumentError.value(durationMs, 'durationMs', 'Must be positive.');
    }
    final totalSamples = (durationMs * sampleRate) ~/ 1000;
    final buffer = Float32List(totalSamples);
    if (totalSamples == 0) return buffer;

    final rng = math.Random(piece.midiNote * 97);

    for (int s = 0; s < totalSamples; s++) {
      final t = s / sampleRate;
      double val = 0.0;

      switch (piece) {
        case DrumPiece.kick:
          // Exponential pitch sweep from 150 Hz down to 48 Hz.
          final freq = 48.0 + 102.0 * math.exp(-28.0 * t);
          final env = math.exp(-9.0 * t);
          val = math.sin(2.0 * math.pi * freq * t) * env;
          break;

        case DrumPiece.snare:
          final tone =
              math.sin(2.0 * math.pi * 185.0 * t) * math.exp(-18.0 * t);
          final noise = (rng.nextDouble() * 2.0 - 1.0) * math.exp(-14.0 * t);
          val = 0.45 * tone + 0.55 * noise;
          break;

        case DrumPiece.closedHiHat:
          final noise = (rng.nextDouble() * 2.0 - 1.0) * math.exp(-42.0 * t);
          final metallic =
              math.sin(2.0 * math.pi * 6200.0 * t) * math.exp(-45.0 * t);
          val = 0.7 * noise + 0.3 * metallic;
          break;

        case DrumPiece.openHiHat:
          final noise = (rng.nextDouble() * 2.0 - 1.0) * math.exp(-8.5 * t);
          final metallic =
              math.sin(2.0 * math.pi * 5800.0 * t) * math.exp(-9.0 * t);
          val = 0.7 * noise + 0.3 * metallic;
          break;

        case DrumPiece.tomMid:
          final freq = 75.0 + 55.0 * math.exp(-16.0 * t);
          val = math.sin(2.0 * math.pi * freq * t) * math.exp(-10.0 * t);
          break;

        case DrumPiece.crash:
          final noise = (rng.nextDouble() * 2.0 - 1.0) * math.exp(-4.5 * t);
          final shimmer =
              math.sin(2.0 * math.pi * 4300.0 * t) * math.exp(-5.0 * t);
          val = 0.65 * noise + 0.35 * shimmer;
          break;
      }

      buffer[s] = val;
    }

    InstrumentDspUtils.normalizePeak(buffer);
    return buffer;
  }

  /// Renders a full 16-step drum pattern into a single measure of mono PCM at [bpm].
  static Float32List synthesizePatternPcm({
    required Map<DrumPiece, Set<int>> pattern,
    double bpm = 110.0,
    int sampleRate = 44100,
    int steps = 16,
  }) {
    if (bpm <= 0) {
      throw ArgumentError.value(bpm, 'bpm', 'Must be positive.');
    }
    final stepDurationSec = 60.0 / bpm / 4.0; // 16th-note duration
    final stepSamples = math.max(1, (stepDurationSec * sampleRate).round());
    final totalSamples = stepSamples * steps;
    final mix = Float32List(totalSamples);

    final cachedPieces = <DrumPiece, Float32List>{};
    for (final entry in pattern.entries) {
      if (entry.value.isEmpty) continue;
      final piecePcm = cachedPieces.putIfAbsent(
        entry.key,
        () => synthesizePiecePcm(entry.key, sampleRate: sampleRate),
      );
      for (final step in entry.value) {
        if (step < 0 || step >= steps) continue;
        final offset = step * stepSamples;
        for (
          int i = 0;
          i < piecePcm.length && (offset + i) < totalSamples;
          i++
        ) {
          mix[offset + i] += piecePcm[i];
        }
      }
    }

    InstrumentDspUtils.normalizePeak(mix);
    return mix;
  }

  /// Converts a step pattern into valid [MeasureEntity] objects (`isValidMeasure == true`).
  static List<MeasureEntity> patternToMeasures({
    required Map<DrumPiece, Set<int>> pattern,
    int bars = 1,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    if (bars <= 0) return const [];
    final totalTicks = timeSignature.totalTicks;
    final measures = <MeasureEntity>[];

    for (int bar = 0; bar < bars; bar++) {
      final notes = <HierarchicalNote>[];

      for (int tick = 0; tick < totalTicks; tick++) {
        final activeAtTick = <DrumPiece>[];
        for (final entry in pattern.entries) {
          if (entry.value.contains(tick)) {
            activeAtTick.add(entry.key);
          }
        }

        if (activeAtTick.isEmpty) {
          notes.add(
            HierarchicalNote.rest(
              startTick: tick,
              durationTicks: 1,
              voice: 1,
              staff: 1,
            ),
          );
        } else {
          for (int v = 0; v < activeAtTick.length; v++) {
            notes.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: 1,
                noteName: activeAtTick[v].staffNote,
                voice: v + 1,
                staff: 1,
              ),
            );
          }
        }
      }

      measures.add(
        MeasureEntity(index: bar, timeSignature: timeSignature, notes: notes),
      );
    }

    return measures;
  }
}
