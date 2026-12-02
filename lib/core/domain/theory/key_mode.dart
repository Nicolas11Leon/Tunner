/// Modos diatonicos y variantes menores canonicas para [KeyChange], [Key] y [Scale].
///
/// Pure Dart: cero dependencias de Flutter, UI, `dart:io` o plugins externos.
enum KeyMode {
  major,
  minor,
  dorian,
  phrygian,
  lydian,
  mixolydian,
  locrian,
  harmonicMinor,
  melodicMinor;

  /// Alias canonico del modo jonico (`major`).
  static const KeyMode ionian = major;

  /// Alias canonico del modo eolico (`minor`).
  static const KeyMode aeolian = minor;
}

/// Extension teorica sobre [KeyMode] para obtener desplazamientos de semitonos
/// e indice de quintas respecto al modo mayor (jonico).
extension KeyModeTheoryExtension on KeyMode {
  /// Desplazamientos en semitonos desde la tonica para los 7 grados de la escala.
  List<int> get semitoneOffsets => switch (this) {
    KeyMode.major => const <int>[0, 2, 4, 5, 7, 9, 11],
    KeyMode.dorian => const <int>[0, 2, 3, 5, 7, 9, 10],
    KeyMode.phrygian => const <int>[0, 1, 3, 5, 7, 8, 10],
    KeyMode.lydian => const <int>[0, 2, 4, 6, 7, 9, 11],
    KeyMode.mixolydian => const <int>[0, 2, 4, 5, 7, 9, 10],
    KeyMode.minor => const <int>[0, 2, 3, 5, 7, 8, 10],
    KeyMode.locrian => const <int>[0, 1, 3, 5, 6, 8, 10],
    KeyMode.harmonicMinor => const <int>[0, 2, 3, 5, 7, 8, 11],
    KeyMode.melodicMinor => const <int>[0, 2, 3, 5, 7, 9, 11],
  };

  /// Desplazamiento $\Delta_5$ sobre la linea de quintas respecto al modo mayor:
  /// $\text{fifths}(\text{tonic}, \text{mode}) = q(\text{tonic}) + \Delta_5(\text{mode})$.
  ///
  /// Las variantes menor armonica y menor melodica comparten armadura con la
  /// menor natural ($\Delta_5 = -3$); sus grados elevados son alteraciones accidentales.
  int get fifthsOffset => switch (this) {
    KeyMode.lydian => 1,
    KeyMode.major => 0,
    KeyMode.mixolydian => -1,
    KeyMode.dorian => -2,
    KeyMode.minor => -3,
    KeyMode.phrygian => -4,
    KeyMode.locrian => -5,
    KeyMode.harmonicMinor => -3,
    KeyMode.melodicMinor => -3,
  };
}
