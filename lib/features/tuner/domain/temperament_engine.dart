import 'dart:math' as math;

/// Entidad inmutable que modela un sistema de temperamento musical.
class MusicalTemperament {
  final String id;
  final String name;
  final String historicalEra;
  final String description;

  /// Lista de 12 desviaciones en cents relativas al Temperamento Igual (12-EDO),
  /// ordenadas cromáticamente a partir de la tónica (índice 0 a 11).
  final List<double> centsOffsets;

  const MusicalTemperament({
    required this.id,
    required this.name,
    required this.historicalEra,
    required this.description,
    required this.centsOffsets,
  });
}

/// Motor determinista de cálculo de afinación de temperamentos históricos y microtonales.
///
/// Todas las operaciones son puras en Dart, con complejidad temporal O(1)
/// y sin asignaciones innecesarias de memoria en bucles de audio.
class TemperamentEngine {
  /// Default explícito y único para [anchorA4] en análisis en vivo y offline.
  ///
  /// Cuando es `false`, C4 se mantiene en su referencia 12-EDO relativa a `a4Ref`
  /// y cada grado (incluido A4) refleja su desviación histórica respecto a la tónica;
  /// los llamadores que requieran anclar el diapasón A4 a `a4Ref` deben pasar `anchorA4: true`.
  static const bool defaultAnchorA4 = false;

  const TemperamentEngine();

  // Nombres estándar de notas cromáticas (base Do = 0)
  static const List<String> chromaticNoteNames = [
    'Do',
    'Do#',
    'Re',
    'Mib',
    'Mi',
    'Fa',
    'Fa#',
    'Sol',
    'Sol#',
    'La',
    'Sib',
    'Si',
  ];

  static const List<String> chromaticNoteNamesEnglish = [
    'C',
    'C#',
    'D',
    'Eb',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'Bb',
    'B',
  ];

