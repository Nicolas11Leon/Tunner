import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/domain/theory/theory.dart';
import '../../../../core/notation/smufl_font_metadata.dart';
import '../../../../core/notation/smufl_glyph_codepoints.dart';
import 'bravura_font_loader.dart';

/// Registro de un glifo SMuFL renderizado en un `Canvas` mediante tipografia Bravura.
class SmuflRenderedGlyphRecord {
  final int codepoint;
  final String? glyphName;
  final String fontFamily;
  final double fontSize;
  final Offset anchorOrigin;
  final Offset paintOffset;

  const SmuflRenderedGlyphRecord({
    required this.codepoint,
    required this.glyphName,
    required this.fontFamily,
    required this.fontSize,
    required this.anchorOrigin,
    required this.paintOffset,
  });
}

/// Callback opcional para observar glifos SMuFL emitidos durante un ciclo de pintura.
typedef SmuflGlyphRenderCallback =
    void Function(SmuflRenderedGlyphRecord record);

class _SmuflPainterCacheKey {
  final int codepoint;
  final String fontFamily;
  final double staffSpace;
  final int colorValue;
  final int fontLoadEpoch;

  const _SmuflPainterCacheKey(
    this.codepoint,
    this.fontFamily,
    this.staffSpace,
    this.colorValue,
    this.fontLoadEpoch,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _SmuflPainterCacheKey &&
          runtimeType == other.runtimeType &&
          codepoint == other.codepoint &&
          fontFamily == other.fontFamily &&
          staffSpace == other.staffSpace &&
          colorValue == other.colorValue &&
          fontLoadEpoch == other.fontLoadEpoch;

  @override
  int get hashCode =>
      Object.hash(codepoint, fontFamily, staffSpace, colorValue, fontLoadEpoch);
}

/// Motor tipografico SMuFL (Standard Music Font Layout) respaldado por la fuente oficial
/// **Bravura** (`Bravura.otf`) y sus metadatos metricos (`bravura_metadata.json`).
///
/// Todas las dimensiones y anclajes se derivan de [staffSpace] ($sp$) siguiendo la escala
/// canonica SMuFL donde $1\text{ em} = 4 \cdot \text{staffSpace}$.
class SmuflGlyphPathEngine {
  static const String defaultFontFamily = BravuraFontLoader.fontFamily;

  /// Relacion canonica SMuFL: 1 em corresponde exactamente a la altura de 4 espacios del pentagrama.
  static const double smuflEmToStaffSpaceRatio = 4.0;

  /// Longitud estandar de una plica musical segun reglas de grabado clasico (3.5 espacios).
  static const double defaultStemLengthSpaces = 3.5;

