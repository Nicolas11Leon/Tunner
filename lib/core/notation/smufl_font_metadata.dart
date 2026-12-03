import 'dart:convert';

/// Punto bidimensional en unidades de `staffSpace` ($sp$) segun la especificacion SMuFL.
///
/// En el JSON de metadatos SMuFL, `x` crece hacia la derecha y `y` crece hacia arriba (Y-up).
class SmuflPoint {
  final double x;
  final double y;

  const SmuflPoint(this.x, this.y);

  factory SmuflPoint.fromJsonList(List<dynamic> list) {
    final x = list.isNotEmpty && list[0] is num
        ? (list[0] as num).toDouble()
        : 0.0;
    final y = list.length > 1 && list[1] is num
        ? (list[1] as num).toDouble()
        : 0.0;
    return SmuflPoint(x, y);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SmuflPoint &&
          runtimeType == other.runtimeType &&
          x == other.x &&
          y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'SmuflPoint($x, $y)';
}

/// Caja delimitadora de un glifo SMuFL en unidades de `staffSpace` (`bBoxSW` y `bBoxNE`).
class SmuflGlyphBBox {
  final SmuflPoint bBoxNE;
  final SmuflPoint bBoxSW;

  const SmuflGlyphBBox({required this.bBoxNE, required this.bBoxSW});

  factory SmuflGlyphBBox.fromJsonMap(Map<String, dynamic> map) {
    final ne = map['bBoxNE'];
    final sw = map['bBoxSW'];
    return SmuflGlyphBBox(
      bBoxNE: ne is List ? SmuflPoint.fromJsonList(ne) : const SmuflPoint(0, 0),
      bBoxSW: sw is List ? SmuflPoint.fromJsonList(sw) : const SmuflPoint(0, 0),
    );
  }

  double get width => bBoxNE.x - bBoxSW.x;
  double get height => bBoxNE.y - bBoxSW.y;
  double get centerX => (bBoxNE.x + bBoxSW.x) / 2.0;
  double get centerY => (bBoxNE.y + bBoxSW.y) / 2.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SmuflGlyphBBox &&
          runtimeType == other.runtimeType &&
          bBoxNE == other.bBoxNE &&
          bBoxSW == other.bBoxSW;

  @override
  int get hashCode => Object.hash(bBoxNE, bBoxSW);
}

/// Puntos de anclaje tipografico SMuFL de un glifo en unidades de `staffSpace`.
class SmuflGlyphAnchors {
  final SmuflPoint? stemUpSE;
  final SmuflPoint? stemDownNW;
  final SmuflPoint? stemUpNW;
  final SmuflPoint? stemDownSW;
  final SmuflPoint? cutOutNE;
  final SmuflPoint? cutOutNW;
  final SmuflPoint? cutOutSE;
  final SmuflPoint? cutOutSW;
  final Map<String, SmuflPoint> allAnchors;

  const SmuflGlyphAnchors({
    this.stemUpSE,
    this.stemDownNW,
    this.stemUpNW,
    this.stemDownSW,
    this.cutOutNE,
    this.cutOutNW,
    this.cutOutSE,
    this.cutOutSW,
    this.allAnchors = const {},
  });

