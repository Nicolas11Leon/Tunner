import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Especificacion interna de armadura y modo resuelta desde una cabecera `K:` o `[K:...]`.
typedef AbcKeySpec = ({
  int fifths,
  theory.KeyMode mode,
  Map<String, String> accidentals,
});

/// Especificacion interna de tempo resuelta desde una cabecera `Q:` o `[Q:...]`.
typedef AbcTempoSpec = ({double bpm, theory.MusicalDuration beatUnit});

/// Utilidades de parseo para cabeceras y campos inline ABC (`M:`, `L:`, `Q:`, `K:`)
/// y formateo de alturas a solfeo canonico.
abstract final class AbcHeaderCodec {
  /// Parsea una especificacion de tempo ABC (`1/4=120`, `3/8=80`, `120`, `"Allegro" 1/4=120`).
  /// Retorna `null` si no contiene un valor numerico de BPM valido.
  static AbcTempoSpec? parseAbcTempoSpec(String rawTempo) {
    final cleaned = rawTempo.replaceAll(RegExp(r'"[^"]*"'), ' ').trim();
    if (cleaned.isEmpty) return null;

    if (cleaned.contains('=')) {
      final eqIndex = cleaned.indexOf('=');
      final beatStr = cleaned.substring(0, eqIndex).trim();
      final bpmStr = cleaned.substring(eqIndex + 1).trim();
      final bpmMatch = RegExp(r'\d+(?:\.\d+)?').firstMatch(bpmStr);
      if (bpmMatch == null) return null;
      final bpm = double.tryParse(bpmMatch.group(0)!);
      if (bpm == null || !bpm.isFinite || bpm <= 0.0) return null;
      final beatUnit = _parseBeatUnit(beatStr);
      return (bpm: bpm.clamp(1.0, 999.0), beatUnit: beatUnit);
    }

    final bpmMatch = RegExp(r'\d+(?:\.\d+)?').firstMatch(cleaned);
    if (bpmMatch == null) return null;
    final bpm = double.tryParse(bpmMatch.group(0)!);
    if (bpm == null || !bpm.isFinite || bpm <= 0.0) return null;
    return (
      bpm: bpm.clamp(1.0, 999.0),
      beatUnit: theory.MusicalDuration.quarter,
    );
  }

  static theory.MusicalDuration _parseBeatUnit(String beatStr) {
    final trimmed = beatStr.trim();
    if (!trimmed.contains('/')) {
      return theory.MusicalDuration.quarter;
    }
    final parts = trimmed.split('/');
    if (parts.length != 2) {
      return theory.MusicalDuration.quarter;
    }
    final num = int.tryParse(parts[0].trim()) ?? 1;
    final den = int.tryParse(parts[1].trim()) ?? 4;
    if (num <= 0 || den <= 0) {
      return theory.MusicalDuration.quarter;
    }

    if (num == 1) {
      return switch (den) {
        1 => theory.MusicalDuration.whole,
        2 => theory.MusicalDuration.half,
        4 => theory.MusicalDuration.quarter,
        8 => theory.MusicalDuration.eighth,
        16 => theory.MusicalDuration.sixteenth,
        32 => theory.MusicalDuration.thirtySecond,
        64 => theory.MusicalDuration.sixtyFourth,
        _ => theory.MusicalDuration.quarter,
      };
    }
    if (num == 3) {
      return switch (den) {
        2 => theory.MusicalDuration(
          base: theory.NoteDurationBase.whole,
          dots: 1,
        ),
        4 => theory.MusicalDuration.dottedHalf,
        8 => theory.MusicalDuration.dottedQuarter,
        16 => theory.MusicalDuration(
          base: theory.NoteDurationBase.eighth,
          dots: 1,
        ),
        32 => theory.MusicalDuration(
          base: theory.NoteDurationBase.sixteenth,
          dots: 1,
        ),
        _ => theory.MusicalDuration.quarter,
      };
    }
    return theory.MusicalDuration.quarter;
  }

  static TimeSignature parseAbcMeter(
    String meterRaw, {
    TimeSignature fallback = TimeSignature.commonTime44,
  }) {
    final meter = meterRaw.trim();
    if (meter.isEmpty || meter.toLowerCase() == 'none') return fallback;
    if (meter == 'C') return TimeSignature.commonTime44;
    if (meter == 'C|') return const TimeSignature(2, 2);

    if (meter.contains('/')) {
      final parts = meter.split('/');
      if (parts.length == 2) {
        final rawNum = parts[0].trim().replaceAll('(', '').replaceAll(')', '');
        final int num;
        if (rawNum.contains('+')) {
          final sum = rawNum
              .split('+')
              .map((p) => int.tryParse(p.trim()) ?? 0)
              .fold<int>(0, (acc, v) => acc + v);
          num = sum > 0 ? sum : fallback.numerator;
        } else {
          final parsed = int.tryParse(rawNum) ?? 0;
          num = parsed > 0 ? parsed : fallback.numerator;
        }

        final denMatch = RegExp(r'\d+').firstMatch(parts[1].trim());
        final rawDen = denMatch != null
            ? (int.tryParse(denMatch.group(0)!) ?? 4)
            : 4;
        final den = (rawDen > 0 && (16 ~/ rawDen) > 0 && (16 % rawDen) == 0)
            ? rawDen
            : 4;

        if (num == 4 && den == 4) return TimeSignature.commonTime44;
        if (num == 3 && den == 4) return TimeSignature.waltzTime34;
        if (num == 2 && den == 4) return TimeSignature.marchTime24;
        if (num == 6 && den == 8) return TimeSignature.compoundTime68;
        if (num == 9 && den == 8) return TimeSignature.compoundTime98;
        if (num == 12 && den == 8) return TimeSignature.compoundTime128;
        if (num == 5 && den == 4) return TimeSignature.complexTime54;
        return TimeSignature(num, den);
      }
    }
    return fallback;
  }

