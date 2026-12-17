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
}