  /// Colección canónica de los 11 temperamentos de conservatorio y música antigua.
  static const List<MusicalTemperament> allTemperaments = [
    MusicalTemperament(
      id: 'equal',
      name: 'Temperamento Igual (12-EDO)',
      historicalEra: 'Siglo XIX - Contemporáneo',
      description:
          'Estándar moderno: 12 semitonos exactamente iguales de 100 cents.',
      centsOffsets: [
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
      ],
    ),
    MusicalTemperament(
      id: 'pythagorean',
      name: 'Pitagórico (Pythagorean)',
      historicalEra: 'Antigua Grecia & Medieval',
      description:
          'Basado en quintas puras 3:2 (701.96 cents). Terceras mayores muy abiertas (407.8 cents).',
      centsOffsets: [
        0.0,
        -9.78,
        3.91,
        -5.87,
        7.82,
        -1.96,
        11.73,
        1.96,
        -7.82,
        5.87,
        -3.91,
        9.78,
      ],
    ),
    MusicalTemperament(
      id: 'just_intonation',
      name: 'Entonación Justa (5-Limit Just)',
      historicalEra: 'Renacimiento & Coros',
      description:
          'Terceras mayores puras 5:4 (386.31 cents) y quintas 3:2. Máxima consonancia sin batimento.',
      centsOffsets: [
        0.0,
        11.73,
        3.91,
        15.64,
        -13.69,
        -1.96,
        -9.78,
        1.96,
        13.69,
        -15.64,
        -3.91,
        -11.73,
      ],
    ),
    MusicalTemperament(
      id: 'meantone_quarter',
      name: 'Mesotónico 1/4 de Coma (Aron 1523)',
      historicalEra: 'Renacimiento & Primer Barroco',
      description:
          'Terceras mayores acústicamente puras; quintas reducidas en 1/4 de coma sintónica.',
      centsOffsets: [
        0.0,
        -23.95,
        -6.84,
        10.26,
        -13.69,
        3.42,
        -20.53,
        -3.42,
        -27.37,
        -10.26,
        6.84,
        -17.11,
      ],
    ),
    MusicalTemperament(
      id: 'werckmeister_iii',
      name: 'Werckmeister III (1691)',
      historicalEra: 'Barroco Tardío (J.S. Bach)',
      description:
          'Buen temperamento clásico: divide la coma pitagórica P ~ 23.46 cents en cuatro quintas estratégicas (C-G, G-D, D-A, A-E) reducidas en P/4 ~ 5.87 cents (Fuente: Musicalische Temperatur, Andreas Werckmeister, 1691 / Barbour 1951).',
      centsOffsets: [
        0.0,
        -9.78,
        -7.82,
        -5.87,
        -9.78,
        -1.96,
        -11.73,
        -3.91,
        -7.82,
        -11.73,
        -3.91,
        -7.82,
      ],
    ),
    MusicalTemperament(
      id: 'kirnberger_iii',
      name: 'Kirnberger III (1779)',
      historicalEra: 'Clasicismo Temprano',
      description:
          'Combina terceras puras sobre la tónica con distribución mesotónica suave.',
      centsOffsets: [
        0.0,
        -9.78,
        -6.84,
        -5.87,
        -13.69,
        -1.96,
        -9.78,
        -3.42,
        -7.82,
        -10.26,
        -3.91,
        -11.73,
      ],
    ),
    MusicalTemperament(
      id: 'vallotti',
      name: 'Vallotti (1779)',
      historicalEra: 'Barroco Italiano & Música Antigua',
      description:
          'Seis quintas atemperadas en 1/6 de coma y seis quintas puras. El estándar de interpretación histórica.',
      centsOffsets: [
        0.0,
        -5.87,
        -3.91,
        -1.96,
        -7.82,
        1.96,
        -7.82,
        -1.96,
        -3.91,
        -5.87,
        0.0,
        -9.78,
      ],
    ),
    MusicalTemperament(
      id: 'young_ii',
      name: 'Young II (1800)',
      historicalEra: 'Transición Clásica & Romántica',
      description:
          'Progresión gradual de color tonal hacia todas las tonalidades mayores y menores.',
      centsOffsets: [
        0.0,
        -9.78,
        -3.91,
        -5.87,
        -7.82,
        -1.96,
        -11.73,
        -1.96,
        -7.82,
        -5.87,
        -3.91,
        -9.78,
      ],
    ),
    MusicalTemperament(
      id: 'werckmeister_iv',
      name: 'Werckmeister IV (1691)',
      historicalEra: 'Barroco Temprano / Monocordio',
      description:
          'Segunda afinacion correcta (Andere Richtige Art, num. IV en Barbour 1951; fuente primaria: Andreas Werckmeister, Musicalische Temperatur, Quedlinburg, 1691, pp. 78-79): cinco quintas estrechadas en 1/3 de coma pitagorica (C-G, D-A, E-B, F#-C#, Bb-F) y dos quintas ensanchadas en 1/3 de coma (G#-Eb, Eb-Bb), sin mezclar con el Septenarius (num. VI, razones del monocordio de 196 partes).',
      centsOffsets: [
        0.0,
        -7.82,
        -3.91,
        -5.87,
        -7.82,
        5.87,
        -1.96,
        -5.87,
        -7.82,
        -11.73,
        3.91,
        -13.69,
      ],
    ),
    MusicalTemperament(
      id: 'kirnberger_i',
      name: 'Kirnberger I (1771)',
      historicalEra: 'Barroco Tardío / Teórico Bach',
      description:
          'Conserva la tercera mayor C-E acusticamente pura (5:4) concentrando la coma sintonica en D-A.',
      centsOffsets: [
        0.0,
        -9.78,
        3.91,
        -5.87,
        -13.69,
        -1.96,
        -9.78,
        1.96,
        -7.82,
        -15.64,
        -3.91,
        -11.73,
      ],
    ),
    MusicalTemperament(
      id: 'neidhardt_1724',
      name: 'Neidhardt (1724, Grosse Stadt)',
      historicalEra: 'Barroco de Catedral / Órgano',
      description:
          'Temperamento circulante para grandes organos de iglesia con quintas atemperadas en 1/6 y 1/12 de coma.',
      centsOffsets: [
        0.0,
        -7.82,
        -3.91,
        -3.91,
        -7.82,
        1.96,
        -9.78,
        -1.96,
        -5.87,
        -5.87,
        0.0,
        -7.82,
      ],
    ),
  ];

