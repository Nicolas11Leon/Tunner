/// Correspondencia cromática entre teclado QWERTY y notas MIDI.
class VirtualLessonKeys {
  const VirtualLessonKeys._();
  static const keyLabels = [
    'a',
    'w',
    's',
    'e',
    'd',
    'f',
    't',
    'g',
    'y',
    'h',
    'u',
    'j',
    'k',
  ];
  static const noteLabels = [
    'Do',
    'Do♯',
    'Re',
    'Re♯',
    'Mi',
    'Fa',
    'Fa♯',
    'Sol',
    'Sol♯',
    'La',
    'La♯',
    'Si',
    'Do',
  ];
  static const blackOffsets = {1, 3, 6, 8, 10};
  static int? midiFor(int octave, int offset) {
    if (octave < -1 || octave > 8 || offset < 0 || offset >= keyLabels.length) {
      return null;
    }
    final midi = (octave + 1) * 12 + offset;
    return midi <= 127 ? midi : null;
  }

  static int? offsetForKey(String key) {
    final index = keyLabels.indexOf(key.toLowerCase());
    return index < 0 ? null : index;
  }
}