  static double parseUnitLengthTicks960(
    String lenRaw, {
    double fallback = 960.0,
  }) {
    final lenStr = lenRaw.trim();
    if (!lenStr.contains('/')) return fallback;
    final parts = lenStr.split('/');
    if (parts.length != 2) return fallback;
    final num = double.tryParse(parts[0].trim()) ?? 1.0;
    final den = double.tryParse(parts[1].trim()) ?? 4.0;
    if (num <= 0 || den <= 0) return fallback;
    // En PPQ 960, la redonda (1/1) equivale a 4 * 960 = 3840 ticks.
    return (4.0 * theory.ppq * (num / den)).clamp(15.0, 8.0 * theory.ppq);
  }

  static String formatSolfege(String stepUpper, String accidental, int octave) {
    const letterToSolfege = {
      'C': 'Do',
      'D': 'Re',
      'E': 'Mi',
      'F': 'Fa',
      'G': 'Sol',
      'A': 'La',
      'B': 'Si',
    };

    final baseSolfege = letterToSolfege[stepUpper] ?? 'Do';

    String accSymbol = '';
    if (accidental == '^') accSymbol = '#';
    if (accidental == '^^') accSymbol = '##';
    if (accidental == '_') accSymbol = 'b';
    if (accidental == '__') accSymbol = 'bb';

    return '$baseSolfege$accSymbol$octave';
  }

  /// Resuelve las 15 armaduras estandar (-7 a +7 alteraciones) y el [theory.KeyMode]
  /// segun el circulo de quintas, soportando tonalidades mayores, menores y modos eclesiasticos.
  static AbcKeySpec parseAbcKeySpec(String keyRaw) {
    final trimmed = keyRaw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'none') {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
      );
    }

    final match = RegExp(
      r'^([A-Ga-g])([#b]?)\s*([A-Za-z]*)',
    ).firstMatch(trimmed);
    if (match == null) {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
      );
    }

    final tonic =
        '${match.group(1)!.toUpperCase()}${match.group(2)!.toLowerCase()}';
    final modeRaw = (match.group(3) ?? '').toLowerCase();

    const majorFifths = <String, int>{
      'Cb': -7,
      'Gb': -6,
      'Db': -5,
      'Ab': -4,
      'Eb': -3,
      'Bb': -2,
      'F': -1,
      'C': 0,
      'G': 1,
      'D': 2,
      'A': 3,
      'E': 4,
      'B': 5,
      'F#': 6,
      'C#': 7,
      'G#': 8,
      'D#': 9,
      'A#': 10,
    };

    final baseFifths = majorFifths[tonic];
    if (baseFifths == null) {
      return (
        fifths: 0,
        mode: theory.KeyMode.major,
        accidentals: const <String, String>{},
      );
    }

    final theory.KeyMode mode;
    if (modeRaw == 'm' ||
        modeRaw.startsWith('min') ||
        modeRaw.startsWith('aeo')) {
      mode = theory.KeyMode.minor;
    } else if (modeRaw.startsWith('dor')) {
      mode = theory.KeyMode.dorian;
    } else if (modeRaw.startsWith('phr')) {
      mode = theory.KeyMode.phrygian;
    } else if (modeRaw.startsWith('lyd')) {
      mode = theory.KeyMode.lydian;
    } else if (modeRaw.startsWith('mix')) {
      mode = theory.KeyMode.mixolydian;
    } else if (modeRaw.startsWith('loc')) {
      mode = theory.KeyMode.locrian;
    } else {
      mode = theory.KeyMode.major;
    }

    final fifths = (baseFifths + mode.fifthsOffset).clamp(-7, 7);
    final accidentals = <String, String>{};

    const sharpOrder = ['F', 'C', 'G', 'D', 'A', 'E', 'B'];
    const flatOrder = ['B', 'E', 'A', 'D', 'G', 'C', 'F'];

    if (fifths > 0) {
      for (int i = 0; i < fifths; i++) {
        accidentals[sharpOrder[i]] = '^';
      }
    } else if (fifths < 0) {
      for (int i = 0; i < -fifths; i++) {
        accidentals[flatOrder[i]] = '_';
      }
    }

    // Soportar alteraciones explicitas adicionales en la cabecera K: (ej. K:D =c)
    final tail = trimmed.substring(match.end);
    for (final token in tail.split(RegExp(r'\s+'))) {
      final accMatch = RegExp(
        r'^(\^{1,2}|_{1,2}|=)([A-Ga-g])$',
      ).firstMatch(token);
      if (accMatch != null) {
        final sym = accMatch.group(1)!;
        final step = accMatch.group(2)!.toUpperCase();
        if (sym == '=') {
          accidentals.remove(step);
        } else {
          accidentals[step] = sym;
        }
      }
    }

    return (fifths: fifths, mode: mode, accidentals: accidentals);
  }
}