  factory SmuflGlyphAnchors.fromJsonMap(Map<String, dynamic> map) {
    final parsed = <String, SmuflPoint>{};
    for (final entry in map.entries) {
      if (entry.value is List) {
        parsed[entry.key] = SmuflPoint.fromJsonList(
          entry.value as List<dynamic>,
        );
      }
    }
    return SmuflGlyphAnchors(
      stemUpSE: parsed['stemUpSE'],
      stemDownNW: parsed['stemDownNW'],
      stemUpNW: parsed['stemUpNW'],
      stemDownSW: parsed['stemDownSW'],
      cutOutNE: parsed['cutOutNE'],
      cutOutNW: parsed['cutOutNW'],
      cutOutSE: parsed['cutOutSE'],
      cutOutSW: parsed['cutOutSW'],
      allAnchors: Map.unmodifiable(parsed),
    );
  }
}

/// Valores por defecto de grabado musical definidos por `engravingDefaults` en SMuFL.
///
/// Todas las medidas estan expresadas en multiplos de `staffSpace` ($sp$).
class SmuflEngravingDefaults {
  final double staffLineThickness;
  final double stemThickness;
  final double beamThickness;
  final double beamSpacing;
  final double legerLineThickness;
  final double legerLineExtension;
  final double thinBarlineThickness;
  final double thickBarlineThickness;
  final double thinThickBarlineSeparation;
  final double tieEndpointThickness;
  final double tieMidpointThickness;
  final double slurEndpointThickness;
  final double slurMidpointThickness;

  const SmuflEngravingDefaults({
    this.staffLineThickness = 0.13,
    this.stemThickness = 0.12,
    this.beamThickness = 0.5,
    this.beamSpacing = 0.25,
    this.legerLineThickness = 0.16,
    this.legerLineExtension = 0.4,
    this.thinBarlineThickness = 0.16,
    this.thickBarlineThickness = 0.5,
    this.thinThickBarlineSeparation = 0.4,
    this.tieEndpointThickness = 0.1,
    this.tieMidpointThickness = 0.22,
    this.slurEndpointThickness = 0.1,
    this.slurMidpointThickness = 0.22,
  });

  factory SmuflEngravingDefaults.fromJsonMap(Map<String, dynamic> map) {
    double readDouble(String key, double fallback) {
      final v = map[key];
      return v is num ? v.toDouble() : fallback;
    }

    return SmuflEngravingDefaults(
      staffLineThickness: readDouble('staffLineThickness', 0.13),
      stemThickness: readDouble('stemThickness', 0.12),
      beamThickness: readDouble('beamThickness', 0.5),
      beamSpacing: readDouble('beamSpacing', 0.25),
      legerLineThickness: readDouble('legerLineThickness', 0.16),
      legerLineExtension: readDouble('legerLineExtension', 0.4),
      thinBarlineThickness: readDouble('thinBarlineThickness', 0.16),
      thickBarlineThickness: readDouble('thickBarlineThickness', 0.5),
      thinThickBarlineSeparation: readDouble('thinThickBarlineSeparation', 0.4),
      tieEndpointThickness: readDouble('tieEndpointThickness', 0.1),
      tieMidpointThickness: readDouble('tieMidpointThickness', 0.22),
      slurEndpointThickness: readDouble('slurEndpointThickness', 0.1),
      slurMidpointThickness: readDouble('slurMidpointThickness', 0.22),
    );
  }
}

/// Modelo inmutable de metadatos metricos de una fuente SMuFL (ej. `bravura_metadata.json`).
///
/// Contiene cajas delimitadoras (`glyphBBoxes`), anchos de avance (`glyphAdvanceWidths`),
/// puntos de anclaje (`glyphsWithAnchors`) y parametros globales de grabado (`engravingDefaults`).
class SmuflFontMetadata {
  final String fontName;
  final String fontVersion;
  final SmuflEngravingDefaults engravingDefaults;
  final Map<String, SmuflGlyphBBox> glyphBBoxes;
  final Map<String, double> glyphAdvanceWidths;
  final Map<String, SmuflGlyphAnchors> glyphsWithAnchors;

  const SmuflFontMetadata({
    required this.fontName,
    required this.fontVersion,
    required this.engravingDefaults,
    required this.glyphBBoxes,
    required this.glyphAdvanceWidths,
    required this.glyphsWithAnchors,
  });