  /// Obtiene un temperamento por su ID o retorna `null` si no existe.
  static MusicalTemperament? tryGetById(String id) {
    for (final t in allTemperaments) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Obtiene un temperamento por su ID, o retorna el Temperamento Igual por defecto.
  static MusicalTemperament getById(String id) {
    return tryGetById(id) ?? allTemperaments.first;
  }

  /// Instancia canónica del Temperamento Igual (12-EDO).
  static MusicalTemperament get equalTemperament => allTemperaments[0];

  /// Instancia canónica de Entonación Justa (5-Limit Just).
  static MusicalTemperament get justIntonation => allTemperaments[2];

  /// Instancia canónica de Werckmeister III (1691).
  static MusicalTemperament get werckmeisterIII => getById('werckmeister_iii');

  /// Instancia canónica de Vallotti (1779).
  static MusicalTemperament get vallotti => getById('vallotti');

  /// Instancia canónica de Young II (1800).
  static MusicalTemperament get youngII => getById('young_ii');

  /// Instancia canónica de Werckmeister IV (Septenarius).
  static MusicalTemperament get werckmeisterIV => getById('werckmeister_iv');

  /// Instancia canónica de Kirnberger I.
  static MusicalTemperament get kirnbergerI => getById('kirnberger_i');

  /// Instancia canónica de Neidhardt (1724).
  static MusicalTemperament get neidhardt1724 => getById('neidhardt_1724');

  /// Calcula la desviación en cents de una nota cromática específica según el temperamento
  /// y la nota raíz o tónica seleccionada.
  ///
  /// [noteIndex]: Grado cromático absoluto (0 = Do, 1 = Do#, ..., 9 = La, ..., 11 = Si).
  /// [rootKey]: Tónica fundamental de la escala (0 = Do, 2 = Re, etc.).
  double getCentsOffset({
    required int noteIndex,
    required MusicalTemperament temperament,
    int rootKey = 0,
  }) {
    final normalizedNote = (noteIndex % 12 + 12) % 12;
    final normalizedRoot = (rootKey % 12 + 12) % 12;
    final degreeFromRoot = (normalizedNote - normalizedRoot + 12) % 12;
    return temperament.centsOffsets[degreeFromRoot];
  }

  /// Calcula la frecuencia objetivo exacta en Hz para una nota en un temperamento dado.
  ///
  /// [midiNumber]: Número MIDI de la nota (e.g. 69 = A4 = 440 Hz en afinación estándar).
  /// [a4Ref]: Frecuencia de concierto de calibración para A4 (e.g. 440.0, 442.0, 415.0).
  /// [temperament]: Sistema de temperamento.
  /// [rootKey]: Tónica del temperamento (0 = Do).
  /// [anchorA4]: Cuando es `true`, ancla la escala para que A4 sea idéntico a [a4Ref] preservando todos los intervalos internos.
  double getTargetFrequency({
    required int midiNumber,
    required MusicalTemperament temperament,
    double a4Ref = 440.0,
    int rootKey = 0,
    bool anchorA4 = defaultAnchorA4,
  }) {
    // 1. Frecuencia base en Temperamento Igual 12-EDO:
    // f_equal = a4Ref * 2^((midiNumber - 69) / 12)
    final equalFrequency = a4Ref * math.pow(2.0, (midiNumber - 69) / 12.0);

    // 2. Desviación en cents en función de la tónica:
    final noteIndex = midiNumber % 12;
    var centsOffset = getCentsOffset(
      noteIndex: noteIndex,
      temperament: temperament,
      rootKey: rootKey,
    );

    // Si anchorA4 está activo, se calibra la escala completa para que A4 (grado 9)
    // coincida exactamente con a4Ref (0 cents de desviación en A4):
    if (anchorA4) {
      final a4Offset = getCentsOffset(
        noteIndex: 9,
        temperament: temperament,
        rootKey: rootKey,
      );
      centsOffset -= a4Offset;
    }

    // 3. Modulación por factor cents: f_target = f_equal * 2^(centsOffset / 1200)
    return equalFrequency * math.pow(2.0, centsOffset / 1200.0);
  }

  /// Calcula la desviación en cents de una frecuencia acústica detectada contra
  /// la frecuencia objetivo del temperamento:
  ///
  /// cents = 1200 * log2(detectedFrequency / targetFrequency)
  double calculateCentsDeviation({
    required double detectedFrequency,
    required double targetFrequency,
  }) {
    if (detectedFrequency <= 0 || targetFrequency <= 0) return 0.0;
    return 1200.0 * (math.log(detectedFrequency / targetFrequency) / math.ln2);
  }
}