  // Alias retrocompatibles hacia el catalogo canonico W3C SMuFL 1.4.
  static const int codepointGClef = SmuflGlyphCodepoints.gClef;
  static const int codepointGClef8va = SmuflGlyphCodepoints.gClef8va;
  static const int codepointFClef = SmuflGlyphCodepoints.fClef;
  static const int codepointCClef = SmuflGlyphCodepoints.cClef;
  static const int codepointNoteheadWhole = SmuflGlyphCodepoints.noteheadWhole;
  static const int codepointNoteheadHalf = SmuflGlyphCodepoints.noteheadHalf;
  static const int codepointNoteheadBlack = SmuflGlyphCodepoints.noteheadBlack;
  static const int codepointAugmentationDot =
      SmuflGlyphCodepoints.augmentationDot;
  static const int codepointFlag8thUp = SmuflGlyphCodepoints.flag8thUp;
  static const int codepointFlag8thDown = SmuflGlyphCodepoints.flag8thDown;
  static const int codepointFlag16thUp = SmuflGlyphCodepoints.flag16thUp;
  static const int codepointFlag16thDown = SmuflGlyphCodepoints.flag16thDown;
  static const int codepointFlag32ndUp = SmuflGlyphCodepoints.flag32ndUp;
  static const int codepointFlag32ndDown = SmuflGlyphCodepoints.flag32ndDown;
  static const int codepointFlag64thUp = SmuflGlyphCodepoints.flag64thUp;
  static const int codepointFlag64thDown = SmuflGlyphCodepoints.flag64thDown;
  static const int codepointAccidentalFlat =
      SmuflGlyphCodepoints.accidentalFlat;
  static const int codepointAccidentalNatural =
      SmuflGlyphCodepoints.accidentalNatural;
  static const int codepointAccidentalSharp =
      SmuflGlyphCodepoints.accidentalSharp;
  static const int codepointAccidentalDoubleSharp =
      SmuflGlyphCodepoints.accidentalDoubleSharp;
  static const int codepointAccidentalDoubleFlat =
      SmuflGlyphCodepoints.accidentalDoubleFlat;
  static const int codepointRestWhole = SmuflGlyphCodepoints.restWhole;
  static const int codepointRestHalf = SmuflGlyphCodepoints.restHalf;
  static const int codepointRestQuarter = SmuflGlyphCodepoints.restQuarter;
  static const int codepointRest8th = SmuflGlyphCodepoints.rest8th;
  static const int codepointRest16th = SmuflGlyphCodepoints.rest16th;
  static const int codepointRest32nd = SmuflGlyphCodepoints.rest32nd;
  static const int codepointRest64th = SmuflGlyphCodepoints.rest64th;

  static const int _maxPainterCacheEntries = 512;
  static final Map<_SmuflPainterCacheKey, TextPainter> _glyphPainterCache = {};

  final SmuflFontMetadata? _metadata;
  final String fontFamily;
  final SmuflGlyphRenderCallback? onGlyphRendered;

  const SmuflGlyphPathEngine({
    SmuflFontMetadata? metadata,
    this.fontFamily = defaultFontFamily,
    this.onGlyphRendered,
  }) : _metadata = metadata;

  /// Metadatos SMuFL activos (inyectados o desde [SmuflMetadataRegistry.current]).
  SmuflFontMetadata get resolvedMetadata =>
      _metadata ?? SmuflMetadataRegistry.current;

  /// Configuracion de grosores de grabado derivada de `engravingDefaults` de Bravura.
  SmuflEngravingDefaults get engravingDefaults =>
      resolvedMetadata.engravingDefaults;

  /// Limpia la cache compartida de `TextPainter` SMuFL.
  static void clearGlyphCache() {
    _glyphPainterCache.clear();
  }

