import '../domain/theory/theory.dart';

/// Entrada normalizada de un evento musical para el calculo cronologico de alteraciones por compas.
class MeasureAccidentalInput {
  final int id;
  final int startTick;
  final int staff;
  final int voice;
  final String step;
  final int alter;
  final int octave;
  final bool isPitched;
  final bool isTieReceiver;

  const MeasureAccidentalInput({
    required this.id,
    required this.startTick,
    this.staff = 1,
    this.voice = 1,
    required this.step,
    required this.alter,
    required this.octave,
    this.isPitched = true,
    this.isTieReceiver = false,
  });
}

/// Motor canonico en Dart puro para resolucion de alteraciones conscientes de armadura
/// y estado por compas, siguiendo las reglas de notacion occidental y MusicXML 4.0 (`A2-US-5.2`).
class MeasureAccidentalResolver {
  const MeasureAccidentalResolver._();

  static const List<String> sharpOrder = <String>[
    'F',
    'C',
    'G',
    'D',
    'A',
    'E',
    'B',
  ];

  static const List<String> flatOrder = <String>[
    'B',
    'E',
    'A',
    'D',
    'G',
    'C',
    'F',
  ];

  static final RegExp _asciiNaturalRegExp = RegExp(
    r'^([A-Ga-g]|Do|Re|Mi|Fa|Sol|La|Si)n(-?\d+)?$',
    caseSensitive: false,
  );

  /// Parsea un nombre de nota (SPN, solfeo latino o aleman), normalizando
  /// la convencion ASCII `n` de becuadro (ej. `En5`, `Don4`) antes de delegar en [PitchConverter].
  static SpelledPitch? tryParsePitch(String noteName) {
    final trimmed = noteName.trim();
    if (trimmed.isEmpty || trimmed == '--') return null;

    final direct = PitchConverter.tryParse(trimmed);
    if (direct != null) return direct;

    final match = _asciiNaturalRegExp.firstMatch(trimmed);
    if (match != null) {
      final base = match.group(1)!;
      final octave = match.group(2) ?? '';
      return PitchConverter.tryParse('$base\u266e$octave');
    }
    return null;
  }

  /// Retorna la alteracion implicita de armadura (`-1`, `0`, `+1`) para un grado
  /// diatonico [step] (`A`..`G`) dado [fifths] en `[-7..7]`.
  static int keyAlterForStep(String step, int fifths) {
    final normalized = step.trim().toUpperCase();
    final clamped = fifths.clamp(-7, 7);
    if (clamped > 0) {
      for (int i = 0; i < clamped; i++) {
        if (sharpOrder[i] == normalized) return 1;
      }
    } else if (clamped < 0) {
      for (int i = 0; i < -clamped; i++) {
        if (flatOrder[i] == normalized) return -1;
      }
    }
    return 0;
  }

  /// Convierte un entero `alter` en `[-2..2]` al simbolo canonico de alteracion
  /// esperado por el renderizador SMuFL (`##`, `#`, `n`, `b`, `bb`).
  static String alterToAccidentalSymbol(int alter) {
    if (alter >= 2) return '##';
    if (alter == 1) return '#';
    if (alter <= -2) return 'bb';
    if (alter == -1) return 'b';
    return 'n';
  }

  /// Convierte un entero `alter` en `[-2..2]` al token XSD `<accidental>` de MusicXML 4.0.
  static String alterToMusicXmlName(int alter) {
    if (alter >= 2) return 'double-sharp';
    if (alter == 1) return 'sharp';
    if (alter <= -2) return 'flat-flat';
    if (alter == -1) return 'flat';
    return 'natural';
  }

  /// Calcula de forma determinista el simbolo de alteracion visible (`'#'`, `'b'`, `'n'`,
  /// `'##'`, `'bb'`, o `null` si se suprime) para cada evento de un compas.
  ///
  /// Ordena cronologicamente por `(startTick, staff, voice, octave, step)`,
  /// reiniciando el estado por `(staff, step, octave)` segun [keySignatureFifths].
  /// Las notas receptoras de ligadura (`isTieReceiver == true`) no re-emiten alteracion.
  static Map<int, String?> resolveMeasureAccidentals({
    required List<MeasureAccidentalInput> notes,
    required int keySignatureFifths,
  }) {
    final result = <int, String?>{};
    if (notes.isEmpty) return result;

    final activeAlter = <(int staff, String step, int octave), int>{};
    final ordered = List<MeasureAccidentalInput>.from(notes)
      ..sort((a, b) {
        final tickCmp = a.startTick.compareTo(b.startTick);
        if (tickCmp != 0) return tickCmp;
        final staffCmp = a.staff.compareTo(b.staff);
        if (staffCmp != 0) return staffCmp;
        final voiceCmp = a.voice.compareTo(b.voice);
        if (voiceCmp != 0) return voiceCmp;
        final octCmp = a.octave.compareTo(b.octave);
        if (octCmp != 0) return octCmp;
        return a.step.compareTo(b.step);
      });

    for (final note in ordered) {
      if (!note.isPitched) {
        result[note.id] = null;
        continue;
      }

      if (note.isTieReceiver) {
        result[note.id] = null;
        continue;
      }

      final normalizedStep = note.step.trim().toUpperCase();
      final key = (note.staff, normalizedStep, note.octave);
      final currentAlter =
          activeAlter[key] ??
          keyAlterForStep(normalizedStep, keySignatureFifths);

      if (note.alter != currentAlter) {
        result[note.id] = alterToAccidentalSymbol(note.alter);
        activeAlter[key] = note.alter;
      } else {
        result[note.id] = null;
      }
    }

    return result;
  }
}
