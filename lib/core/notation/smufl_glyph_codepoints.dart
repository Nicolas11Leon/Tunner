/// Catalogo canonico de puntos de codigo Unicode W3C SMuFL 1.4.
///
/// Todos los valores corresponden al bloque Private Use Area (U+E000..U+F8FF)
/// definido por el estandar Standard Music Font Layout y soportado por Bravura.
class SmuflGlyphCodepoints {
  const SmuflGlyphCodepoints._();

  // Claves (Clefs)
  static const int gClef = 0xE050;
  static const int gClef8vb = 0xE052;
  static const int gClef8va = 0xE053;
  static const int cClef = 0xE05C;
  static const int fClef = 0xE062;

  // Cifras de compas (Time signatures)
  static const int timeSig0 = 0xE080;
  static const int timeSig1 = 0xE081;
  static const int timeSig2 = 0xE082;
  static const int timeSig3 = 0xE083;
  static const int timeSig4 = 0xE084;
  static const int timeSig5 = 0xE085;
  static const int timeSig6 = 0xE086;
  static const int timeSig7 = 0xE087;
  static const int timeSig8 = 0xE088;
  static const int timeSig9 = 0xE089;
  static const int timeSigCommon = 0xE08A;
  static const int timeSigCutCommon = 0xE08B;

  // Cabezas de nota (Noteheads)
  static const int noteheadWhole = 0xE0A2;
  static const int noteheadHalf = 0xE0A3;
  static const int noteheadBlack = 0xE0A4;

  // Puntillo de aumentacion
  static const int augmentationDot = 0xE1E7;

  // Corchetes (Flags)
  static const int flag8thUp = 0xE240;
  static const int flag8thDown = 0xE241;
  static const int flag16thUp = 0xE242;
  static const int flag16thDown = 0xE243;
  static const int flag32ndUp = 0xE244;
  static const int flag32ndDown = 0xE245;
  static const int flag64thUp = 0xE246;
  static const int flag64thDown = 0xE247;

  // Alteraciones (Accidentals)
  static const int accidentalFlat = 0xE260;
  static const int accidentalNatural = 0xE261;
  static const int accidentalSharp = 0xE262;
  static const int accidentalDoubleSharp = 0xE263;
  static const int accidentalDoubleFlat = 0xE264;

  // Silencios (Rests)
  static const int restWhole = 0xE4E3;
  static const int restHalf = 0xE4E4;
  static const int restQuarter = 0xE4E5;
  static const int rest8th = 0xE4E6;
  static const int rest16th = 0xE4E7;
  static const int rest32nd = 0xE4E8;
  static const int rest64th = 0xE4E9;

  /// Mapeo canonico de nombre de glifo SMuFL a su codepoint Unicode.
  static const Map<String, int> nameToCodepoint = {
    'gClef': gClef,
    'gClef8vb': gClef8vb,
    'gClef8va': gClef8va,
    'cClef': cClef,
    'fClef': fClef,
    'timeSig0': timeSig0,
    'timeSig1': timeSig1,
    'timeSig2': timeSig2,
    'timeSig3': timeSig3,
    'timeSig4': timeSig4,
    'timeSig5': timeSig5,
    'timeSig6': timeSig6,
    'timeSig7': timeSig7,
    'timeSig8': timeSig8,
    'timeSig9': timeSig9,
    'timeSigCommon': timeSigCommon,
    'timeSigCutCommon': timeSigCutCommon,
    'noteheadWhole': noteheadWhole,
    'noteheadHalf': noteheadHalf,
    'noteheadBlack': noteheadBlack,
    'augmentationDot': augmentationDot,
    'flag8thUp': flag8thUp,
    'flag8thDown': flag8thDown,
    'flag16thUp': flag16thUp,
    'flag16thDown': flag16thDown,
    'flag32ndUp': flag32ndUp,
    'flag32ndDown': flag32ndDown,
    'flag64thUp': flag64thUp,
    'flag64thDown': flag64thDown,
    'accidentalFlat': accidentalFlat,
    'accidentalNatural': accidentalNatural,
    'accidentalSharp': accidentalSharp,
    'accidentalDoubleSharp': accidentalDoubleSharp,
    'accidentalDoubleFlat': accidentalDoubleFlat,
    'restWhole': restWhole,
    'restHalf': restHalf,
    'restQuarter': restQuarter,
    'rest8th': rest8th,
    'rest16th': rest16th,
    'rest32nd': rest32nd,
    'rest64th': rest64th,
  };

  /// Mapeo inverso de codepoint Unicode a nombre de glifo SMuFL.
  static final Map<int, String> codepointToName = {
    for (final entry in nameToCodepoint.entries) entry.value: entry.key,
  };

  /// Convierte un codepoint SMuFL en su cadena UTF-16 lista para renderizado.
  static String glyphChar(int codepoint) => String.fromCharCode(codepoint);

  /// Obtiene el nombre canonico SMuFL asociado a [codepoint], si existe en el catalogo base.
  static String? glyphNameForCodepoint(int codepoint) =>
      codepointToName[codepoint];

  /// Obtiene el codepoint canonico SMuFL asociado a [glyphName], si existe en el catalogo base.
  static int? codepointForGlyphName(String glyphName) =>
      nameToCodepoint[glyphName];
}