  /// Obtiene o construye en cache el `TextPainter` para un codepoint SMuFL a escala $4 \cdot \text{staffSpace}$.
  TextPainter getCachedGlyphPainter({
    required int codepoint,
    required double staffSpace,
    required Color color,
  }) {
    final key = _SmuflPainterCacheKey(
      codepoint,
      fontFamily,
      staffSpace,
      color.toARGB32(),
      BravuraFontLoader.fontLoadEpoch,
    );
    var painter = _glyphPainterCache[key];
    if (painter == null) {
      painter = TextPainter(
        text: TextSpan(
          text: SmuflGlyphCodepoints.glyphChar(codepoint),
          style: TextStyle(
            fontFamily: fontFamily,
            fontSize: staffSpace * smuflEmToStaffSpaceRatio,
            color: color,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (_glyphPainterCache.length >= _maxPainterCacheEntries) {
        _glyphPainterCache.remove(_glyphPainterCache.keys.first);
      }
      _glyphPainterCache[key] = painter;
    }
    return painter;
  }

  /// Retorna el punto de anclaje de plica ascendente (`stemUpSE`) relativo al centro de la nota.
  Offset getStemUpAnchor(
    double staffSpace, {
    String glyphName = 'noteheadBlack',
  }) {
    final anchor = resolvedMetadata.stemUpAnchorOffset(glyphName);
    if (anchor == null) {
      return Offset(staffSpace * 0.59, -staffSpace * 0.168);
    }
    return Offset(anchor.x * staffSpace, anchor.y * staffSpace);
  }

  /// Retorna el punto de anclaje de plica descendente (`stemDownNW`) relativo al centro de la nota.
  Offset getStemDownAnchor(
    double staffSpace, {
    String glyphName = 'noteheadBlack',
  }) {
    final anchor = resolvedMetadata.stemDownAnchorOffset(glyphName);
    if (anchor == null) {
      return Offset(-staffSpace * 0.59, staffSpace * 0.168);
    }
    return Offset(anchor.x * staffSpace, anchor.y * staffSpace);
  }

  /// Calcula el grosor de plica en pixeles segun `engravingDefaults.stemThickness`.
  double getStemThickness(double staffSpace) {
    return math.max(1.0, engravingDefaults.stemThickness * staffSpace);
  }

  /// Calcula la coordenada X exacta del eje central de la plica para [noteCenter].
  double computeStemX(
    Offset noteCenter,
    double staffSpace, {
    required bool isUp,
    String noteheadGlyphName = 'noteheadBlack',
  }) {
    final stemThickness = getStemThickness(staffSpace);
    final anchor = isUp
        ? getStemUpAnchor(staffSpace, glyphName: noteheadGlyphName)
        : getStemDownAnchor(staffSpace, glyphName: noteheadGlyphName);
    return isUp
        ? (noteCenter.dx + anchor.dx - (stemThickness / 2.0))
        : (noteCenter.dx + anchor.dx + (stemThickness / 2.0));
  }

  /// Calcula la coordenada Y exacta de nacimiento de la plica sobre [noteCenter].
  double computeStemStartY(
    Offset noteCenter,
    double staffSpace, {
    required bool isUp,
    String noteheadGlyphName = 'noteheadBlack',
  }) {
    final anchor = isUp
        ? getStemUpAnchor(staffSpace, glyphName: noteheadGlyphName)
        : getStemDownAnchor(staffSpace, glyphName: noteheadGlyphName);
    return noteCenter.dy + anchor.dy;
  }

  /// Calcula la coordenada exacta de la punta de la plica (eje central del trazo).
  Offset getStemTipOffset(
    Offset noteCenter,
    double staffSpace, {
    required bool isUp,
    double lengthSpaces = defaultStemLengthSpaces,
    String noteheadGlyphName = 'noteheadBlack',
  }) {
    final stemLength = staffSpace * lengthSpaces;
    final stemX = computeStemX(
      noteCenter,
      staffSpace,
      isUp: isUp,
      noteheadGlyphName: noteheadGlyphName,
    );
    final tipY = isUp
        ? (noteCenter.dy - stemLength)
        : (noteCenter.dy + stemLength);
    return Offset(stemX, tipY);
  }

  /// Renderiza un glifo SMuFL por [codepoint] alineando su origen vertical con la linea base alfabetica.
  ///
  /// Cuando [centerHorizontally] es verdadero, centra el glifo respecto al centro horizontal
  /// de su caja delimitadora `glyphBBoxes[glyphName]`.
  void drawGlyphByCodepoint(
    Canvas canvas, {
    required int codepoint,
    required Offset origin,
    required double staffSpace,
    required Color color,
    String? glyphName,
    bool centerHorizontally = true,
  }) {
    if (!staffSpace.isFinite ||
        staffSpace <= 0 ||
        !origin.dx.isFinite ||
        !origin.dy.isFinite) {
      return;
    }

    final resolvedName =
        glyphName ?? SmuflGlyphCodepoints.glyphNameForCodepoint(codepoint);
    final bbox = resolvedName != null
        ? resolvedMetadata.bboxFor(resolvedName)
        : null;

    final painter = getCachedGlyphPainter(
      codepoint: codepoint,
      staffSpace: staffSpace,
      color: color,
    );

    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final double xShift = centerHorizontally
        ? (bbox != null ? bbox.centerX * staffSpace : painter.width / 2.0)
        : 0.0;
    final paintOffset = Offset(origin.dx - xShift, origin.dy - baseline);

    painter.paint(canvas, paintOffset);

    onGlyphRendered?.call(
      SmuflRenderedGlyphRecord(
        codepoint: codepoint,
        glyphName: resolvedName,
        fontFamily: fontFamily,
        fontSize: staffSpace * smuflEmToStaffSpaceRatio,
        anchorOrigin: origin,
        paintOffset: paintOffset,
      ),
    );
  }

  /// Dibuja una cabeza de nota SMuFL (`noteheadBlack`, `noteheadHalf` o `noteheadWhole`).
  void drawNotehead(
    Canvas canvas, {
    required Offset center,
    required double staffSpace,
    required Color color,
    bool isWhole = false,
    bool isHalf = false,
  }) {
    final int codepoint;
    final String glyphName;
    if (isWhole) {
      codepoint = codepointNoteheadWhole;
      glyphName = 'noteheadWhole';
    } else if (isHalf) {
      codepoint = codepointNoteheadHalf;
      glyphName = 'noteheadHalf';
    } else {
      codepoint = codepointNoteheadBlack;
      glyphName = 'noteheadBlack';
    }

    drawGlyphByCodepoint(
      canvas,
      codepoint: codepoint,
      glyphName: glyphName,
      origin: center,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja un puntillo de aumentacion SMuFL (`augmentationDot`, U+E1E7).
  void drawAugmentationDot(
    Canvas canvas, {
    required Offset center,
    required double staffSpace,
    required Color color,
  }) {
    drawGlyphByCodepoint(
      canvas,
      codepoint: codepointAugmentationDot,
      glyphName: 'augmentationDot',
      origin: center,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja un segmento vertical de plica desde [startY] hasta [endY] en [stemX] con grosor SMuFL.
  void drawStemSegment(
    Canvas canvas, {
    required double stemX,
    required double startY,
    required double endY,
    required double staffSpace,
    required Color color,
  }) {
    if (!staffSpace.isFinite || staffSpace <= 0) return;

    final stemThickness = getStemThickness(staffSpace);
    final paint = Paint()
      ..color = color
      ..strokeWidth = stemThickness
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    canvas.drawLine(Offset(stemX, startY), Offset(stemX, endY), paint);
  }

  /// Dibuja la plica de una nota anclada exactamente a `stemUpSE` o `stemDownNW` de la cabeza.
  void drawStem(
    Canvas canvas, {
    required Offset noteCenter,
    required double staffSpace,
    required bool isUp,
    required Color color,
    double lengthSpaces = defaultStemLengthSpaces,
    String noteheadGlyphName = 'noteheadBlack',
    double? overrideEndY,
  }) {
    if (!staffSpace.isFinite || staffSpace <= 0) return;

    final stemX = computeStemX(
      noteCenter,
      staffSpace,
      isUp: isUp,
      noteheadGlyphName: noteheadGlyphName,
    );
    final startY = computeStemStartY(
      noteCenter,
      staffSpace,
      isUp: isUp,
      noteheadGlyphName: noteheadGlyphName,
    );
    final endY =
        overrideEndY ??
        (isUp
            ? (noteCenter.dy - (staffSpace * lengthSpaces))
            : (noteCenter.dy + (staffSpace * lengthSpaces)));

    drawStemSegment(
      canvas,
      stemX: stemX,
      startY: startY,
      endY: endY,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja el corchete SMuFL (`flag8th`..`flag64th`) conectado al extremo de la plica.
  void drawFlag(
    Canvas canvas, {
    required Offset stemTip,
    required double staffSpace,
    required bool isUp,
    required int flagCount,
    required Color color,
  }) {
    if (flagCount <= 0 || !staffSpace.isFinite || staffSpace <= 0) return;

    final int codepoint;
    final String glyphName;
    if (flagCount >= 4) {
      codepoint = isUp ? codepointFlag64thUp : codepointFlag64thDown;
      glyphName = isUp ? 'flag64thUp' : 'flag64thDown';
    } else if (flagCount == 3) {
      codepoint = isUp ? codepointFlag32ndUp : codepointFlag32ndDown;
      glyphName = isUp ? 'flag32ndUp' : 'flag32ndDown';
    } else if (flagCount == 2) {
      codepoint = isUp ? codepointFlag16thUp : codepointFlag16thDown;
      glyphName = isUp ? 'flag16thUp' : 'flag16thDown';
    } else {
      codepoint = isUp ? codepointFlag8thUp : codepointFlag8thDown;
      glyphName = isUp ? 'flag8thUp' : 'flag8thDown';
    }

    final flagAnchor = resolvedMetadata.flagStemAnchorOffset(
      glyphName,
      isUp: isUp,
    );
    final stemThickness = getStemThickness(staffSpace);
    final double anchorDx = (flagAnchor?.x ?? 0.0) * staffSpace;
    final double anchorDy = (flagAnchor?.y ?? 0.0) * staffSpace;

    // El origen X del glifo de corchete SMuFL se alinea con el borde izquierdo de la plica.
    final flagOrigin = Offset(
      stemTip.dx - (stemThickness / 2.0) - anchorDx,
      stemTip.dy - anchorDy,
    );

    drawGlyphByCodepoint(
      canvas,
      codepoint: codepoint,
      glyphName: glyphName,
      origin: flagOrigin,
      staffSpace: staffSpace,
      color: color,
      centerHorizontally: false,
    );
  }

  /// Dibuja la Clave de Sol SMuFL (`gClef` U+E050 o `gClef8va` U+E053) anclada en la linea 2.
  void drawGClef(
    Canvas canvas, {
    required Offset anchorLine2,
    required double staffSpace,
    required Color color,
    bool is8va = false,
  }) {
    drawGlyphByCodepoint(
      canvas,
      codepoint: is8va ? codepointGClef8va : codepointGClef,
      glyphName: is8va ? 'gClef8va' : 'gClef',
      origin: anchorLine2,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja la Clave de Fa SMuFL (`fClef` U+E062) centrada en la linea 4.
  void drawFClef(
    Canvas canvas, {
    required Offset anchorLine4,
    required double staffSpace,
    required Color color,
  }) {
    drawGlyphByCodepoint(
      canvas,
      codepoint: codepointFClef,
      glyphName: 'fClef',
      origin: anchorLine4,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja la Clave de Do SMuFL (`cClef` U+E05C) centrada en la linea indicada.
  void drawCClef(
    Canvas canvas, {
    required Offset anchorLine,
    required double staffSpace,
    required Color color,
  }) {
    drawGlyphByCodepoint(
      canvas,
      codepoint: codepointCClef,
      glyphName: 'cClef',
      origin: anchorLine,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja silencios SMuFL (`restWhole`..`rest64th`) segun su figura base o duracion en ticks.
  ///
  /// En SMuFL, `restWhole` (U+E4E3) tiene su origen en la linea 4 (colgando hacia abajo),
  /// mientras que `restHalf`..`rest64th` tienen su origen en la linea 3 del pentagrama.
  void drawRest(
    Canvas canvas, {
    required Offset centerLine3,
    required double staffSpace,
    required int durationTicks,
    required Color color,
    NoteDurationBase? durationBase,
    int ticksPerQuarter = legacyTicksPerQuarter,
  }) {
    final safeTpq = ticksPerQuarter > 0
        ? ticksPerQuarter
        : legacyTicksPerQuarter;
    final ppqTicks = safeTpq == ppq
        ? durationTicks
        : ((durationTicks * ppq) / safeTpq).round();

    final NoteDurationBase resolvedBase;
    if (durationBase != null) {
      resolvedBase = durationBase;
    } else if (ppqTicks >= NoteDurationBase.whole.baseTicks) {
      resolvedBase = NoteDurationBase.whole;
    } else if (ppqTicks >= NoteDurationBase.half.baseTicks) {
      resolvedBase = NoteDurationBase.half;
    } else if (ppqTicks >= NoteDurationBase.quarter.baseTicks) {
      resolvedBase = NoteDurationBase.quarter;
    } else if (ppqTicks >= NoteDurationBase.eighth.baseTicks) {
      resolvedBase = NoteDurationBase.eighth;
    } else if (ppqTicks >= NoteDurationBase.sixteenth.baseTicks) {
      resolvedBase = NoteDurationBase.sixteenth;
    } else if (ppqTicks >= NoteDurationBase.thirtySecond.baseTicks) {
      resolvedBase = NoteDurationBase.thirtySecond;
    } else {
      resolvedBase = NoteDurationBase.sixtyFourth;
    }

    final (
      int codepoint,
      String glyphName,
      Offset origin,
    ) = switch (resolvedBase) {
      NoteDurationBase.whole => (
        codepointRestWhole,
        'restWhole',
        Offset(centerLine3.dx, centerLine3.dy - staffSpace),
      ),
      NoteDurationBase.half => (codepointRestHalf, 'restHalf', centerLine3),
      NoteDurationBase.quarter => (
        codepointRestQuarter,
        'restQuarter',
        centerLine3,
      ),
      NoteDurationBase.eighth => (codepointRest8th, 'rest8th', centerLine3),
      NoteDurationBase.sixteenth => (
        codepointRest16th,
        'rest16th',
        centerLine3,
      ),
      NoteDurationBase.thirtySecond => (
        codepointRest32nd,
        'rest32nd',
        centerLine3,
      ),
      NoteDurationBase.sixtyFourth || NoteDurationBase.oneHundredTwentyEighth =>
        (codepointRest64th, 'rest64th', centerLine3),
    };

    drawGlyphByCodepoint(
      canvas,
      codepoint: codepoint,
      glyphName: glyphName,
      origin: origin,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja alteraciones SMuFL (`accidentalSharp`, `accidentalFlat`, `accidentalNatural`, etc.).
  void drawAccidental(
    Canvas canvas, {
    required Offset center,
    required double staffSpace,
    required String accidental,
    required Color color,
  }) {
    final int? codepoint;
    final String? glyphName;

    switch (accidental) {
      case '#':
      case '♯':
        codepoint = codepointAccidentalSharp;
        glyphName = 'accidentalSharp';
      case 'b':
      case '♭':
        codepoint = codepointAccidentalFlat;
        glyphName = 'accidentalFlat';
      case 'n':
      case '♮':
        codepoint = codepointAccidentalNatural;
        glyphName = 'accidentalNatural';
      case '##':
      case 'x':
      case '𝄪':
        codepoint = codepointAccidentalDoubleSharp;
        glyphName = 'accidentalDoubleSharp';
      case 'bb':
      case '𝄫':
        codepoint = codepointAccidentalDoubleFlat;
        glyphName = 'accidentalDoubleFlat';
      default:
        codepoint = null;
        glyphName = null;
    }

    if (codepoint == null) return;

    drawGlyphByCodepoint(
      canvas,
      codepoint: codepoint,
      glyphName: glyphName,
      origin: center,
      staffSpace: staffSpace,
      color: color,
    );
  }

  /// Dibuja digitos de indicacion de compas SMuFL (`timeSig0`..`timeSig9`).
  void drawTimeSignatureNumber(
    Canvas canvas, {
    required int number,
    required Offset center,
    required double staffSpace,
    required Color color,
  }) {
    final digits = number.abs().toString();
    if (digits.length == 1) {
      final digit = int.parse(digits);
      drawGlyphByCodepoint(
        canvas,
        codepoint: SmuflGlyphCodepoints.timeSig0 + digit,
        glyphName: 'timeSig$digit',
        origin: center,
        staffSpace: staffSpace,
        color: color,
      );
      return;
    }

    final digitAdvance = staffSpace * 1.45;
    final totalWidth = digitAdvance * (digits.length - 1);
    for (int i = 0; i < digits.length; i++) {
      final digit = int.parse(digits[i]);
      final x = center.dx - (totalWidth / 2.0) + (i * digitAdvance);
      drawGlyphByCodepoint(
        canvas,
        codepoint: SmuflGlyphCodepoints.timeSig0 + digit,
        glyphName: 'timeSig$digit',
        origin: Offset(x, center.dy),
        staffSpace: staffSpace,
        color: color,
      );
    }
  }

  /// Dibuja lineas adicionales del pentagrama derivando grosor y extension de `engravingDefaults`.
  void drawLedgerLines(
    Canvas canvas, {
    required Offset noteCenter,
    required double staffSpace,
    required int stepFromLine1,
    required Color color,
    double? lineWidth,
    bool isWhole = false,
  }) {
    if (!staffSpace.isFinite || staffSpace <= 0) return;

    final noteheadName = isWhole ? 'noteheadWhole' : 'noteheadBlack';
    final noteheadWidth =
        resolvedMetadata.bboxFor(noteheadName)?.width ??
        (isWhole ? 1.688 : 1.18);
    final extension = engravingDefaults.legerLineExtension;
    final resolvedWidth =
        lineWidth ?? ((noteheadWidth + (2.0 * extension)) * staffSpace);

    final paint = Paint()
      ..color = color
      ..strokeWidth = math.max(
        1.0,
        engravingDefaults.legerLineThickness * staffSpace,
      )
      ..style = PaintingStyle.stroke;

    final halfWidth = resolvedWidth / 2.0;

    if (stepFromLine1 < 0) {
      for (int step = -2; step >= stepFromLine1; step -= 2) {
        final lineY =
            noteCenter.dy + ((stepFromLine1 - step) * (staffSpace / 2.0));
        canvas.drawLine(
          Offset(noteCenter.dx - halfWidth, lineY),
          Offset(noteCenter.dx + halfWidth, lineY),
          paint,
        );
      }
    }

    if (stepFromLine1 > 8) {
      for (int step = 10; step <= stepFromLine1; step += 2) {
        final lineY =
            noteCenter.dy + ((stepFromLine1 - step) * (staffSpace / 2.0));
        canvas.drawLine(
          Offset(noteCenter.dx - halfWidth, lineY),
          Offset(noteCenter.dx + halfWidth, lineY),
          paint,
        );
      }
    }
  }

  /// Dibuja la llave (brace) curva para unir los dos pentagramas del Gran Pentagrama.
  void drawBrace(
    Canvas canvas, {
    required Offset topLeft,
    required double totalHeight,
    required double staffSpace,
    required Color color,
  }) {
    if (totalHeight <= 0) return;
    final double topY = topLeft.dy;
    final double bottomY = topLeft.dy + totalHeight;
    final double midY = topY + (totalHeight / 2.0);
    final double rightX = topLeft.dx;
    final double braceWidth = (staffSpace * 0.95).clamp(6.0, 16.0);
    final double tipX = rightX - braceWidth;
    final double waistThickness = (staffSpace * 0.28).clamp(1.8, 4.5);

    final path = Path()
      ..moveTo(rightX, topY)
      ..cubicTo(
        rightX - braceWidth * 0.85,
        topY + totalHeight * 0.14,
        rightX - braceWidth * 0.15,
        midY - totalHeight * 0.14,
        tipX,
        midY,
      )
      ..cubicTo(
        rightX - braceWidth * 0.15,
        midY + totalHeight * 0.14,
        rightX - braceWidth * 0.85,
        bottomY - totalHeight * 0.14,
        rightX,
        bottomY,
      )
      ..cubicTo(
        rightX - braceWidth * 0.65,
        bottomY - totalHeight * 0.15,
        rightX - braceWidth * 0.02,
        midY + totalHeight * 0.14,
        tipX + waistThickness,
        midY,
      )
      ..cubicTo(
        rightX - braceWidth * 0.02,
        midY - totalHeight * 0.14,
        rightX - braceWidth * 0.65,
        topY + totalHeight * 0.15,
        rightX,
        topY,
      )
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }
}
