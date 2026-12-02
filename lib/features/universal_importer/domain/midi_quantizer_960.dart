import 'dart:math' as math;

import '../../../core/domain/theory/theory.dart' as theory;

/// Cuantizador y segmentador canonico en resolucion PPQ = 960 para eventos MIDI.
///
/// Derivacion matematica (AGENTS §5.3):
/// $$\text{PPQ} = 960 = 2^6 \times 3 \times 5$$
/// permite representar sin error de redondeo subdivisiones binarias (60, 120, 240, 480, 960),
/// tresillos (80, 160, 320, 640, 1280) y quintillos (192).
class MidiQuantizer960 {
  const MidiQuantizer960._();

  /// Puntos de rejilla canonicos dentro de una negra (`0..960`):
  /// incluye fusas (`120`), tresillos de semicorchea (`160`), quintillos (`192`),
  /// semicorcheas (`240`), tresillos de corchea (`320`), corcheas (`480`) y tresillos de negra (`640`).
  static const List<int> beatGrid960 = <int>[
    0,
    120,
    160,
    192,
    240,
    320,
    360,
    384,
    480,
    576,
    600,
    640,
    720,
    768,
    800,
    840,
    960,
  ];

  /// Duraciones minimas canonicas ordenadas cuando un evento colapsa tras el ajuste de grilla.
  static const List<int> minimumDurations960 = <int>[
    60,
    80,
    120,
    160,
    192,
    240,
    320,
    480,
  ];

