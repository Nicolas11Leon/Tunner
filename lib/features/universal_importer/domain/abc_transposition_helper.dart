import '../../../core/domain/theory/theory.dart' as theory;
import 'canonical_pitch_notation_codec.dart';

/// Utilidades puras de transposicion cromatica y de armadura para notacion ABC.
abstract final class AbcTranspositionHelper {
  /// Convierte un desplazamiento cromatico en semitonos a su salto equivalente
  /// en el circulo de quintas ($7 \cdot s \pmod{12}$, normalizado a $[-6, 6]$).
  static int fifthsDeltaFromSemitones(int semitones) {
    if (semitones == 0) return 0;
    var mod = (semitones * 7) % 12;
    if (mod < 0) mod += 12;
    if (mod > 6) mod -= 12;
    if (mod == 6 && semitones < 0) mod = -6;
    return mod;
  }

  /// Calcula la armadura de concierto (`fifths`) a partir de la armadura escrita
  /// y la transposicion cromatica `transposeSemitones`.
  static int concertFifthsFromWritten(
    int writtenFifths,
    int transposeSemitones,
  ) {
    return _normalizeFifths(
      writtenFifths + fifthsDeltaFromSemitones(transposeSemitones),
    );
  }

  /// Calcula la armadura escrita (`fifths`) a partir de la armadura de concierto
  /// y la transposicion cromatica `transposeSemitones`.
  static int writtenFifthsFromConcert(
    int concertFifths,
    int transposeSemitones,
  ) {
    return _normalizeFifths(
      concertFifths - fifthsDeltaFromSemitones(transposeSemitones),
    );
  }

  static int _normalizeFifths(int fifths) {
    var result = fifths;
    while (result > 7) {
      result -= 12;
    }
    while (result < -7) {
      result += 12;
    }
    return result;
  }

  /// Transpone una nota ABC (`stepUpper`, `accidental`, `octave`) hacia altura
  /// de concierto en solfeo canonico.
  static String formatTransposedSolfege(
    String stepUpper,
    String accidental,
    int octave, {
    required int transposeSemitones,
    required int concertFifths,
  }) {
    final alter = switch (accidental) {
      '^^' => 2,
      '^' => 1,
      '_' => -1,
      '__' => -2,
      _ => 0,
    };
    final pitchStep = theory.PitchStep.values.firstWhere(
      (s) => s.letter == stepUpper,
      orElse: () => theory.PitchStep.c,
    );
    final preferFlats = _preferFlatsForKey(concertFifths, transposeSemitones);
    return theory.SpelledPitch(pitchStep, alter, octave)
        .transposeBySemitones(transposeSemitones, preferFlats: preferFlats)
        .solfege;
  }

  /// Transpone una nota en solfeo canonico por [transposeSemitones] hacia la
  /// armadura destino [targetFifths].
  static String transposeNoteName({
    required String noteName,
    required int transposeSemitones,
    required int targetFifths,
  }) {
    if (transposeSemitones == 0) return noteName;
    final parsed = CanonicalPitchNotationCodec.parseOrDefault(noteName);
    final step = theory.PitchStep.values.firstWhere(
      (s) => s.letter == parsed.step,
      orElse: () => theory.PitchStep.c,
    );
    final preferFlats = _preferFlatsForKey(targetFifths, transposeSemitones);
    return theory.SpelledPitch(step, parsed.alter, parsed.octave)
        .transposeBySemitones(transposeSemitones, preferFlats: preferFlats)
        .solfege;
  }

  static bool _preferFlatsForKey(int targetFifths, int semitones) {
    if (targetFifths < 0) return true;
    if (targetFifths > 0) return false;
    return semitones < 0;
  }

  /// Convierte ticks en resolucion `PPQ = 960` a sufijo de duracion ABC relativo a `L: 1/4`.
  static String ticks960ToDuration(int ticks960) {
    if (ticks960 <= 0) return '';
    final g = gcd(ticks960, theory.ppq);
    final num = ticks960 ~/ g;
    final den = theory.ppq ~/ g;
    if (den == 1) {
      return num == 1 ? '' : '$num';
    }
    if (num == 1 &&
        (den == 2 || den == 4 || den == 8 || den == 16 || den == 32)) {
      return '/$den';
    }
    return '$num/$den';
  }

  static int gcd(int a, int b) {
    var x = a.abs();
    var y = b.abs();
    while (y != 0) {
      final t = x % y;
      x = y;
      y = t;
    }
    return x == 0 ? 1 : x;
  }

  /// Construye el mapa de alteraciones por paso (`F`, `C`, ...) para una armadura `fifths`.
  static Map<String, int> fifthsToAlterMap(int fifths) {
    const sharpOrder = ['F', 'C', 'G', 'D', 'A', 'E', 'B'];
    const flatOrder = ['B', 'E', 'A', 'D', 'G', 'C', 'F'];
    final map = <String, int>{};
    if (fifths > 0) {
      for (int i = 0; i < fifths.clamp(0, 7); i++) {
        map[sharpOrder[i]] = 1;
      }
    } else if (fifths < 0) {
      for (int i = 0; i < (-fifths).clamp(0, 7); i++) {
        map[flatOrder[i]] = -1;
      }
    }
    return map;
  }

  /// Formatea una armadura `(fifths, mode)` a cabecera ABC (`C`, `Am`, `Ddor`, etc.).
  static String formatAbcKey(int fifths, theory.KeyMode mode) {
    if (mode == theory.KeyMode.major) {
      return fifthsToAbcKey(fifths);
    }
    final key = theory.Key.fromFifths(fifths.clamp(-7, 7), mode);
    final suffix = switch (mode) {
      theory.KeyMode.major => '',
      theory.KeyMode.minor => 'm',
      theory.KeyMode.harmonicMinor => 'm',
      theory.KeyMode.melodicMinor => 'm',
      theory.KeyMode.dorian => 'dor',
      theory.KeyMode.phrygian => 'phr',
      theory.KeyMode.lydian => 'lyd',
      theory.KeyMode.mixolydian => 'mix',
      theory.KeyMode.locrian => 'loc',
    };
    return '${key.tonicName}$suffix';
  }

  static String fifthsToAbcKey(int fifths) {
    const keyMap = <int, String>{
      -7: 'Cb',
      -6: 'Gb',
      -5: 'Db',
      -4: 'Ab',
      -3: 'Eb',
      -2: 'Bb',
      -1: 'F',
      0: 'C',
      1: 'G',
      2: 'D',
      3: 'A',
      4: 'E',
      5: 'B',
      6: 'F#',
      7: 'C#',
    };
    return keyMap[fifths.clamp(-7, 7)] ?? 'C';
  }
}