  /// Deserializa un documento JSON oficial de metadatos SMuFL.
  factory SmuflFontMetadata.fromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('SMuFL metadata root must be a JSON object');
    }
    return SmuflFontMetadata.fromJsonMap(decoded);
  }

  /// Deserializa un mapa JSON ya decodificado de metadatos SMuFL.
  factory SmuflFontMetadata.fromJsonMap(Map<String, dynamic> map) {
    final defaultsMap = map['engravingDefaults'];
    final engraving = defaultsMap is Map<String, dynamic>
        ? SmuflEngravingDefaults.fromJsonMap(defaultsMap)
        : const SmuflEngravingDefaults();

    final bboxes = <String, SmuflGlyphBBox>{};
    final rawBBoxes = map['glyphBBoxes'];
    if (rawBBoxes is Map<String, dynamic>) {
      for (final entry in rawBBoxes.entries) {
        if (entry.value is Map<String, dynamic>) {
          bboxes[entry.key] = SmuflGlyphBBox.fromJsonMap(
            entry.value as Map<String, dynamic>,
          );
        }
      }
    }

    final advances = <String, double>{};
    final rawAdvances = map['glyphAdvanceWidths'];
    if (rawAdvances is Map<String, dynamic>) {
      for (final entry in rawAdvances.entries) {
        if (entry.value is num) {
          advances[entry.key] = (entry.value as num).toDouble();
        }
      }
    }

    final anchors = <String, SmuflGlyphAnchors>{};
    final rawAnchors = map['glyphsWithAnchors'];
    if (rawAnchors is Map<String, dynamic>) {
      for (final entry in rawAnchors.entries) {
        if (entry.value is Map<String, dynamic>) {
          anchors[entry.key] = SmuflGlyphAnchors.fromJsonMap(
            entry.value as Map<String, dynamic>,
          );
        }
      }
    }

    return SmuflFontMetadata(
      fontName: map['fontName'] is String
          ? map['fontName'] as String
          : 'Bravura',
      fontVersion: map['fontVersion'] is String
          ? map['fontVersion'] as String
          : '1.482',
      engravingDefaults: engraving,
      glyphBBoxes: Map.unmodifiable(bboxes),
      glyphAdvanceWidths: Map.unmodifiable(advances),
      glyphsWithAnchors: Map.unmodifiable(anchors),
    );
  }

  /// Retorna la caja delimitadora para [glyphName], si esta disponible.
  SmuflGlyphBBox? bboxFor(String glyphName) => glyphBBoxes[glyphName];

  /// Retorna el ancho de avance para [glyphName] en unidades de `staffSpace`.
  double? advanceWidthFor(String glyphName) => glyphAdvanceWidths[glyphName];

  /// Retorna los puntos de anclaje definidos para [glyphName], si existen.
  SmuflGlyphAnchors? anchorsFor(String glyphName) =>
      glyphsWithAnchors[glyphName];

  /// Calcula el desplazamiento del anclaje `stemUpSE` en coordenadas Canvas (Y-down),
  /// expresado en unidades de `staffSpace`.
  ///
  /// Si [centeredHorizontally] es verdadero, la coordenada X es relativa al centro
  /// horizontal de `glyphBBoxes[glyphName]`.
  SmuflPoint? stemUpAnchorOffset(
    String glyphName, {
    bool centeredHorizontally = true,
  }) {
    final anchor = glyphsWithAnchors[glyphName]?.stemUpSE;
    if (anchor == null) return null;
    final bbox = glyphBBoxes[glyphName];
    final refX = (centeredHorizontally && bbox != null) ? bbox.centerX : 0.0;
    return SmuflPoint(anchor.x - refX, -anchor.y);
  }

  /// Calcula el desplazamiento del anclaje `stemDownNW` en coordenadas Canvas (Y-down),
  /// expresado en unidades de `staffSpace`.
  SmuflPoint? stemDownAnchorOffset(
    String glyphName, {
    bool centeredHorizontally = true,
  }) {
    final anchor = glyphsWithAnchors[glyphName]?.stemDownNW;
    if (anchor == null) return null;
    final bbox = glyphBBoxes[glyphName];
    final refX = (centeredHorizontally && bbox != null) ? bbox.centerX : 0.0;
    return SmuflPoint(anchor.x - refX, -anchor.y);
  }

  /// Calcula el desplazamiento del anclaje de corchete (`stemUpNW` o `stemDownSW`)
  /// en coordenadas Canvas (Y-down), expresado en unidades de `staffSpace`.
  SmuflPoint? flagStemAnchorOffset(String glyphName, {required bool isUp}) {
    final anchors = glyphsWithAnchors[glyphName];
    if (anchors == null) return null;
    final point = isUp ? anchors.stemUpNW : anchors.stemDownSW;
    if (point == null) return null;
    return SmuflPoint(point.x, -point.y);
  }

  /// Metadatos sincronos de respaldo extraidos exactamente de `assets/fonts/bravura_metadata.json`
  /// (Bravura 1.482) para garantizar renderizado determinista antes de completar I/O asincrono.
  static const SmuflFontMetadata bravuraFallback = SmuflFontMetadata(
    fontName: 'Bravura',
    fontVersion: '1.482',
    engravingDefaults: SmuflEngravingDefaults(),
    glyphBBoxes: {
      'gClef': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(2.684, 4.392),
        bBoxSW: SmuflPoint(0.0, -2.632),
      ),
      'gClef8va': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(2.684, 5.28),
        bBoxSW: SmuflPoint(0.0, -2.632),
      ),
      'gClef8vb': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(2.684, 4.392),
        bBoxSW: SmuflPoint(0.0, -3.512),
      ),
      'fClef': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(2.736, 1.048),
        bBoxSW: SmuflPoint(-0.02, -2.54),
      ),
      'cClef': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(2.796, 2.024),
        bBoxSW: SmuflPoint(0.0, -2.024),
      ),
      'noteheadWhole': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.688, 0.5),
        bBoxSW: SmuflPoint(0.0, -0.5),
      ),
      'noteheadHalf': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.18, 0.5),
        bBoxSW: SmuflPoint(0.0, -0.5),
      ),
      'noteheadBlack': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.18, 0.5),
        bBoxSW: SmuflPoint(0.0, -0.5),
      ),
      'augmentationDot': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(0.4, 0.2),
        bBoxSW: SmuflPoint(0.0, -0.2),
      ),
      'flag8thUp': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.056, 0.036),
        bBoxSW: SmuflPoint(0.0, -3.24),
      ),
      'flag8thDown': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.224, 3.232),
        bBoxSW: SmuflPoint(0.0, -0.056),
      ),
      'flag16thUp': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.116, 0.008),
        bBoxSW: SmuflPoint(0.0, -3.252),
      ),
      'flag16thDown': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.164, 3.248026),
        bBoxSW: SmuflPoint(0.0, -0.036),
      ),
      'flag32ndUp': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.044, 0.596),
        bBoxSW: SmuflPoint(0.0, -3.248),
      ),
      'flag32ndDown': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.092, 3.248),
        bBoxSW: SmuflPoint(0.0, -0.688),
      ),
      'flag64thUp': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.044, 1.388),
        bBoxSW: SmuflPoint(0.0, -3.248),
      ),
      'flag64thDown': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.092, 3.248),
        bBoxSW: SmuflPoint(0.0, -1.504),
      ),
      'accidentalFlat': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(0.904, 1.756),
        bBoxSW: SmuflPoint(0.0, -0.7),
      ),
      'accidentalNatural': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(0.672, 1.364),
        bBoxSW: SmuflPoint(0.0, -1.34),
      ),
      'accidentalSharp': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(0.996, 1.4),
        bBoxSW: SmuflPoint(0.0, -1.392),
      ),
      'accidentalDoubleSharp': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(0.988, 0.508),
        bBoxSW: SmuflPoint(0.0, -0.5),
      ),
      'accidentalDoubleFlat': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.644, 1.748),
        bBoxSW: SmuflPoint(0.0, -0.7),
      ),
      'restWhole': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.128, 0.036),
        bBoxSW: SmuflPoint(0.0, -0.54),
      ),
      'restHalf': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.128, 0.568),
        bBoxSW: SmuflPoint(0.0, -0.008),
      ),
      'restQuarter': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.08, 1.492),
        bBoxSW: SmuflPoint(0.004, -1.5),
      ),
      'rest8th': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(0.988, 0.696),
        bBoxSW: SmuflPoint(0.0, -1.004),
      ),
      'rest16th': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.28, 0.716),
        bBoxSW: SmuflPoint(0.0, -2.0),
      ),
      'rest32nd': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.452, 1.704),
        bBoxSW: SmuflPoint(0.0, -2.0),
      ),
      'rest64th': SmuflGlyphBBox(
        bBoxNE: SmuflPoint(1.692, 1.72),
        bBoxSW: SmuflPoint(0.0, -3.012),
      ),
    },
    glyphAdvanceWidths: {
      'gClef': 2.684,
      'gClef8va': 2.684,
      'gClef8vb': 2.656,
      'fClef': 2.736,
      'cClef': 2.796,
      'noteheadWhole': 1.688,
      'noteheadHalf': 1.18,
      'noteheadBlack': 1.18,
      'augmentationDot': 0.4,
      'flag8thUp': 1.056,
      'flag8thDown': 1.224,
      'flag16thUp': 1.116,
      'flag16thDown': 1.168,
      'flag32ndUp': 1.048,
      'flag32ndDown': 1.096,
      'flag64thUp': 1.048,
      'flag64thDown': 1.1,
      'accidentalFlat': 0.904,
      'accidentalNatural': 0.672,
      'accidentalSharp': 0.996,
      'accidentalDoubleSharp': 1.0,
      'accidentalDoubleFlat': 1.652,
      'restWhole': 1.132,
      'restHalf': 1.132,
      'restQuarter': 1.08,
      'rest8th': 1.0,
      'rest16th': 1.28,
      'rest32nd': 1.452,
      'rest64th': 1.696,
    },
    glyphsWithAnchors: {
      'noteheadWhole': SmuflGlyphAnchors(
        cutOutNW: SmuflPoint(0.172, 0.332),
        cutOutSE: SmuflPoint(1.532, -0.364),
      ),
      'noteheadHalf': SmuflGlyphAnchors(
        stemUpSE: SmuflPoint(1.18, 0.168),
        stemDownNW: SmuflPoint(0.0, -0.168),
        cutOutNW: SmuflPoint(0.204, 0.296),
        cutOutSE: SmuflPoint(0.98, -0.3),
      ),
      'noteheadBlack': SmuflGlyphAnchors(
        stemUpSE: SmuflPoint(1.18, 0.168),
        stemDownNW: SmuflPoint(0.0, -0.168),
        cutOutNW: SmuflPoint(0.208, 0.3),
        cutOutSE: SmuflPoint(0.94, -0.296),
      ),
      'flag8thUp': SmuflGlyphAnchors(stemUpNW: SmuflPoint(0.0, -0.04)),
      'flag8thDown': SmuflGlyphAnchors(stemDownSW: SmuflPoint(0.0, 0.132)),
      'flag16thUp': SmuflGlyphAnchors(stemUpNW: SmuflPoint(0.0, -0.088)),
      'flag16thDown': SmuflGlyphAnchors(stemDownSW: SmuflPoint(0.0, 0.128)),
      'flag32ndUp': SmuflGlyphAnchors(stemUpNW: SmuflPoint(0.0, 0.376)),
      'flag32ndDown': SmuflGlyphAnchors(stemDownSW: SmuflPoint(0.0, -0.448)),
      'flag64thUp': SmuflGlyphAnchors(stemUpNW: SmuflPoint(0.0, 1.172)),
      'flag64thDown': SmuflGlyphAnchors(stemDownSW: SmuflPoint(0.0, -1.244)),
    },
  );
}