  /// Tabla ordenada descendente de figuras [theory.MusicalDuration] exactas en PPQ 960.
  static final List<({int ticks, theory.MusicalDuration duration})>
  canonicalDurations = <({int ticks, theory.MusicalDuration duration})>[
    (ticks: 3840, duration: theory.MusicalDuration.whole),
    (ticks: 2880, duration: theory.MusicalDuration.dottedHalf),
    (ticks: 1920, duration: theory.MusicalDuration.half),
    (
      ticks: 1680,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.quarter,
        dots: 2,
      ),
    ),
    (ticks: 1440, duration: theory.MusicalDuration.dottedQuarter),
    (
      ticks: 1280,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.half,
        tuplet: theory.TupletRatio.triplet,
      ),
    ),
    (ticks: 960, duration: theory.MusicalDuration.quarter),
    (
      ticks: 840,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.eighth,
        dots: 2,
      ),
    ),
    (
      ticks: 720,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.eighth,
        dots: 1,
      ),
    ),
    (
      ticks: 640,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.quarter,
        tuplet: theory.TupletRatio.triplet,
      ),
    ),
    (ticks: 480, duration: theory.MusicalDuration.eighth),
    (
      ticks: 420,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.sixteenth,
        dots: 2,
      ),
    ),
    (
      ticks: 360,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.sixteenth,
        dots: 1,
      ),
    ),
    (
      ticks: 320,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.eighth,
        tuplet: theory.TupletRatio.triplet,
      ),
    ),
    (ticks: 240, duration: theory.MusicalDuration.sixteenth),
    (
      ticks: 192,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.sixteenth,
        tuplet: theory.TupletRatio.quintuplet,
      ),
    ),
    (
      ticks: 180,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.thirtySecond,
        dots: 1,
      ),
    ),
    (
      ticks: 160,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.sixteenth,
        tuplet: theory.TupletRatio.triplet,
      ),
    ),
    (ticks: 120, duration: theory.MusicalDuration.thirtySecond),
    (
      ticks: 80,
      duration: theory.MusicalDuration(
        base: theory.NoteDurationBase.thirtySecond,
        tuplet: theory.TupletRatio.triplet,
      ),
    ),
    (ticks: 60, duration: theory.MusicalDuration.sixtyFourth),
    (ticks: 30, duration: theory.MusicalDuration.oneHundredTwentyEighth),
  ];

  /// Convierte un tick entero en PPQ de origen hacia PPQ = 960 con redondeo al entero cercano.
  static int midiTickTo960(int midiTick, int sourcePpq) {
    final safePpq = sourcePpq > 0 ? sourcePpq : 480;
    return ((midiTick * theory.ppq) / safePpq).round();
  }

  /// Cuantiza un instante absoluto en PPQ 960 preservando rejillas binarias, tresillos y quintillos.
  static int quantizeTick960(int rawTick960) {
    if (rawTick960 <= 0) return 0;
    final beatIndex = rawTick960 ~/ theory.ppq;
    final offset = rawTick960 % theory.ppq;

    // Preservar multiplos exactos de semifusa (60), tresillo de fusa (80) y quintillo (192).
    if (offset % 60 == 0 || offset % 80 == 0 || offset % 192 == 0) {
      return rawTick960;
    }

    var bestPoint = beatGrid960.first;
    var bestDistance = (offset - bestPoint).abs();
    for (final candidate in beatGrid960) {
      final distance = (offset - candidate).abs();
      if (distance < bestDistance) {
        bestPoint = candidate;
        bestDistance = distance;
      }
    }
    return (beatIndex * theory.ppq) + bestPoint;
  }

  /// Cuantiza el inicio y fin de una nota en PPQ 960 garantizando duracion estrictamente positiva.
  static ({int start960, int end960}) quantizeSpan960({
    required int rawStartMidiTick,
    required int rawDurationMidiTicks,
    required int sourcePpq,
  }) {
    final rawStart960 = midiTickTo960(rawStartMidiTick, sourcePpq);
    final rawEnd960 = midiTickTo960(
      rawStartMidiTick + math.max(1, rawDurationMidiTicks),
      sourcePpq,
    );
    final qStart = quantizeTick960(rawStart960);
    var qEnd = quantizeTick960(rawEnd960);

    if (qEnd <= qStart) {
      final rawDur960 = math.max(1, rawEnd960 - rawStart960);
      qEnd = qStart + _snapMinimumDuration(rawDur960);
    }
    return (start960: qStart, end960: qEnd);
  }

  static int _snapMinimumDuration(int rawDur960) {
    var best = minimumDurations960.first;
    var bestDist = (rawDur960 - best).abs();
    for (final candidate in minimumDurations960) {
      final dist = (rawDur960 - candidate).abs();
      if (dist < bestDist) {
        best = candidate;
        bestDist = dist;
      }
    }
    return best;
  }

  /// Convierte una duracion en ticks PPQ 960 en su [theory.MusicalDuration] principal.
  static theory.MusicalDuration primaryDurationFromTicks960(int ticks960) {
    if (ticks960 <= 30) return theory.MusicalDuration.oneHundredTwentyEighth;
    for (final entry in canonicalDurations) {
      if (entry.ticks == ticks960) return entry.duration;
    }
    var best = canonicalDurations.last.duration;
    var bestDist = (ticks960 - canonicalDurations.last.ticks).abs();
    for (final entry in canonicalDurations) {
      final dist = (ticks960 - entry.ticks).abs();
      if (dist < bestDist) {
        best = entry.duration;
        bestDist = dist;
      }
    }
    return best;
  }

  /// Descompone una duracion arbitraria [ticks960] en una lista exacta de figuras
  /// [theory.MusicalDuration] cuya suma de ticks coincide con [ticks960].
  static List<theory.MusicalDuration> decomposeDuration960(int ticks960) {
    if (ticks960 <= 0) return const [];
    for (final entry in canonicalDurations) {
      if (entry.ticks == ticks960) return [entry.duration];
    }

    final result = <theory.MusicalDuration>[];
    var remaining = ticks960;
    while (remaining >= 30) {
      var matched = false;
      for (final entry in canonicalDurations) {
        if (entry.ticks <= remaining) {
          result.add(entry.duration);
          remaining -= entry.ticks;
          matched = true;
          break;
        }
      }
      if (!matched) break;
    }

    if (result.isEmpty) {
      result.add(theory.MusicalDuration.oneHundredTwentyEighth);
    }
    return result;
  }
}
