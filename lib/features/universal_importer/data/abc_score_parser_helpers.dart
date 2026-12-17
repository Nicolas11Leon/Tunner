import 'package:tunner/core/music_domain/score_tree.dart';

import '../../../core/domain/theory/theory.dart' as theory;

typedef AbcKeySpec = ({
  int fifths,
  theory.KeyMode mode,
  Map<String, String> accidentals,
});

abstract final class AbcScoreParserHelpers {
  /// Resuelve el valor por defecto de `q` cuando se omite en una tupla `(p` en ABC.
  /// En compas compuesto (`6/8`, `9/8`, `12/8`) los grupos impares usan base ternaria `3`/`6`.
  static int defaultTupletNormalNotes(int p, TimeSignature ts) {
    final isCompound =
        ts.denominator == 8 && ts.numerator >= 6 && ts.numerator % 3 == 0;
    return switch (p) {
      2 => 3,
      3 => 2,
      4 => 3,
      5 => isCompound ? 3 : 4,
      6 => 4,
      7 => isCompound ? 6 : 4,
      8 => isCompound ? 6 : 4,
      9 => isCompound ? 6 : 8,
      _ => 2,
    };
  }

  static String resolveBarAccidental({
    required String step,
    required int octave,
    required String explicitAccidental,
    required Map<(String, int), String> barAccidentals,
    required Map<String, String> keyAccidentals,
  }) {
    if (explicitAccidental.isNotEmpty) {
      barAccidentals[(step, octave)] = explicitAccidental;
      return explicitAccidental;
    }
    final barAcc = barAccidentals[(step, octave)];
    if (barAcc != null) {
      return barAcc;
    }
    return keyAccidentals[step] ?? '';
  }

  static int resolveAbcOctave(String noteChar, String octaveMod) {
    // Octava base: mayuscula = 4, minuscula = 5; soporta rango completo 0..8
    int octave = (noteChar == noteChar.toLowerCase()) ? 5 : 4;
    for (int i = 0; i < octaveMod.length; i++) {
      if (octaveMod[i] == ',') {
        octave--;
      } else if (octaveMod[i] == "'") {
        octave++;
      }
    }
    return octave.clamp(0, 8);
  }

  static double parseDurationMultiplier(String durationMod) {
    if (durationMod.isEmpty) return 1.0;
    if (RegExp(r'^/+$').hasMatch(durationMod)) {
      return 1.0 / (1 << durationMod.length);
    }
    if (durationMod.contains('/')) {
      final parts = durationMod.split('/');
      final num = parts[0].isEmpty ? 1.0 : (double.tryParse(parts[0]) ?? 1.0);
      final den = parts[1].isEmpty ? 2.0 : (double.tryParse(parts[1]) ?? 2.0);
      final safeDen = (den == 0.0) ? 1.0 : den;
      return num / safeDen;
    }
    return double.tryParse(durationMod) ?? 1.0;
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
