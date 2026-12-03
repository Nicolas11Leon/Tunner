import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Segmento de linea geometrico en coordenadas bidimensionales de pagina
/// (origen abajo-izquierda, eje Y creciente hacia arriba).
class OmrLine {
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  const OmrLine({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
  });

  bool get isHorizontal => (y2 - y1).abs() <= 2.0;
  bool get isVertical => (x2 - x1).abs() <= 2.0;
  double get length => math.sqrt((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1));
  double get minX => math.min(x1, x2);
  double get maxX => math.max(x1, x2);
  double get minY => math.min(y1, y2);
  double get maxY => math.max(y1, y2);
  double get midY => (y1 + y2) / 2.0;
  double get midX => (x1 + x2) / 2.0;
}

/// Elemento geometrico rectangular o delimitador de glifo/cabeza de nota.
class OmrRect {
  final double x;
  final double y;
  final double width;
  final double height;
  final bool isFilled;

  const OmrRect({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.isFilled = true,
  });

  double get centerX => x + width / 2.0;
  double get centerY => y + height / 2.0;
  double get maxX => x + width;
  double get maxY => y + height;
}

/// Elemento textual extraido de un flujo PDF (`BT ... ET`) con su posicion en pagina.
class OmrTextElement {
  final String text;
  final double x;
  final double y;
  final double fontSize;

  const OmrTextElement({
    required this.text,
    required this.x,
    required this.y,
    this.fontSize = 12.0,
  });
}

/// Caja delimitadora de un trazado curvo vectorial (abierto o cerrado)
/// utilizada para clasificar claves y simbolos musicales complejos.
class OmrGlyphPrimitive {
  final double x;
  final double y;
  final double width;
  final double height;
  final bool isFilled;
  final bool isClosed;
  final bool hasCurve;

  const OmrGlyphPrimitive({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.isFilled = false,
    this.isClosed = false,
    this.hasCurve = true,
  });

  double get minX => x;
  double get minY => y;
  double get maxX => x + width;
  double get maxY => y + height;
  double get centerX => x + width / 2.0;
  double get centerY => y + height / 2.0;
}

/// Imagen rasterizada en memoria (escala de grises / binaria) en orden row-major.
/// La fila 0 corresponde al borde superior de la imagen.
class OmrBitmap {
  final int width;
  final int height;
  final Uint8List pixels;
  final int threshold;

  const OmrBitmap({
    required this.width,
    required this.height,
    required this.pixels,
    this.threshold = 128,
  });
}

/// Sistema de pentagrama reconocido compuesto por 5 lineas paralelas equidistantes.
class StaffSystem {
  final List<double> lineY; // Ordenadas de menor a mayor (inferior a superior)
  final double staffSpace;
  final double startX;
  final double endX;

  const StaffSystem({
    required this.lineY,
    required this.staffSpace,
    required this.startX,
    required this.endX,
  });

  double get bottomY => lineY.first;
  double get topY => lineY.last;
  double get height => topY - bottomY;
}

/// Cabecera detectada para un sistema de pentagrama individual.
class OmrStaffHeader {
  final theory.ClefType clef;
  final int keySignatureFifths;
  final TimeSignature timeSignature;
  final double clefEndX;
  final double keySigEndX;
  final double headerEndX;

  const OmrStaffHeader({
    required this.clef,
    required this.keySignatureFifths,
    required this.timeSignature,
    required this.clefEndX,
    required this.keySigEndX,
    required this.headerEndX,
  });
}

/// Resultado completo del analisis OMR incluyendo la partitura construida y
/// las cabeceras musicales detectadas (clave, armadura y compas).
class OmrAnalysisResult {
  final HierarchicalScore score;
  final List<OmrStaffHeader> staffHeaders;
  final theory.ClefType detectedClef;
  final int detectedKeySignatureFifths;
  final TimeSignature detectedTimeSignature;

  const OmrAnalysisResult({
    required this.score,
    required this.staffHeaders,
    required this.detectedClef,
    required this.detectedKeySignatureFifths,
    required this.detectedTimeSignature,
  });
}

enum _AccidentalKind { sharp, flat, natural }

class _DetectedAccidental {
  final _AccidentalKind kind;
  final double centerX;
  final double pitchY;
  final double minX;
  final double maxX;
  final Set<int> consumedLineIndices;
  final Set<int> consumedRectIndices;

  const _DetectedAccidental({
    required this.kind,
    required this.centerX,
    required this.pitchY,
    required this.minX,
    required this.maxX,
    required this.consumedLineIndices,
    required this.consumedRectIndices,
  });
}

class _RasterComponent {
  final int minCol;
  final int maxCol;
  final int minRow;
  final int maxRow;
  final int pixelCount;
  final List<(int col, int row)> points;

  const _RasterComponent({
    required this.minCol,
    required this.maxCol,
    required this.minRow,
    required this.maxRow,
    required this.pixelCount,
    required this.points,
  });

  int get width => maxCol - minCol + 1;
  int get height => maxRow - minRow + 1;

  double vecMinY(int imgHeight) => ((imgHeight - 1) - maxRow).toDouble();
  double vecMaxY(int imgHeight) => ((imgHeight - 1) - minRow).toDouble();
  double vecCenterY(int imgHeight) =>
      (vecMinY(imgHeight) + vecMaxY(imgHeight)) / 2.0;
  double get centerX => (minCol + maxCol) / 2.0;
}

/// Motor de Reconocimiento Optico de Partituras Vectorial y Raster (OMR).
/// Analiza primitivas geometricas vectoriales o bitmaps sinteticos en Pure Dart,
/// detectando clave (`treble`, `bass`, `alto`, `tenor`), armadura (`-7..+7`),
/// compas real y alturas/duraciones diatonicas sin dependencia de red ni UI.
class VectorOmrEngine {
  const VectorOmrEngine();

  /// Posiciones canonicas de sostenidos en semiespacios sobre la Linea 1 por clave.
  static const Map<theory.ClefType, List<int>> _canonicalSharpsByClef = {
    theory.ClefType.treble: [8, 5, 9, 6, 3, 7, 4],
    theory.ClefType.bass: [6, 3, 7, 4, 1, 5, 2],
    theory.ClefType.alto: [7, 4, 8, 5, 2, 6, 3],
    theory.ClefType.tenor: [2, 6, 3, 7, 4, 8, 5],
  };

  /// Posiciones canonicas de bemoles en semiespacios sobre la Linea 1 por clave.
  static const Map<theory.ClefType, List<int>> _canonicalFlatsByClef = {
    theory.ClefType.treble: [4, 7, 3, 6, 2, 5, 1],
    theory.ClefType.bass: [2, 5, 1, 4, 0, 3, -1],
    theory.ClefType.alto: [3, 6, 2, 5, 1, 4, 0],
    theory.ClefType.tenor: [5, 8, 4, 7, 3, 6, 2],
  };

  static const List<theory.PitchStep> _sharpOrder = [
    theory.PitchStep.f,
    theory.PitchStep.c,
    theory.PitchStep.g,
    theory.PitchStep.d,
    theory.PitchStep.a,
    theory.PitchStep.e,
    theory.PitchStep.b,
  ];

  static const List<theory.PitchStep> _flatOrder = [
    theory.PitchStep.b,
    theory.PitchStep.e,
    theory.PitchStep.a,
    theory.PitchStep.d,
    theory.PitchStep.g,
    theory.PitchStep.c,
    theory.PitchStep.f,
  ];

  /// Procesa una coleccion de lineas y rectangulos geometricos para generar una partitura.
  /// Lanza [FormatException] si existen primitivas sin ningun pentagrama vectorial valido.
  HierarchicalScore processGeometricElements({
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    List<OmrTextElement> texts = const [],
    List<OmrGlyphPrimitive> glyphs = const [],
    String title = 'Partitura PDF Reconocida',
    int bpm = 120,
    TimeSignature? timeSignature,
  }) {
    return analyzeGeometricElements(
      lines: lines,
      rects: rects,
      texts: texts,
      glyphs: glyphs,
      title: title,
      bpm: bpm,
      fallbackTimeSignature: timeSignature,
    ).score;
  }

  /// Analiza primitivas vectoriales y devuelve tanto [HierarchicalScore] como
  /// las cabeceras detectadas (clave, armadura y compas) por cada pentagrama.
  OmrAnalysisResult analyzeGeometricElements({
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    List<OmrTextElement> texts = const [],
    List<OmrGlyphPrimitive> glyphs = const [],
    String title = 'Partitura PDF Reconocida',
    int bpm = 120,
    TimeSignature? fallbackTimeSignature,
  }) {
    final defaultTs = fallbackTimeSignature ?? TimeSignature.commonTime44;
    if (lines.isEmpty && rects.isEmpty && texts.isEmpty && glyphs.isEmpty) {
      final score = HierarchicalScore(
        title: title,
        baseBpm: bpm,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: defaultTs,
            notes: [
              HierarchicalNote.rest(
                startTick: 0,
                durationTicks: defaultTs.totalTicks,
              ),
            ],
          ),
        ],
      );
      return OmrAnalysisResult(
        score: score,
        staffHeaders: const [],
        detectedClef: theory.ClefType.treble,
        detectedKeySignatureFifths: 0,
        detectedTimeSignature: defaultTs,
      );
    }

    // 1. Detectar sistemas de pentagramas agrupando 5 lineas paralelas equidistantes
    final staves = _detectStaffSystems(lines);
    if (staves.isEmpty) {
      throw const FormatException(
        'No se detectaron pentagramas vectoriales validos de 5 lineas equidistantes.',
      );
    }

    return _analyzeStaves(
      staves: staves,
      lines: lines,
      rects: rects,
      texts: texts,
      glyphs: glyphs,
      title: title,
      bpm: bpm,
      fallbackTimeSignature: defaultTs,
    );
  }

  /// Analiza una imagen bitmap sintetica en Pure Dart y retorna la partitura
  /// junto con clave, armadura y compas detectados.
  OmrAnalysisResult analyzeBitmap(
    OmrBitmap bitmap, {
    String title = 'Partitura Bitmap Reconocida',
    int bpm = 120,
    TimeSignature? fallbackTimeSignature,
  }) {
    if (bitmap.width <= 0 ||
        bitmap.height <= 0 ||
        bitmap.pixels.length < bitmap.width * bitmap.height) {
      throw const FormatException('Bitmap OMR invalido o dimensiones vacias.');
    }

    final w = bitmap.width;
    final h = bitmap.height;
    final ink = Uint8List(w * h);
    for (int i = 0; i < w * h; i++) {
      ink[i] = bitmap.pixels[i] >= bitmap.threshold ? 1 : 0;
    }

    // 1. Deteccion de bandas horizontales de pentagrama por proyeccion horizontal
    final staffBands = _extractBitmapStaffBands(ink, w, h);
    final staffLines = <OmrLine>[
      for (final b in staffBands)
        OmrLine(
          x1: b.startX.toDouble(),
          y1: ((h - 1) - b.centerRow).toDouble(),
          x2: b.endX.toDouble(),
          y2: ((h - 1) - b.centerRow).toDouble(),
        ),
    ];

    final staves = _detectStaffSystems(staffLines);
    if (staves.isEmpty) {
      throw const FormatException(
        'No se detectaron pentagramas validos de 5 lineas equidistantes en el bitmap.',
      );
    }

    // 2. Remocion de lineas de pentagrama preservando intersecciones verticales/simbolos
    final cleaned = Uint8List.fromList(ink);
    for (final band in staffBands) {
      for (int c = band.startX; c <= band.endX; c++) {
        final hasAbove =
            band.minRow - 1 >= 0 && ink[(band.minRow - 1) * w + c] == 1;
        final hasBelow =
            band.maxRow + 1 < h && ink[(band.maxRow + 1) * w + c] == 1;
        if (!hasAbove && !hasBelow) {
          for (int r = band.minRow; r <= band.maxRow; r++) {
            cleaned[r * w + c] = 0;
          }
        }
      }
    }

    // 3. Etiquetado de componentes conectados sobre la mascara sin lineas de pentagrama
    final components = _extractConnectedComponents(cleaned, w, h);

    // 4. Convertir componentes raster a primitivas vectoriales y pistas de cabecera
    final lines = <OmrLine>[...staffLines];
    final rects = <OmrRect>[];
    final glyphs = <OmrGlyphPrimitive>[];
    final rasterClefOverrides = <int, theory.ClefType>{};
    final rasterDigitHints = <int, List<({double cx, double cy, int digit})>>{};
    final rasterAccidentalHints =
        <int, List<({double cx, double pitchY, _AccidentalKind kind})>>{};

    for (int sIdx = 0; sIdx < staves.length; sIdx++) {
      final staff = staves[sIdx];
      final sp = staff.staffSpace;
      final aboveStaff = sIdx > 0 ? staves[sIdx - 1] : null;
      final belowStaff = sIdx + 1 < staves.length ? staves[sIdx + 1] : null;
      final lowerY = belowStaff != null
          ? math.max(
              staff.bottomY - sp * 5.0,
              (staff.bottomY + belowStaff.topY) / 2.0,
            )
          : staff.bottomY - sp * 5.0;
      final upperY = aboveStaff != null
          ? math.min(
              staff.topY + sp * 5.0,
              (staff.topY + aboveStaff.bottomY) / 2.0,
            )
          : staff.topY + sp * 5.0;

      final staffComps = components.where((comp) {
        final cy = comp.vecCenterY(h);
        return comp.maxCol >= staff.startX - sp &&
            comp.minCol <= staff.endX + sp &&
            cy >= lowerY &&
            cy <= upperY;
      }).toList()..sort((a, b) => a.minCol.compareTo(b.minCol));

      final headerLimitX = staff.startX + sp * 14.0;
      final clefComps = <_RasterComponent>[];
      double clefMaxReachX = staff.startX + sp * 2.5;
      bool clefFinished = false;

      for (final comp in staffComps) {
        final compH = comp.height.toDouble();
        final compW = comp.width.toDouble();
        final vecMinY = comp.vecMinY(h);
        final vecMaxY = comp.vecMaxY(h);

        // Barra de sistema inicial o barra de compas
        final isFullVerticalBar =
            compW <= math.max(3.0, sp * 0.35) &&
            compH >= sp * 3.5 &&
            vecMinY <= staff.bottomY + sp * 0.4 &&
            vecMaxY >= staff.topY - sp * 0.4;
        if (isFullVerticalBar) {
          final midX = comp.centerX;
          lines.add(OmrLine(x1: midX, y1: vecMinY, x2: midX, y2: vecMaxY));
          continue;
        }

        // Agrupar componentes contiguos de la clave al inicio del pentagrama
        if (!clefFinished && comp.minCol >= staff.startX) {
          final withinClefCluster = clefComps.isEmpty
              ? comp.minCol <= clefMaxReachX
              : comp.minCol <= clefMaxReachX &&
                    comp.minCol <= staff.startX + sp * 3.8;
          if (withinClefCluster) {
            clefComps.add(comp);
            clefMaxReachX = math.max(clefMaxReachX, comp.maxCol + sp * 0.70);
            continue;
          }
          clefFinished = true;
        }

        // En zona de cabecera post-clave: detectar alteraciones de armadura o digitos de compas
        if (comp.minCol < headerLimitX) {
          final classified = _classifyBitmapHeaderComponent(
            comp: comp,
            cleaned: cleaned,
            imgW: w,
            imgH: h,
            staff: staff,
          );
          if (classified.accidental != null) {
            rasterAccidentalHints
                .putIfAbsent(sIdx, () => [])
                .add(classified.accidental!);
            continue;
          }
          if (classified.digit != null) {
            rasterDigitHints.putIfAbsent(sIdx, () => []).add(classified.digit!);
            continue;
          }
        }

        // Cuerpo de notas: descomponer componente en cabezas de nota, plicas y barras
        _decomposeBitmapNoteComponent(
          comp: comp,
          cleaned: cleaned,
          imgW: w,
          imgH: h,
          staff: staff,
          outLines: lines,
          outRects: rects,
        );
      }

      if (clefComps.isNotEmpty) {
        final clef = _classifyBitmapClef(
          clefComps: clefComps,
          cleaned: cleaned,
          imgW: w,
          imgH: h,
          staff: staff,
          outGlyphs: glyphs,
          outRects: rects,
        );
        if (clef != null) {
          rasterClefOverrides[sIdx] = clef;
        }
      }
    }

    return _analyzeStaves(
      staves: staves,
      lines: lines,
      rects: rects,
      texts: const [],
      glyphs: glyphs,
      title: title,
      bpm: bpm,
      fallbackTimeSignature:
          fallbackTimeSignature ?? TimeSignature.commonTime44,
      clefOverrides: rasterClefOverrides,
      extraAccidentalHints: rasterAccidentalHints,
      extraDigitHints: rasterDigitHints,
    );
  }

  /// Conveniencia directa sobre [analyzeBitmap] que retorna unicamente [HierarchicalScore].
  HierarchicalScore processBitmap(
    OmrBitmap bitmap, {
    String title = 'Partitura Bitmap Reconocida',
    int bpm = 120,
    TimeSignature? fallbackTimeSignature,
  }) {
    return analyzeBitmap(
      bitmap,
      title: title,
      bpm: bpm,
      fallbackTimeSignature: fallbackTimeSignature,
    ).score;
  }

  OmrAnalysisResult _analyzeStaves({
    required List<StaffSystem> staves,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required List<OmrTextElement> texts,
    required List<OmrGlyphPrimitive> glyphs,
    required String title,
    required int bpm,
    required TimeSignature fallbackTimeSignature,
    Map<int, theory.ClefType> clefOverrides = const {},
    Map<int, List<({double cx, double pitchY, _AccidentalKind kind})>>
        extraAccidentalHints =
        const {},
    Map<int, List<({double cx, double cy, int digit})>> extraDigitHints =
        const {},
  }) {
    final measures = <MeasureEntity>[];
    final staffHeaders = <OmrStaffHeader>[];
    final keyChanges = <theory.KeyChange>[];

    int measureIndex = 0;
    theory.ClefType activeClef = theory.ClefType.treble;
    int activeFifths = 0;
    TimeSignature activeTimeSignature = fallbackTimeSignature;

    for (int sIdx = 0; sIdx < staves.length; sIdx++) {
      final staff = staves[sIdx];
      final aboveStaff = sIdx > 0 ? staves[sIdx - 1] : null;
      final belowStaff = sIdx + 1 < staves.length ? staves[sIdx + 1] : null;

      final consumedLineIndices = <int>{};
      final consumedRectIndices = <int>{};

      // 1. Detectar Clave
      final clefResult = _detectClefForStaff(
        staff: staff,
        lines: lines,
        rects: rects,
        texts: texts,
        glyphs: glyphs,
        overrideClef: clefOverrides[sIdx],
        consumedLineIndices: consumedLineIndices,
        consumedRectIndices: consumedRectIndices,
      );
      final detectedClef =
          clefResult.clef ?? (sIdx == 0 ? theory.ClefType.treble : activeClef);
      if (sIdx == 0 || clefResult.clef != null) {
        activeClef = detectedClef;
      }

      // 2. Detectar todos los accidentales vectoriales en la vecindad de este pentagrama
      final staffAccidentals = _detectVectorAccidentalsForStaff(
        staff: staff,
        lines: lines,
        rects: rects,
        consumedLineIndices: consumedLineIndices,
        consumedRectIndices: consumedRectIndices,
      );

      // Combinar con hints raster si vienen de bitmap
      final bitmapAccHints = extraAccidentalHints[sIdx] ?? const [];

      // 3. Detectar Armadura de Clave a la derecha de la clave
      final keySigResult = _detectKeySignatureForStaff(
        staff: staff,
        clef: activeClef,
        clefEndX: clefResult.clefEndX,
        vectorAccidentals: staffAccidentals,
        bitmapAccidentals: bitmapAccHints,
        consumedLineIndices: consumedLineIndices,
        consumedRectIndices: consumedRectIndices,
      );
      final detectedFifths = keySigResult.hasKeySig
          ? keySigResult.fifths
          : (sIdx == 0 ? 0 : activeFifths);
      if (sIdx == 0 || keySigResult.hasKeySig) {
        activeFifths = detectedFifths;
      }

      // 4. Detectar Compas (TimeSignature) a la derecha de la armadura
      final meterResult = _detectTimeSignatureForStaff(
        staff: staff,
        searchStartX: keySigResult.keySigEndX,
        lines: lines,
        rects: rects,
        texts: texts,
        bitmapDigits: extraDigitHints[sIdx] ?? const [],
        consumedLineIndices: consumedLineIndices,
        consumedRectIndices: consumedRectIndices,
      );
      if (meterResult.timeSignature != null) {
        activeTimeSignature = meterResult.timeSignature!;
      }

      final headerEndX = math.max(
        clefResult.clefEndX,
        math.max(keySigResult.keySigEndX, meterResult.meterEndX),
      );

      staffHeaders.add(
        OmrStaffHeader(
          clef: activeClef,
          keySignatureFifths: activeFifths,
          timeSignature: activeTimeSignature,
          clefEndX: clefResult.clefEndX,
          keySigEndX: keySigResult.keySigEndX,
          headerEndX: headerEndX,
        ),
      );

      // 5. Detectar barras de compas verticales despues de la cabecera
      final barlines = _detectBarlinesForStaff(
        lines,
        rects,
        staff,
        minBarX: math.max(staff.startX + 10.0, headerEndX + 2.0),
        consumedLineIndices: consumedLineIndices,
      );

      final barRanges = <({double startX, double endX})>[];
      double currentX = math.max(staff.startX, headerEndX);

      for (final barline in barlines) {
        if (barline > currentX + 12.0) {
          barRanges.add((startX: currentX, endX: barline));
          currentX = barline;
        }
      }
      if (staff.endX > currentX + 12.0) {
        barRanges.add((startX: currentX, endX: staff.endX));
      }

      if (barRanges.isEmpty) {
        final usableStart = math.min(currentX, staff.endX - 40.0);
        final totalWidth = math.max(40.0, staff.endX - usableStart);
        final step = totalWidth / 4.0;
        for (int i = 0; i < 4; i++) {
          barRanges.add((
            startX: usableStart + i * step,
            endX: usableStart + (i + 1) * step,
          ));
        }
      }

      // 6. Extraer notas de cada compas usando clave, armadura y alteraciones incidentales
      for (final bar in barRanges) {
        final notesInBar = _findNotesInStaffRegion(
          rects: rects,
          lines: lines,
          staff: staff,
          aboveStaff: aboveStaff,
          belowStaff: belowStaff,
          barlineXs: barlines,
          startX: bar.startX,
          endX: bar.endX,
          maxTicks: activeTimeSignature.totalTicks,
          clef: activeClef,
          keySignatureFifths: activeFifths,
          accidentals: staffAccidentals,
          consumedLineIndices: consumedLineIndices,
          consumedRectIndices: consumedRectIndices,
        );

        final tickStart = measureIndex * activeTimeSignature.totalTicks960;
        if (keyChanges.isEmpty || keyChanges.last.fifths != activeFifths) {
          keyChanges.add(
            theory.KeyChange(tick: tickStart, fifths: activeFifths),
          );
        }

        measures.add(
          MeasureEntity(
            index: measureIndex++,
            timeSignature: activeTimeSignature,
            keySignatureFifths: activeFifths,
            clef: activeClef,
            notes: notesInBar,
          ),
        );
      }
    }

    final firstHeader = staffHeaders.isNotEmpty
        ? staffHeaders.first
        : OmrStaffHeader(
            clef: activeClef,
            keySignatureFifths: activeFifths,
            timeSignature: activeTimeSignature,
            clefEndX: 0.0,
            keySigEndX: 0.0,
            headerEndX: 0.0,
          );

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      keyMap: theory.KeyMap.fromChanges(
        keyChanges,
        defaultFifths: firstHeader.keySignatureFifths,
      ),
      measures: measures.isNotEmpty
          ? measures
          : [
              MeasureEntity(
                index: 0,
                timeSignature: firstHeader.timeSignature,
                keySignatureFifths: firstHeader.keySignatureFifths,
                clef: firstHeader.clef,
                notes: [
                  HierarchicalNote.rest(
                    startTick: 0,
                    durationTicks: firstHeader.timeSignature.totalTicks,
                  ),
                ],
              ),
            ],
    );

    return OmrAnalysisResult(
      score: score,
      staffHeaders: staffHeaders,
      detectedClef: firstHeader.clef,
      detectedKeySignatureFifths: firstHeader.keySignatureFifths,
      detectedTimeSignature: firstHeader.timeSignature,
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Deteccion de Sistemas de Pentagramas
  // ---------------------------------------------------------------------------

  /// Agrupa lineas horizontales en pentagramas de 5 lineas paralelas equidistantes.
  List<StaffSystem> _detectStaffSystems(List<OmrLine> lines) {
    final hLines = lines
        .where((l) => l.isHorizontal && l.length >= 80.0)
        .toList();
    if (hLines.length < 5) return const [];

    hLines.sort((a, b) => a.midY.compareTo(b.midY));

    final staves = <StaffSystem>[];
    int i = 0;

    while (i <= hLines.length - 5) {
      final candidateLines = hLines.sublist(i, i + 5);
      final yCoords = candidateLines.map((l) => l.midY).toList();

      final spacings = <double>[];
      for (int k = 0; k < 4; k++) {
        spacings.add(yCoords[k + 1] - yCoords[k]);
      }

      final avgSpacing = spacings.reduce((a, b) => a + b) / 4.0;

      // Espaciado tipico de pentagramas impresos (3 a 40 pt) con desviacion minima (< 2.5 pt)
      bool isEquidistant = avgSpacing >= 3.0 && avgSpacing <= 40.0;
      if (isEquidistant) {
        for (final sp in spacings) {
          if ((sp - avgSpacing).abs() > 2.5) {
            isEquidistant = false;
            break;
          }
        }
      }

      if (isEquidistant) {
        final minLen = candidateLines.map((l) => l.length).reduce(math.min);
        final maxLen = candidateLines.map((l) => l.length).reduce(math.max);
        final minStartX = candidateLines.map((l) => l.minX).reduce(math.min);
        final maxStartX = candidateLines.map((l) => l.minX).reduce(math.max);
        if (minLen < maxLen * 0.80 || (maxStartX - minStartX) > maxLen * 0.20) {
          isEquidistant = false;
        }
      }

      if (isEquidistant) {
        final startX = candidateLines.map((l) => l.minX).reduce(math.min);
        final endX = candidateLines.map((l) => l.maxX).reduce(math.max);

        staves.add(
          StaffSystem(
            lineY: yCoords,
            staffSpace: avgSpacing,
            startX: startX,
            endX: endX,
          ),
        );
        i += 5;
      } else {
        i++;
      }
    }

    // Ordenar sistemas de arriba hacia abajo (mayor Y a menor Y en espacio vectorial PDF)
    staves.sort((a, b) => b.bottomY.compareTo(a.bottomY));

    return staves;
  }

  // ---------------------------------------------------------------------------
  // 2. Deteccion de Clave Musical (Treble, Bass, Alto, Tenor)
  // ---------------------------------------------------------------------------

  ({theory.ClefType? clef, double clefEndX}) _detectClefForStaff({
    required StaffSystem staff,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required List<OmrTextElement> texts,
    required List<OmrGlyphPrimitive> glyphs,
    theory.ClefType? overrideClef,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final zoneMinX = staff.startX - sp * 0.5;
    final zoneMaxX = math.min(staff.endX, staff.startX + sp * 5.2);
    final zoneMinY = staff.bottomY - sp * 2.5;
    final zoneMaxY = staff.topY + sp * 2.8;

    // Excluir linea vertical de inicio de sistema exactamente sobre staff.startX
    bool isSystemStartBar(OmrLine l) =>
        l.isVertical &&
        (l.midX - staff.startX).abs() <= math.max(2.0, sp * 0.25);

    double trackedMaxX = staff.startX;

    // 2a. Buscar pares de puntos de Clave de Fa en espacios 3 y 4 (alrededor de Linea 4)
    final line4Y = staff.lineY[3];
    final smallDots = <({int idx, OmrRect rect})>[];
    for (int i = 0; i < rects.length; i++) {
      final r = rects[i];
      if (r.centerX < zoneMinX || r.centerX > zoneMaxX) continue;
      if (r.centerY < zoneMinY || r.centerY > zoneMaxY) continue;
      if (r.width <= sp * 0.65 && r.height <= sp * 0.65) {
        smallDots.add((idx: i, rect: r));
      }
    }

    int? bassTopDotIdx;
    int? bassBotDotIdx;
    double bassDotsX = 0.0;
    for (int i = 0; i < smallDots.length; i++) {
      for (int j = i + 1; j < smallDots.length; j++) {
        final a = smallDots[i];
        final b = smallDots[j];
        if ((a.rect.centerX - b.rect.centerX).abs() > sp * 0.5) continue;
        final upper = a.rect.centerY >= b.rect.centerY ? a : b;
        final lower = a.rect.centerY >= b.rect.centerY ? b : a;
        final upperDiff = (upper.rect.centerY - (line4Y + sp * 0.45)).abs();
        final lowerDiff = (lower.rect.centerY - (line4Y - sp * 0.45)).abs();
        if (upperDiff <= sp * 0.45 && lowerDiff <= sp * 0.45) {
          bassTopDotIdx = upper.idx;
          bassBotDotIdx = lower.idx;
          bassDotsX = math.max(upper.rect.maxX, lower.rect.maxX);
          break;
        }
      }
      if (bassTopDotIdx != null) break;
    }

    // 2b. Buscar curvas de clave en la zona izquierda
    final clefGlyphs = glyphs.where((g) {
      return g.centerX >= zoneMinX &&
          g.centerX <= zoneMaxX &&
          g.centerY >= zoneMinY &&
          g.centerY <= zoneMaxY &&
          g.height >= sp * 1.8;
    }).toList();

    // 2c. Buscar barras verticales paralelas de Clave de Do (Alto / Tenor)
    final cClefBars = <({int idx, OmrLine line})>[];
    for (int i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (!l.isVertical || isSystemStartBar(l)) continue;
      if (l.midX <= staff.startX + 1.0 || l.midX > zoneMaxX) continue;
      if (l.minY < zoneMinY || l.maxY > zoneMaxY) continue;
      if (l.length >= sp * 2.8 && l.length <= sp * 4.8) {
        cClefBars.add((idx: i, line: l));
      }
    }
    cClefBars.sort((a, b) => a.line.midX.compareTo(b.line.midX));

    // Buscar par de barras paralelas cercanas (dx en [0.1*sp .. 1.1*sp])
    ({int idxA, int idxB, double midY, double maxX})? cClefPair;
    for (int i = 0; i + 1 < cClefBars.length; i++) {
      final a = cClefBars[i];
      final b = cClefBars[i + 1];
      final dx = (b.line.midX - a.line.midX).abs();
      if (dx >= sp * 0.1 &&
          dx <= sp * 1.1 &&
          (a.line.midY - b.line.midY).abs() <= sp * 0.5) {
        cClefPair = (
          idxA: a.idx,
          idxB: b.idx,
          midY: (a.line.midY + b.line.midY) / 2.0,
          maxX: math.max(a.line.maxX, b.line.maxX),
        );
        break;
      }
    }

    // Tambien considerar pares de barra + rectangulo vertical delgado (SmuflGlyphPathEngine)
    if (cClefPair == null && cClefBars.isNotEmpty) {
      for (final bar in cClefBars) {
        for (int rIdx = 0; rIdx < rects.length; rIdx++) {
          final r = rects[rIdx];
          if (r.centerX < zoneMinX || r.centerX > zoneMaxX) continue;
          if (r.width <= sp * 0.5 &&
              r.height >= sp * 2.8 &&
              (r.centerX - bar.line.midX).abs() <= sp * 1.1) {
            cClefPair = (
              idxA: bar.idx,
              idxB: -1,
              midY: (bar.line.midY + r.centerY) / 2.0,
              maxX: math.max(bar.line.maxX, r.maxX),
            );
            consumedRectIndices.add(rIdx);
            break;
          }
        }
        if (cClefPair != null) break;
      }
    }

    // Decidir clave final
    theory.ClefType? detected = overrideClef;

    if (detected == null) {
      // Caso 1: Texto explicito SMuFL
      for (final t in texts) {
        if (t.x < zoneMinX || t.x > zoneMaxX) continue;
        if (t.y < zoneMinY || t.y > zoneMaxY) continue;
        final trimmed = t.text.trim();
        if (trimmed == '\u{1D11E}') {
          detected = theory.ClefType.treble;
          trackedMaxX = math.max(trackedMaxX, t.x + sp * 2.0);
          break;
        }
        if (trimmed == '\u{1D122}') {
          detected = theory.ClefType.bass;
          trackedMaxX = math.max(trackedMaxX, t.x + sp * 2.0);
          break;
        }
        if (trimmed == '\u{1D121}') {
          detected = (t.y - staff.lineY[3]).abs() < (t.y - staff.lineY[2]).abs()
              ? theory.ClefType.tenor
              : theory.ClefType.alto;
          trackedMaxX = math.max(trackedMaxX, t.x + sp * 2.0);
          break;
        }
      }
    }

    if (detected == null && bassTopDotIdx != null && bassBotDotIdx != null) {
      detected = theory.ClefType.bass;
    }

    if (detected == null && cClefPair != null) {
      // Evaluar centro vertical combinado (barras + curva adyacente)
      double combinedMidY = cClefPair.midY;
      for (final g in clefGlyphs) {
        if (g.x >= cClefPair.maxX - sp * 0.5 &&
            g.x <= cClefPair.maxX + sp * 1.5) {
          combinedMidY = (combinedMidY + g.centerY) / 2.0;
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
      }
      final distLine3 = (combinedMidY - staff.lineY[2]).abs();
      final distLine4 = (combinedMidY - staff.lineY[3]).abs();
      detected = distLine4 < distLine3
          ? theory.ClefType.tenor
          : theory.ClefType.alto;
    }

    if (detected == null) {
      // Clave de Sol: glifo alto que sobrepasa la Linea 5 o cae bajo la Linea 1
      for (final g in clefGlyphs) {
        final spansBeyondStaff =
            g.height >= sp * 4.5 &&
            (g.maxY > staff.topY + sp * 0.35 ||
                g.minY < staff.bottomY - sp * 0.25);
        if (spansBeyondStaff) {
          detected = theory.ClefType.treble;
          trackedMaxX = math.max(trackedMaxX, g.maxX);
          break;
        }
      }
    }

    if (detected == null) {
      // Buscar espina vertical larga de Clave de Sol sin glifo curvo
      for (int i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (!l.isVertical || isSystemStartBar(l)) continue;
        if (l.midX <= staff.startX + 1.0 || l.midX > zoneMaxX) continue;
        if (l.length >= sp * 4.8 &&
            (l.maxY > staff.topY + sp * 0.35 ||
                l.minY < staff.bottomY - sp * 0.25)) {
          detected = theory.ClefType.treble;
          consumedLineIndices.add(i);
          trackedMaxX = math.max(trackedMaxX, l.maxX);
          break;
        }
      }
    }

    // Marcar como consumidas todas las primitivas que forman parte de la clave detectada
    if (detected != null) {
      if (detected == theory.ClefType.bass) {
        if (bassTopDotIdx != null) consumedRectIndices.add(bassTopDotIdx);
        if (bassBotDotIdx != null) consumedRectIndices.add(bassBotDotIdx);
        trackedMaxX = math.max(trackedMaxX, bassDotsX);
        for (final g in clefGlyphs) {
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
        // Consumir punto ancla en Linea 4 o curvas pequenas de la Clave de Fa
        for (int i = 0; i < rects.length; i++) {
          final r = rects[i];
          if (r.centerX >= zoneMinX &&
              r.centerX <= math.max(trackedMaxX, staff.startX + sp * 3.5) &&
              r.centerY >= staff.bottomY - sp * 0.5 &&
              r.centerY <= staff.topY + sp * 0.5) {
            consumedRectIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, r.maxX);
          }
        }
      } else if (detected == theory.ClefType.alto ||
          detected == theory.ClefType.tenor) {
        if (cClefPair != null) {
          consumedLineIndices.add(cClefPair.idxA);
          if (cClefPair.idxB >= 0) consumedLineIndices.add(cClefPair.idxB);
          trackedMaxX = math.max(trackedMaxX, cClefPair.maxX);
        }
        for (final g in clefGlyphs) {
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
        for (int i = 0; i < rects.length; i++) {
          final r = rects[i];
          if (r.centerX >= zoneMinX &&
              r.centerX <=
                  math.max(trackedMaxX + sp * 0.5, staff.startX + sp * 3.5) &&
              r.centerY >= zoneMinY &&
              r.centerY <= zoneMaxY) {
            consumedRectIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, r.maxX);
          }
        }
      } else {
        // Clave de Sol: consumir punto terminal inferior y posibles rectangulos dentro del glifo
        for (final g in clefGlyphs) {
          trackedMaxX = math.max(trackedMaxX, g.maxX);
        }
        for (int i = 0; i < lines.length; i++) {
          final l = lines[i];
          if (isSystemStartBar(l)) continue;
          if (l.minX >= zoneMinX &&
              l.maxX <=
                  math.max(trackedMaxX + sp * 0.5, staff.startX + sp * 2.5) &&
              (l.minY < staff.bottomY || l.maxY > staff.topY)) {
            consumedLineIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, l.maxX);
          }
        }
        for (int i = 0; i < rects.length; i++) {
          final r = rects[i];
          if (r.centerX >= zoneMinX &&
              r.centerX <=
                  math.max(trackedMaxX + sp * 0.3, staff.startX + sp * 2.5) &&
              r.centerY >= zoneMinY &&
              r.centerY <= zoneMaxY &&
              (r.centerY < staff.bottomY || r.width < sp * 0.65)) {
            consumedRectIndices.add(i);
            trackedMaxX = math.max(trackedMaxX, r.maxX);
          }
        }
      }
    }

    return (
      clef: detected,
      clefEndX: detected != null ? trackedMaxX + 1.0 : staff.startX,
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Deteccion de Alteraciones (#, b, n) y Armadura de Clave
  // ---------------------------------------------------------------------------

  List<_DetectedAccidental> _detectVectorAccidentalsForStaff({
    required StaffSystem staff,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final minY = staff.bottomY - sp * 4.5;
    final maxY = staff.topY + sp * 4.5;

    final verticalCandidates = <({int idx, OmrLine line})>[];
    final crossbarCandidates = <({int idx, OmrLine line})>[];

    for (int i = 0; i < lines.length; i++) {
      if (consumedLineIndices.contains(i)) continue;
      final l = lines[i];
      if (l.midX < staff.startX || l.midX > staff.endX) continue;
      if (l.maxY < minY || l.minY > maxY) continue;

      if (l.isVertical && l.length >= sp * 0.9 && l.length <= sp * 3.0) {
        verticalCandidates.add((idx: i, line: l));
      } else if (!l.isVertical &&
          l.length >= sp * 0.35 &&
          l.length <= sp * 1.8 &&
          (l.maxY - l.minY) <= sp * 0.8) {
        // Excluir lineas del propio pentagrama
        final onStaffLine = staff.lineY.any(
          (ly) => (l.midY - ly).abs() <= 1.2 && l.length >= 25.0,
        );
        if (!onStaffLine) {
          crossbarCandidates.add((idx: i, line: l));
        }
      }
    }

    verticalCandidates.sort((a, b) => a.line.midX.compareTo(b.line.midX));
    final usedLines = <int>{};
    final usedRects = <int>{};
    final detected = <_DetectedAccidental>[];

    // 3a. Sostenidos (#) y Becuadros (n): pares de barras verticales cruzadas por 2 travesanos
    for (int i = 0; i < verticalCandidates.length; i++) {
      final v1 = verticalCandidates[i];
      if (usedLines.contains(v1.idx)) continue;

      for (int j = i + 1; j < verticalCandidates.length; j++) {
        final v2 = verticalCandidates[j];
        if (usedLines.contains(v2.idx)) continue;

        final dx = v2.line.midX - v1.line.midX;
        if (dx > sp * 1.0) break;
        if (dx < sp * 0.2) continue;

        if ((v1.line.midY - v2.line.midY).abs() > sp * 0.95) continue;

        final pairMinX = v1.line.midX - sp * 0.55;
        final pairMaxX = v2.line.midX + sp * 0.55;
        final pairMinY = math.min(v1.line.minY, v2.line.minY);
        final pairMaxY = math.max(v1.line.maxY, v2.line.maxY);

        final bars = <({int idx, OmrLine line})>[];
        for (final cb in crossbarCandidates) {
          if (usedLines.contains(cb.idx)) continue;
          if (cb.line.minX <= v1.line.midX + 1.2 &&
              cb.line.maxX >= v2.line.midX - 1.2 &&
              cb.line.minX >= pairMinX - sp * 0.3 &&
              cb.line.maxX <= pairMaxX + sp * 0.3 &&
              cb.line.midY >= pairMinY &&
              cb.line.midY <= pairMaxY) {
            bars.add(cb);
          }
        }

        if (bars.length >= 2) {
          // Distinguir sostenido (#) vs becuadro (n)
          final v1OverhangTop = v1.line.maxY - v2.line.maxY;
          final v2OverhangBot = v1.line.minY - v2.line.minY;
          final avgSpan = (v1.line.length + v2.line.length) / 2.0;
          final barsInsideExactly = bars.every(
            (b) =>
                b.line.minX >= v1.line.midX - 1.2 &&
                b.line.maxX <= v2.line.midX + 1.2,
          );
          final isNatural =
              (v1OverhangTop > sp * 0.2 && v2OverhangBot > sp * 0.2) ||
              (barsInsideExactly &&
                  bars.every((b) => b.line.length <= dx * 1.35));

          final pitchY =
              bars.map((b) => b.line.midY).reduce((a, b) => a + b) /
              bars.length;
          final consumedL = <int>{v1.idx, v2.idx, ...bars.map((b) => b.idx)};
          usedLines.addAll(consumedL);

          if (avgSpan >= sp * 0.9) {
            detected.add(
              _DetectedAccidental(
                kind: isNatural
                    ? _AccidentalKind.natural
                    : _AccidentalKind.sharp,
                centerX: (v1.line.midX + v2.line.midX) / 2.0,
                pitchY: pitchY,
                minX: math.min(
                  v1.line.minX,
                  bars.map((b) => b.line.minX).reduce(math.min),
                ),
                maxX: math.max(
                  v2.line.maxX,
                  bars.map((b) => b.line.maxX).reduce(math.max),
                ),
                consumedLineIndices: consumedL,
                consumedRectIndices: const {},
              ),
            );
          }
          break;
        }
      }
    }

    // 3b. Bemoles (b): plica vertical izquierda + bucle inferior derecho
    for (final v in verticalCandidates) {
      if (usedLines.contains(v.idx)) continue;

      for (int rIdx = 0; rIdx < rects.length; rIdx++) {
        if (consumedRectIndices.contains(rIdx) || usedRects.contains(rIdx)) {
          continue;
        }
        final r = rects[rIdx];
        if (r.width < sp * 0.25 ||
            r.width > sp * 1.15 ||
            r.height < sp * 0.35 ||
            r.height > sp * 1.15) {
          continue;
        }

        // Bucle a la derecha del trazo vertical, en la mitad inferior de la plica
        final touchesLeftStem =
            r.x >= v.line.midX - sp * 0.3 && r.x <= v.line.midX + sp * 0.4;
        final inLowerHalf =
            r.centerY <= v.line.midY + sp * 0.2 &&
            r.y >= v.line.minY - sp * 0.35;
        final stemExtendsAbove = (v.line.maxY - r.maxY) >= sp * 0.35;

        if (touchesLeftStem && inLowerHalf && stemExtendsAbove) {
          usedLines.add(v.idx);
          usedRects.add(rIdx);
          detected.add(
            _DetectedAccidental(
              kind: _AccidentalKind.flat,
              centerX: r.centerX,
              pitchY: r.centerY,
              minX: math.min(v.line.minX, r.x),
              maxX: r.maxX,
              consumedLineIndices: {v.idx},
              consumedRectIndices: {rIdx},
            ),
          );
          break;
        }
      }
    }

    detected.sort((a, b) => a.centerX.compareTo(b.centerX));
    return detected;
  }

  ({bool hasKeySig, int fifths, double keySigEndX})
  _detectKeySignatureForStaff({
    required StaffSystem staff,
    required theory.ClefType clef,
    required double clefEndX,
    required List<_DetectedAccidental> vectorAccidentals,
    required List<({double cx, double pitchY, _AccidentalKind kind})>
    bitmapAccidentals,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final maxKeyEndX = math.min(staff.endX, clefEndX + sp * 12.0);

    // Combinar candidatos en el rango de armadura
    final candidates =
        <
            ({
              double cx,
              double pitchY,
              double maxX,
              _AccidentalKind kind,
              _DetectedAccidental? vec,
            })
          >[
            for (final acc in vectorAccidentals)
              if (acc.centerX > clefEndX - 1.0 &&
                  acc.centerX <= maxKeyEndX &&
                  acc.kind != _AccidentalKind.natural)
                (
                  cx: acc.centerX,
                  pitchY: acc.pitchY,
                  maxX: acc.maxX,
                  kind: acc.kind,
                  vec: acc,
                ),
            for (final bAcc in bitmapAccidentals)
              if (bAcc.cx > clefEndX - 1.0 &&
                  bAcc.cx <= maxKeyEndX &&
                  bAcc.kind != _AccidentalKind.natural)
                (
                  cx: bAcc.cx,
                  pitchY: bAcc.pitchY,
                  maxX: bAcc.cx + sp * 0.5,
                  kind: bAcc.kind,
                  vec: null,
                ),
          ]
          ..sort((a, b) => a.cx.compareTo(b.cx));

    if (candidates.isEmpty) {
      return (hasKeySig: false, fifths: 0, keySigEndX: clefEndX);
    }

    final firstKind = candidates.first.kind;
    final expectedSteps = firstKind == _AccidentalKind.sharp
        ? (_canonicalSharpsByClef[clef] ??
              _canonicalSharpsByClef[theory.ClefType.treble]!)
        : (_canonicalFlatsByClef[clef] ??
              _canonicalFlatsByClef[theory.ClefType.treble]!);

    int matchedCount = 0;
    double lastAccMaxX = clefEndX;
    double prevX = clefEndX;

    for (final cand in candidates) {
      if (matchedCount >= 7) break;
      if (cand.kind != firstKind) break;
      if (matchedCount > 0 && (cand.cx - prevX) > sp * 2.6) break;

      final step = ((cand.pitchY - staff.bottomY) / (sp / 2.0)).round();
      if (step != expectedSteps[matchedCount]) {
        break;
      }

      matchedCount++;
      prevX = cand.cx;
      lastAccMaxX = math.max(lastAccMaxX, cand.maxX);
      if (cand.vec != null) {
        consumedLineIndices.addAll(cand.vec!.consumedLineIndices);
        consumedRectIndices.addAll(cand.vec!.consumedRectIndices);
      }
    }

    if (matchedCount == 0) {
      return (hasKeySig: false, fifths: 0, keySigEndX: clefEndX);
    }

    final fifths = firstKind == _AccidentalKind.sharp
        ? matchedCount
        : -matchedCount;
    return (hasKeySig: true, fifths: fifths, keySigEndX: lastAccMaxX + 1.5);
  }

  // ---------------------------------------------------------------------------
  // 4. Deteccion de Metrica / Compas (TimeSignature)
  // ---------------------------------------------------------------------------

  ({TimeSignature? timeSignature, double meterEndX})
  _detectTimeSignatureForStaff({
    required StaffSystem staff,
    required double searchStartX,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required List<OmrTextElement> texts,
    required List<({double cx, double cy, int digit})> bitmapDigits,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final sp = staff.staffSpace;
    final zoneMinX = math.max(staff.startX, searchStartX - sp * 0.5);
    final zoneMaxX = math.min(staff.endX, searchStartX + sp * 7.0);
    final staffMidY = staff.lineY[2]; // Linea 3

    // 4a. Textos PDF en la cabecera del pentagrama (ej. CanonicalPdfExporter)
    final headerTexts = texts.where((t) {
      return t.x >= zoneMinX &&
          t.x <= zoneMaxX &&
          t.y >= staff.bottomY - sp &&
          t.y <= staff.topY + sp;
    }).toList();

    if (headerTexts.isNotEmpty) {
      final upper = headerTexts
          .where((t) => t.y >= staff.bottomY + sp * 1.5)
          .toList();
      final lower = headerTexts
          .where((t) => t.y < staff.bottomY + sp * 1.5)
          .toList();

      if (upper.isNotEmpty && lower.isNotEmpty) {
        upper.sort((a, b) => a.x.compareTo(b.x));
        lower.sort((a, b) => a.x.compareTo(b.x));
        final numVal = int.tryParse(upper.first.text.trim());
        final denVal = int.tryParse(lower.first.text.trim());
        if (numVal != null &&
            denVal != null &&
            numVal >= 1 &&
            numVal <= 32 &&
            _isValidMeterDenominator(denVal)) {
          final endX = math.max(upper.first.x, lower.first.x) + sp * 1.8;
          return (
            timeSignature: TimeSignature(numVal, denVal),
            meterEndX: endX,
          );
        }
      }

      for (final t in headerTexts) {
        final raw = t.text.trim();
        if (raw == 'C') {
          return (
            timeSignature: TimeSignature.commonTime44,
            meterEndX: t.x + sp * 1.8,
          );
        }
        final slashMatch = RegExp(r'^(\d+)/(\d+)$').firstMatch(raw);
        if (slashMatch != null) {
          final numVal = int.parse(slashMatch.group(1)!);
          final denVal = int.parse(slashMatch.group(2)!);
          if (_isValidMeterDenominator(denVal)) {
            return (
              timeSignature: TimeSignature(numVal, denVal),
              meterEndX: t.x + sp * 2.0,
            );
          }
        }
      }
    }

    // 4b. Digitos rasterizados de bitmap en zona de compas
    if (bitmapDigits.isNotEmpty) {
      final inZone = bitmapDigits
          .where((d) => d.cx >= zoneMinX && d.cx <= zoneMaxX)
          .toList();
      final upper = inZone.where((d) => d.cy >= staffMidY).toList()
        ..sort((a, b) => a.cx.compareTo(b.cx));
      final lower = inZone.where((d) => d.cy < staffMidY).toList()
        ..sort((a, b) => a.cx.compareTo(b.cx));

      if (upper.isNotEmpty && lower.isNotEmpty) {
        final numVal = _combineRowDigits(upper, sp);
        final denVal = _combineRowDigits(lower, sp);
        if (numVal != null &&
            denVal != null &&
            numVal >= 1 &&
            numVal <= 32 &&
            _isValidMeterDenominator(denVal)) {
          final maxCx = [
            ...upper.map((d) => d.cx),
            ...lower.map((d) => d.cx),
          ].reduce(math.max);
          return (
            timeSignature: TimeSignature(numVal, denVal),
            meterEndX: maxCx + sp * 1.2,
          );
        }
      }
    }

    // 4c. Digitos trazados con lineas vectoriales (ej. 7 segmentos sin BT..ET)
    final meterLineCandidates = <({int idx, OmrLine line})>[];
    for (int i = 0; i < lines.length; i++) {
      if (consumedLineIndices.contains(i)) continue;
      final l = lines[i];
      if (l.minX < zoneMinX || l.maxX > zoneMaxX) continue;
      if (l.maxY < staff.bottomY - sp * 0.5 || l.minY > staff.topY + sp * 0.5) {
        continue;
      }
      final onStaffLine = staff.lineY.any(
        (ly) =>
            l.isHorizontal && (l.midY - ly).abs() <= 1.2 && l.length >= 25.0,
      );
      if (onStaffLine) continue;
      if (l.length >= sp * 0.3 && l.length <= sp * 2.4) {
        meterLineCandidates.add((idx: i, line: l));
      }
    }

    if (meterLineCandidates.length >= 4) {
      final upperLines = meterLineCandidates
          .where((e) => e.line.midY >= staffMidY)
          .toList();
      final lowerLines = meterLineCandidates
          .where((e) => e.line.midY < staffMidY)
          .toList();

      // Separar por mitad superior e inferior sin traslape en Linea 3
      final strictUpper = meterLineCandidates
          .where((e) => e.line.minY > staffMidY)
          .toList();
      final strictLower = meterLineCandidates
          .where((e) => e.line.maxY < staffMidY)
          .toList();

      final uList = strictUpper.length >= 2 ? strictUpper : upperLines;
      final lList = strictLower.length >= 2 ? strictLower : lowerLines;

      final upperClusters = _clusterHorizontalLines(uList, sp * 0.8);
      final lowerClusters = _clusterHorizontalLines(lList, sp * 0.8);

      if (upperClusters.isNotEmpty && lowerClusters.isNotEmpty) {
        final numDigits = <({double cx, double cy, int digit})>[];
        final denDigits = <({double cx, double cy, int digit})>[];

        for (final cluster in upperClusters) {
          final digit = _classifyVectorStrokeDigit(
            cluster.map((e) => e.line).toList(),
          );
          if (digit != null) {
            final cx =
                cluster.map((e) => e.line.midX).reduce((a, b) => a + b) /
                cluster.length;
            final cy =
                cluster.map((e) => e.line.midY).reduce((a, b) => a + b) /
                cluster.length;
            numDigits.add((cx: cx, cy: cy, digit: digit));
          }
        }
        for (final cluster in lowerClusters) {
          final digit = _classifyVectorStrokeDigit(
            cluster.map((e) => e.line).toList(),
          );
          if (digit != null) {
            final cx =
                cluster.map((e) => e.line.midX).reduce((a, b) => a + b) /
                cluster.length;
            final cy =
                cluster.map((e) => e.line.midY).reduce((a, b) => a + b) /
                cluster.length;
            denDigits.add((cx: cx, cy: cy, digit: digit));
          }
        }

        final numVal = _combineRowDigits(numDigits, sp);
        final denVal = _combineRowDigits(denDigits, sp);
        if (numVal != null &&
            denVal != null &&
            numVal >= 1 &&
            numVal <= 32 &&
            _isValidMeterDenominator(denVal)) {
          for (final e in [...uList, ...lList]) {
            consumedLineIndices.add(e.idx);
          }
          final maxX = [
            ...uList,
            ...lList,
          ].map((e) => e.line.maxX).reduce(math.max);
          return (
            timeSignature: TimeSignature(numVal, denVal),
            meterEndX: maxX + 2.0,
          );
        }
      }
    }

    return (timeSignature: null, meterEndX: searchStartX);
  }

  bool _isValidMeterDenominator(int d) =>
      d == 1 || d == 2 || d == 4 || d == 8 || d == 16 || d == 32;

  int? _combineRowDigits(
    List<({double cx, double cy, int digit})> digits,
    double sp,
  ) {
    if (digits.isEmpty) return null;
    final sorted = [...digits]..sort((a, b) => a.cx.compareTo(b.cx));
    int acc = sorted.first.digit;
    double prevX = sorted.first.cx;
    for (int i = 1; i < sorted.length; i++) {
      if ((sorted[i].cx - prevX) <= sp * 1.6) {
        acc = acc * 10 + sorted[i].digit;
        prevX = sorted[i].cx;
      } else {
        break;
      }
    }
    return acc;
  }

  List<List<({int idx, OmrLine line})>> _clusterHorizontalLines(
    List<({int idx, OmrLine line})> items,
    double gapThreshold,
  ) {
    if (items.isEmpty) return const [];
    final sorted = [...items]
      ..sort((a, b) => a.line.minX.compareTo(b.line.minX));
    final clusters = <List<({int idx, OmrLine line})>>[
      [sorted.first],
    ];
    double currentMaxX = sorted.first.line.maxX;
    for (int i = 1; i < sorted.length; i++) {
      final item = sorted[i];
      if (item.line.minX <= currentMaxX + gapThreshold) {
        clusters.last.add(item);
        if (item.line.maxX > currentMaxX) currentMaxX = item.line.maxX;
      } else {
        clusters.add([item]);
        currentMaxX = item.line.maxX;
      }
    }
    return clusters;
  }

  // ---------------------------------------------------------------------------
  // 5. Deteccion de Barras de Compas y Notas en el Compas
  // ---------------------------------------------------------------------------

  /// Detecta las barras de compas verticales dentro del rango de un pentagrama.
  List<double> _detectBarlinesForStaff(
    List<OmrLine> lines,
    List<OmrRect> rects,
    StaffSystem staff, {
    double? minBarX,
    Set<int> consumedLineIndices = const {},
  }) {
    final tol = math.max(2.0, staff.staffSpace * 0.25);
    final leftLimit = minBarX ?? (staff.startX + 10.0);

    final vLines = <OmrLine>[];
    for (int i = 0; i < lines.length; i++) {
      if (consumedLineIndices.contains(i)) continue;
      final l = lines[i];
      if (!l.isVertical) continue;
      final spansFullStaff =
          l.minY <= (staff.bottomY + tol) && l.maxY >= (staff.topY - tol);
      if (!spansFullStaff) continue;

      // Excluir plicas verticales adheridas a una cabeza de nota
      final isStemOfNote = rects.any((r) {
        final nearX = (l.midX - r.centerX).abs() <= (r.width * 0.75 + 2.0);
        if (!nearX) return false;
        return (l.minY - r.centerY).abs() <= staff.staffSpace * 0.4 ||
            (l.maxY - r.centerY).abs() <= staff.staffSpace * 0.4;
      });
      if (!isStemOfNote) {
        vLines.add(l);
      }
    }

    vLines.sort((a, b) => a.midX.compareTo(b.midX));

    final barlineX = <double>[];
    for (final vl in vLines) {
      if (vl.midX > leftLimit && vl.midX < staff.endX - 10.0) {
        if (barlineX.isEmpty || (vl.midX - barlineX.last).abs() > 10.0) {
          barlineX.add(vl.midX);
        }
      } else if (vl.midX >= staff.endX - 10.0 && vl.midX <= staff.endX + 5.0) {
        if (barlineX.isEmpty || (vl.midX - barlineX.last).abs() > 10.0) {
          barlineX.add(vl.midX);
        }
      }
    }

    return barlineX;
  }

  /// Encuentra y mapea notas dentro de una region horizontal especifica del pentagrama,
  /// infiriendo su duracion real (16, 8, 4, 2, 1 ticks) y altura diatonica segun clave y armadura.
  List<HierarchicalNote> _findNotesInStaffRegion({
    required List<OmrRect> rects,
    required List<OmrLine> lines,
    required StaffSystem staff,
    StaffSystem? aboveStaff,
    StaffSystem? belowStaff,
    required List<double> barlineXs,
    required double startX,
    required double endX,
    required int maxTicks,
    required theory.ClefType clef,
    required int keySignatureFifths,
    required List<_DetectedAccidental> accidentals,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
  }) {
    final minDim = staff.staffSpace * 0.4;
    final maxDim = staff.staffSpace * 2.5;
    final maxVerticalReach = staff.staffSpace * 5.0;

    final lowerYLimit = belowStaff != null
        ? math.max(
            staff.bottomY - maxVerticalReach,
            (staff.bottomY + belowStaff.topY) / 2.0,
          )
        : staff.bottomY - maxVerticalReach;
    final upperYLimit = aboveStaff != null
        ? math.min(
            staff.topY + maxVerticalReach,
            (staff.topY + aboveStaff.bottomY) / 2.0,
          )
        : staff.topY + maxVerticalReach;

    final candidates = <OmrRect>[];
    for (int i = 0; i < rects.length; i++) {
      if (consumedRectIndices.contains(i)) continue;
      final r = rects[i];
      final inX = r.centerX >= startX && r.centerX < endX;
      final inY = r.centerY >= lowerYLimit && r.centerY <= upperYLimit;
      final hasSize =
          r.width >= minDim &&
          r.width <= maxDim &&
          r.height >= minDim &&
          r.height <= maxDim;
      // Filtrar barras planas de silencio (redonda/blanca) con relacion ancho/alto > 2.2
      final aspectRatio = r.height > 0 ? (r.width / r.height) : 99.0;
      final isNotFlatRest =
          aspectRatio <= 2.2 && r.height >= (staff.staffSpace * 0.45);
      if (inX && inY && hasSize && isNotFlatRest) {
        candidates.add(r);
      }
    }

    if (candidates.isEmpty) {
      return [HierarchicalNote.rest(startTick: 0, durationTicks: maxTicks)];
    }

    candidates.sort((a, b) => a.centerX.compareTo(b.centerX));

    // Pre-filtrar lineas candidatas a plicas y corchetes/barras en la vecindad del compas
    final marginX = staff.staffSpace * 2.5;
    final regionLines = <OmrLine>[];
    for (int i = 0; i < lines.length; i++) {
      if (consumedLineIndices.contains(i)) continue;
      final l = lines[i];
      if (l.maxX < startX - marginX || l.minX > endX + marginX) continue;
      if (l.maxY < lowerYLimit - staff.staffSpace * 5.0 ||
          l.minY > upperYLimit + staff.staffSpace * 5.0) {
        continue;
      }
      if (l.isHorizontal && l.length >= 40.0) {
        final onStaffLine = staff.lineY.any((ly) => (l.midY - ly).abs() <= 1.5);
        if (onStaffLine) continue;
      }
      if (l.isVertical) {
        final tol = math.max(2.0, staff.staffSpace * 0.25);
        final spansStaff =
            l.minY <= (staff.bottomY + tol) && l.maxY >= (staff.topY - tol);
        final atBarline =
            barlineXs.any((bx) => (l.midX - bx).abs() <= 2.5) ||
            (l.midX - staff.startX).abs() <= 2.5 ||
            (l.midX - staff.endX).abs() <= 2.5;
        if (spansStaff && atBarline) continue;
      }
      regionLines.add(l);
    }

    final stemLines = regionLines
        .where((l) => l.isVertical && l.length >= staff.staffSpace * 1.6)
        .toList();
    final flagOrBeamLines = regionLines
        .where((l) => !l.isVertical && l.length >= staff.staffSpace * 0.4)
        .toList();

    // Alteraciones vigentes en el compas segun la armadura de clave
    final measureStepAlters = _keySignatureAlterationsByStep(
      keySignatureFifths,
    );
    final measureAccidentals = accidentals
        .where((a) => a.centerX >= startX && a.centerX < endX)
        .toList();

    final notes = <HierarchicalNote>[];
    int currentTick = 0;

    for (int i = 0; i < candidates.length; i++) {
      if (currentTick >= maxTicks) break;

      final c = candidates[i];

      // Buscar alteracion incidental inmediatamente a la izquierda de la cabeza de nota
      _AccidentalKind? inlineAcc;
      for (final acc in measureAccidentals) {
        final dx = c.centerX - acc.centerX;
        final dy = (c.centerY - acc.pitchY).abs();
        if (dx > staff.staffSpace * 0.2 &&
            dx <= staff.staffSpace * 2.5 &&
            dy <= staff.staffSpace * 0.55) {
          inlineAcc = acc.kind;
        }
      }

      final noteName = _mapYToSolfegeNote(
        c.centerY,
        staff,
        clef: clef,
        measureStepAlters: measureStepAlters,
        inlineAccidental: inlineAcc,
      );
      final inferredDuration = _inferNoteDurationTicks(
        notehead: c,
        stemLines: stemLines,
        flagOrBeamLines: flagOrBeamLines,
        staff: staff,
      );
      final effectiveDuration = math.min(
        inferredDuration,
        maxTicks - currentTick,
      );

      notes.add(
        HierarchicalNote.note(
          startTick: currentTick,
          durationTicks: effectiveDuration,
          noteName: noteName,
        ),
      );

      currentTick += effectiveDuration;
    }

    if (currentTick < maxTicks) {
      notes.add(
        HierarchicalNote.rest(
          startTick: currentTick,
          durationTicks: maxTicks - currentTick,
        ),
      );
    }

    return notes;
  }

  /// Infiere la duracion en ticks (16, 8, 4, 2, 1) a partir del relleno de cabeza,
  /// presencia de plica vertical y numero de corchetes/barras adheridos a la punta.
  int _inferNoteDurationTicks({
    required OmrRect notehead,
    required List<OmrLine> stemLines,
    required List<OmrLine> flagOrBeamLines,
    required StaffSystem staff,
  }) {
    final stem = _findAttachedStem(
      notehead: notehead,
      stemLines: stemLines,
      staff: staff,
    );

    if (!notehead.isFilled) {
      return (stem == null) ? 16 : 8;
    }

    if (stem == null) {
      return 4;
    }

    final attachmentCount = _countStemTipAttachments(
      notehead: notehead,
      stem: stem,
      flagOrBeamLines: flagOrBeamLines,
      staff: staff,
    );

    if (attachmentCount >= 2) return 1;
    if (attachmentCount == 1) return 2;
    return 4;
  }

  /// Busca la plica vertical adherida al borde izquierdo o derecho de [notehead].
  OmrLine? _findAttachedStem({
    required OmrRect notehead,
    required List<OmrLine> stemLines,
    required StaffSystem staff,
  }) {
    final stemTolX = math.max(2.5, staff.staffSpace * 0.4);
    final stemTolY = staff.staffSpace * 0.85;
    final minStemReach = staff.staffSpace * 1.4;

    OmrLine? bestStem;
    double bestScore = double.infinity;

    for (final l in stemLines) {
      if (l.midX < notehead.x - stemTolX ||
          l.midX > notehead.x + notehead.width + stemTolX) {
        continue;
      }

      final isUp =
          (l.minY - notehead.centerY).abs() <= stemTolY &&
          l.maxY > notehead.centerY + minStemReach;
      final isDown =
          (l.maxY - notehead.centerY).abs() <= stemTolY &&
          l.minY < notehead.centerY - minStemReach;
      if (!isUp && !isDown) continue;

      double xOutsideBox = 0.0;
      if (l.midX < notehead.x) {
        xOutsideBox = notehead.x - l.midX;
      } else if (l.midX > notehead.x + notehead.width) {
        xOutsideBox = l.midX - (notehead.x + notehead.width);
      }

      final anchorDeltaY = math.min(
        (l.minY - notehead.centerY).abs(),
        (l.maxY - notehead.centerY).abs(),
      );
      final score = (xOutsideBox * 3.0) + anchorDeltaY;

      if (score < bestScore) {
        bestScore = score;
        bestStem = l;
      }
    }

    return bestStem;
  }

  /// Cuenta corchetes (flags) y barras (beams) distintos en la punta de [stem].
  int _countStemTipAttachments({
    required OmrRect notehead,
    required OmrLine stem,
    required List<OmrLine> flagOrBeamLines,
    required StaffSystem staff,
  }) {
    final stemX = stem.midX;
    final isStemUp =
        (stem.maxY - notehead.centerY).abs() >
        (notehead.centerY - stem.minY).abs();
    final stemTipY = isStemUp ? stem.maxY : stem.minY;
    final stemLen = stem.length;
    final tipWindow = math.max(staff.staffSpace * 1.6, stemLen * 0.48);
    final minDistFromNotehead = stemLen * 0.42;
    final beamSpanThreshold = staff.staffSpace * 1.4;

    final matchedAnchorsY = <double>[];

    for (final seg in flagOrBeamLines) {
      final horizSpan = seg.maxX - seg.minX;
      final isLongBeam =
          horizSpan >= beamSpanThreshold &&
          seg.minX <= stemX + 2.0 &&
          seg.maxX >= stemX - 2.0;

      double anchorY;
      if (isLongBeam) {
        final dx = seg.x2 - seg.x1;
        if (dx.abs() < 1e-6) {
          anchorY = seg.midY;
        } else {
          final t = ((stemX - seg.x1) / dx).clamp(0.0, 1.0);
          anchorY = seg.y1 + t * (seg.y2 - seg.y1);
        }
      } else {
        final d1X = (seg.x1 - stemX).abs();
        final d2X = (seg.x2 - stemX).abs();
        final nearIsP1 = d1X <= d2X;
        final nearDistX = nearIsP1 ? d1X : d2X;
        if (nearDistX > 1.2) continue;

        final nearX = nearIsP1 ? seg.x1 : seg.x2;
        final nearY = nearIsP1 ? seg.y1 : seg.y2;
        final farX = nearIsP1 ? seg.x2 : seg.x1;
        final farY = nearIsP1 ? seg.y2 : seg.y1;

        final isReturnLeg = flagOrBeamLines.any((other) {
          if (identical(other, seg)) return false;
          final connectsFarToP1 =
              ((other.x1 - farX).abs() <= 0.8 &&
              (other.y1 - farY).abs() <= 0.8 &&
              (other.x2 - stemX).abs() < nearDistX);
          final connectsFarToP2 =
              ((other.x2 - farX).abs() <= 0.8 &&
              (other.y2 - farY).abs() <= 0.8 &&
              (other.x1 - stemX).abs() < nearDistX);
          return connectsFarToP1 || connectsFarToP2;
        });
        if (isReturnLeg) continue;

        if ((farX - nearX).abs() < staff.staffSpace * 0.35) continue;
        anchorY = nearY;
      }

      if ((anchorY - stemTipY).abs() <= tipWindow &&
          (anchorY - notehead.centerY).abs() >= minDistFromNotehead) {
        matchedAnchorsY.add(anchorY);
      }
    }

    if (matchedAnchorsY.isEmpty) return 0;

    matchedAnchorsY.sort();
    final clusterTol = staff.staffSpace * 0.5;
    int clusters = 1;
    double lastClusterY = matchedAnchorsY.first;

    for (int i = 1; i < matchedAnchorsY.length; i++) {
      if ((matchedAnchorsY[i] - lastClusterY).abs() > clusterTol) {
        clusters++;
        lastClusterY = matchedAnchorsY[i];
      }
    }

    return clusters;
  }

  /// Mapea la coordenada Y al nombre silabico de nota segun la clave activa
  /// (`treble`, `bass`, `alto`, `tenor`), la armadura y la alteracion incidental.
  String _mapYToSolfegeNote(
    double y,
    StaffSystem staff, {
    required theory.ClefType clef,
    required Map<theory.PitchStep, int> measureStepAlters,
    _AccidentalKind? inlineAccidental,
  }) {
    final deltaHalfSpaces = ((y - staff.bottomY) / (staff.staffSpace / 2.0))
        .round();
    // Paso diatonico absoluto de la Linea 1 por clave:
    // - treble: Mi4 (4*7 + 2 = 30)
    // - bass:   Sol2 (2*7 + 4 = 18)
    // - alto:   Fa3 (3*7 + 3 = 24)
    // - tenor:  Re3 (3*7 + 1 = 22)
    final int refAbsStep = switch (clef) {
      theory.ClefType.bass => 18,
      theory.ClefType.tenor => 22,
      theory.ClefType.alto => 24,
      _ => 30,
    };

    final int noteAbsStep = refAbsStep + deltaHalfSpaces;
    final int octave = (noteAbsStep / 7).floor();
    final int stepInOctave = noteAbsStep - (octave * 7);
    final step = theory.PitchStep.fromDiatonicIndex(stepInOctave);

    if (inlineAccidental != null) {
      measureStepAlters[step] = switch (inlineAccidental) {
        _AccidentalKind.sharp => 1,
        _AccidentalKind.flat => -1,
        _AccidentalKind.natural => 0,
      };
    }

    final alter = measureStepAlters[step] ?? 0;
    final accStr = alter > 0
        ? '#' * alter
        : (alter < 0 ? 'b' * alter.abs() : '');

    return '${step.solfegeName}$accStr$octave';
  }

  Map<theory.PitchStep, int> _keySignatureAlterationsByStep(int fifths) {
    final clamped = fifths.clamp(-7, 7);
    final map = <theory.PitchStep, int>{
      for (final step in theory.PitchStep.values) step: 0,
    };
    if (clamped > 0) {
      for (int i = 0; i < clamped; i++) {
        map[_sharpOrder[i]] = 1;
      }
    } else if (clamped < 0) {
      for (int i = 0; i < -clamped; i++) {
        map[_flatOrder[i]] = -1;
      }
    }
    return map;
  }

  // ---------------------------------------------------------------------------
  // 6. Clasificador de Digitos (Vector Stroke y Bitmap 15x21)
  // ---------------------------------------------------------------------------

  int? _classifyVectorStrokeDigit(List<OmrLine> segs) {
    if (segs.isEmpty) return null;
    double minX = double.infinity;
    double maxX = -double.infinity;
    double minY = double.infinity;
    double maxY = -double.infinity;

    for (final s in segs) {
      if (s.minX < minX) minX = s.minX;
      if (s.maxX > maxX) maxX = s.maxX;
      if (s.minY < minY) minY = s.minY;
      if (s.maxY > maxY) maxY = s.maxY;
    }

    final bw = maxX - minX;
    final bh = maxY - minY;
    if (bh <= 1.0) return null;
    if (bw / bh <= 0.36) return 1;

    const gw = 15;
    const gh = 21;
    final grid = Uint8List(gw * gh);
    final padX = math.max(bw, 1.0);

    for (final s in segs) {
      final steps = math.max(12, (s.length * 2.0).ceil());
      for (int k = 0; k <= steps; k++) {
        final t = k / steps;
        final px = s.x1 + t * (s.x2 - s.x1);
        final py = s.y1 + t * (s.y2 - s.y1);
        final col = (((px - minX) / padX) * (gw - 1)).round().clamp(0, gw - 1);
        final row = ((1.0 - ((py - minY) / bh)) * (gh - 1)).round().clamp(
          0,
          gh - 1,
        );
        grid[row * gw + col] = 1;
      }
    }

    return _classifyNormalizedGrid15x21(grid, origWidth: bw, origHeight: bh);
  }

  int? _classifyBinaryComponentDigit(
    _RasterComponent comp,
    Uint8List cleaned,
    int imgW,
  ) {
    final bw = comp.width.toDouble();
    final bh = comp.height.toDouble();
    if (bh <= 2.0) return null;
    if (bw / bh <= 0.36) return 1;

    const gw = 15;
    const gh = 21;
    final grid = Uint8List(gw * gh);

    for (int gr = 0; gr < gh; gr++) {
      final srcRow =
          comp.minRow + ((gr / (gh - 1)) * (comp.height - 1)).round();
      for (int gc = 0; gc < gw; gc++) {
        final srcCol =
            comp.minCol + ((gc / (gw - 1)) * (comp.width - 1)).round();
        if (cleaned[srcRow * imgW + srcCol] == 1) {
          grid[gr * gw + gc] = 1;
        }
      }
    }

    return _classifyNormalizedGrid15x21(grid, origWidth: bw, origHeight: bh);
  }

  static const Map<int, List<String>> _canonicalDigitTemplates = {
    0: ['01110', '10001', '10001', '10001', '10001', '10001', '01110'],
    1: ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
    2: ['01110', '10001', '00001', '00110', '01000', '10000', '11111'],
    3: ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
    4: ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
    5: ['11111', '10000', '10000', '11110', '00001', '00001', '11110'],
    6: ['01110', '10000', '10000', '11110', '10001', '10001', '01110'],
    7: ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
    8: ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
    9: ['01110', '10001', '10001', '01111', '00001', '00001', '01110'],
  };

  int _classifyNormalizedGrid15x21(
    Uint8List grid, {
    required double origWidth,
    required double origHeight,
  }) {
    if (origWidth / origHeight <= 0.36) return 1;
    const gw = 15;
    const gh = 21;

    // 1. Conteo topologico de agujeros cerrados (flood fill desde borde expandido)
    const pw = gw + 2;
    const ph = gh + 2;
    final visited = Uint8List(pw * ph);
    final queue = <int>[];

    bool isInkPadded(int pr, int pc) {
      if (pr <= 0 || pr >= ph - 1 || pc <= 0 || pc >= pw - 1) return false;
      return grid[(pr - 1) * gw + (pc - 1)] == 1;
    }

    visited[0] = 1;
    queue.add(0);
    int head = 0;
    while (head < queue.length) {
      final pos = queue[head++];
      final r = pos ~/ pw;
      final c = pos % pw;
      for (final (dr, dc) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
        final nr = r + dr;
        final nc = c + dc;
        if (nr < 0 || nr >= ph || nc < 0 || nc >= pw) continue;
        final nPos = nr * pw + nc;
        if (visited[nPos] == 1 || isInkPadded(nr, nc)) continue;
        visited[nPos] = 1;
        queue.add(nPos);
      }
    }

    final holes = <({double centerRowNorm, double heightNorm})>[];
    for (int r = 1; r < ph - 1; r++) {
      for (int c = 1; c < pw - 1; c++) {
        final pos = r * pw + c;
        if (visited[pos] == 1 || isInkPadded(r, c)) continue;
        final hQueue = <int>[pos];
        visited[pos] = 1;
        int hHead = 0;
        int minR = r;
        int maxR = r;
        int count = 0;
        int sumR = 0;
        while (hHead < hQueue.length) {
          final cur = hQueue[hHead++];
          final cr = cur ~/ pw;
          final cc = cur % pw;
          count++;
          sumR += cr - 1;
          if (cr < minR) minR = cr;
          if (cr > maxR) maxR = cr;
          for (final (dr, dc) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
            final nr = cr + dr;
            final nc = cc + dc;
            if (nr <= 0 || nr >= ph - 1 || nc <= 0 || nc >= pw - 1) continue;
            final nPos = nr * pw + nc;
            if (visited[nPos] == 1 || isInkPadded(nr, nc)) continue;
            visited[nPos] = 1;
            hQueue.add(nPos);
          }
        }
        if (count >= 4) {
          holes.add((
            centerRowNorm: (sumR / count) / (gh - 1),
            heightNorm: (maxR - minR + 1) / gh,
          ));
        }
      }
    }

    // 2. Cargas zonales
    double rowMaxInk(int r0, int r1) {
      double best = 0.0;
      for (int r = r0; r <= r1; r++) {
        int sum = 0;
        for (int c = 0; c < gw; c++) {
          sum += grid[r * gw + c];
        }
        final ratio = sum / gw;
        if (ratio > best) best = ratio;
      }
      return best;
    }

    double regionInk(int r0, int r1, int c0, int c1) {
      int sum = 0;
      int total = 0;
      for (int r = r0; r <= r1; r++) {
        for (int c = c0; c <= c1; c++) {
          sum += grid[r * gw + c];
          total++;
        }
      }
      return total > 0 ? sum / total : 0.0;
    }

    final topBar = rowMaxInk(0, 3);
    final midBar = rowMaxInk(8, 12);
    final botBar = rowMaxInk(17, 20);
    final upperLeft = regionInk(3, 8, 0, 2);
    final upperRight = regionInk(3, 8, 12, 14);
    final lowerLeft = regionInk(12, 17, 0, 2);
    final lowerRight = regionInk(12, 17, 12, 14);

    if (holes.length >= 2) {
      return 8;
    }

    if (holes.length == 1) {
      final hole = holes.first;
      if (hole.heightNorm >= 0.45 && topBar >= 0.45 && botBar >= 0.45) {
        return 0;
      }
      if (hole.centerRowNorm >= 0.53) {
        return 6;
      }
      if (hole.centerRowNorm <= 0.47) {
        if (botBar < 0.35 && topBar < 0.50) {
          return 4;
        }
        return 9;
      }
      if (botBar < 0.35 && topBar < 0.50) return 4;
      if (topBar >= 0.45 && botBar >= 0.45) return 0;
    }

    // Reglas sin agujero cerrado (1, 2, 3, 4 abierto, 5, 7)
    if (topBar < 0.45 &&
        botBar < 0.45 &&
        midBar >= 0.55 &&
        upperLeft >= 0.25 &&
        upperRight >= 0.25 &&
        lowerRight >= 0.25 &&
        lowerLeft < 0.22) {
      return 4;
    }

    if (topBar >= 0.50 && botBar < 0.38 && midBar < 0.45 && upperLeft < 0.25) {
      return 7;
    }

    if (topBar >= 0.45 && botBar >= 0.45) {
      if (upperRight > upperLeft + 0.12 && lowerLeft > lowerRight + 0.12) {
        return 2;
      }
      if (upperLeft > upperRight + 0.12 && lowerRight > lowerLeft + 0.12) {
        return 5;
      }
      if (upperRight > upperLeft + 0.12 && lowerRight > lowerLeft + 0.12) {
        return 3;
      }
    }

    // Desempate mediante IoU contra plantillas canonicas 5x7
    int bestDigit = 1;
    double bestScore = -1.0;
    for (final entry in _canonicalDigitTemplates.entries) {
      final tpl = entry.value;
      int inter = 0;
      int union = 0;
      for (int r = 0; r < gh; r++) {
        final tr = ((r / (gh - 1)) * 6).round();
        for (int c = 0; c < gw; c++) {
          final tc = ((c / (gw - 1)) * 4).round();
          final gVal = grid[r * gw + c] == 1;
          final tVal = tpl[tr][tc] == '1';
          if (gVal && tVal) inter++;
          if (gVal || tVal) union++;
        }
      }
      final iou = union > 0 ? inter / union : 0.0;
      if (iou > bestScore) {
        bestScore = iou;
        bestDigit = entry.key;
      }
    }

    return bestDigit;
  }

  // ---------------------------------------------------------------------------
  // 7. Preprocesador Raster (OmrBitmap -> Bandas, Componentes, Claves, Notas)
  // ---------------------------------------------------------------------------

  List<({int minRow, int maxRow, int centerRow, int startX, int endX})>
  _extractBitmapStaffBands(Uint8List ink, int w, int h) {
    final minLineRun = (w * 0.40).round();
    final candidateRows = <({int row, int startX, int endX})>[];

    for (int r = 0; r < h; r++) {
      int runStart = -1;
      int bestStart = 0;
      int bestEnd = -1;
      int bestLen = 0;

      for (int c = 0; c < w; c++) {
        if (ink[r * w + c] == 1) {
          if (runStart == -1) runStart = c;
          final curLen = c - runStart + 1;
          if (curLen > bestLen) {
            bestLen = curLen;
            bestStart = runStart;
            bestEnd = c;
          }
        } else {
          runStart = -1;
        }
      }

      if (bestLen >= minLineRun) {
        candidateRows.add((row: r, startX: bestStart, endX: bestEnd));
      }
    }

    if (candidateRows.isEmpty) return const [];

    final bands =
        <({int minRow, int maxRow, int centerRow, int startX, int endX})>[];
    int grpMinRow = candidateRows.first.row;
    int grpMaxRow = candidateRows.first.row;
    int grpStartX = candidateRows.first.startX;
    int grpEndX = candidateRows.first.endX;

    for (int i = 1; i < candidateRows.length; i++) {
      final cur = candidateRows[i];
      if (cur.row - grpMaxRow <= 2) {
        grpMaxRow = cur.row;
        if (cur.startX < grpStartX) grpStartX = cur.startX;
        if (cur.endX > grpEndX) grpEndX = cur.endX;
      } else {
        bands.add((
          minRow: grpMinRow,
          maxRow: grpMaxRow,
          centerRow: (grpMinRow + grpMaxRow) ~/ 2,
          startX: grpStartX,
          endX: grpEndX,
        ));
        grpMinRow = cur.row;
        grpMaxRow = cur.row;
        grpStartX = cur.startX;
        grpEndX = cur.endX;
      }
    }

    bands.add((
      minRow: grpMinRow,
      maxRow: grpMaxRow,
      centerRow: (grpMinRow + grpMaxRow) ~/ 2,
      startX: grpStartX,
      endX: grpEndX,
    ));

    return bands;
  }

  List<_RasterComponent> _extractConnectedComponents(
    Uint8List mask,
    int w,
    int h,
  ) {
    final visited = Uint8List(w * h);
    final components = <_RasterComponent>[];

    for (int r = 0; r < h; r++) {
      for (int c = 0; c < w; c++) {
        final idx = r * w + c;
        if (mask[idx] == 0 || visited[idx] == 1) continue;

        final queue = <int>[idx];
        visited[idx] = 1;
        int head = 0;

        int minCol = c;
        int maxCol = c;
        int minRow = r;
        int maxRow = r;
        final pts = <(int, int)>[];

        while (head < queue.length) {
          final cur = queue[head++];
          final cr = cur ~/ w;
          final cc = cur % w;
          pts.add((cc, cr));

          if (cc < minCol) minCol = cc;
          if (cc > maxCol) maxCol = cc;
          if (cr < minRow) minRow = cr;
          if (cr > maxRow) maxRow = cr;

          for (int dr = -1; dr <= 1; dr++) {
            final nr = cr + dr;
            if (nr < 0 || nr >= h) continue;
            for (int dc = -1; dc <= 1; dc++) {
              if (dr == 0 && dc == 0) continue;
              final nc = cc + dc;
              if (nc < 0 || nc >= w) continue;
              final nIdx = nr * w + nc;
              if (mask[nIdx] == 1 && visited[nIdx] == 0) {
                visited[nIdx] = 1;
                queue.add(nIdx);
              }
            }
          }
        }

        components.add(
          _RasterComponent(
            minCol: minCol,
            maxCol: maxCol,
            minRow: minRow,
            maxRow: maxRow,
            pixelCount: pts.length,
            points: pts,
          ),
        );
      }
    }

    return components;
  }

  theory.ClefType? _classifyBitmapClef({
    required List<_RasterComponent> clefComps,
    required Uint8List cleaned,
    required int imgW,
    required int imgH,
    required StaffSystem staff,
    required List<OmrGlyphPrimitive> outGlyphs,
    required List<OmrRect> outRects,
  }) {
    final sp = staff.staffSpace;
    int minCol = clefComps.first.minCol;
    int maxCol = clefComps.first.maxCol;
    int minRow = clefComps.first.minRow;
    int maxRow = clefComps.first.maxRow;

    for (final comp in clefComps) {
      if (comp.minCol < minCol) minCol = comp.minCol;
      if (comp.maxCol > maxCol) maxCol = comp.maxCol;
      if (comp.minRow < minRow) minRow = comp.minRow;
      if (comp.maxRow > maxRow) maxRow = comp.maxRow;
    }

    final totalW = (maxCol - minCol + 1).toDouble();
    final totalH = (maxRow - minRow + 1).toDouble();
    final vecMinY = ((imgH - 1) - maxRow).toDouble();
    final vecMaxY = ((imgH - 1) - minRow).toDouble();
    final vecCenterY = (vecMinY + vecMaxY) / 2.0;

    outGlyphs.add(
      OmrGlyphPrimitive(
        x: minCol.toDouble(),
        y: vecMinY,
        width: totalW,
        height: totalH,
        isFilled: false,
        isClosed: false,
        hasCurve: true,
      ),
    );

    // 1. Clave de Sol: excede significativamente el limite superior/inferior del pentagrama
    if (totalH >= sp * 4.6 &&
        (vecMaxY > staff.topY + sp * 0.35 ||
            vecMinY < staff.bottomY - sp * 0.25)) {
      return theory.ClefType.treble;
    }

    // 2. Clave de Fa: dos puntos pequenos alineados verticalmente alrededor de Linea 4
    final smallDots = clefComps
        .where((c) => c.width <= sp * 0.65 && c.height <= sp * 0.65)
        .toList();
    final line4Y = staff.lineY[3];
    for (int i = 0; i < smallDots.length; i++) {
      for (int j = i + 1; j < smallDots.length; j++) {
        final a = smallDots[i];
        final b = smallDots[j];
        if ((a.centerX - b.centerX).abs() <= sp * 0.5) {
          final ay = a.vecCenterY(imgH);
          final by = b.vecCenterY(imgH);
          final upperY = math.max(ay, by);
          final lowerY = math.min(ay, by);
          if ((upperY - (line4Y + sp * 0.45)).abs() <= sp * 0.45 &&
              (lowerY - (line4Y - sp * 0.45)).abs() <= sp * 0.45) {
            return theory.ClefType.bass;
          }
        }
      }
    }

    // 3. Clave de Do (Alto / Tenor): barras verticales fuertes en el tercio izquierdo
    final leftCols = math.max(1, ((maxCol - minCol + 1) * 0.45).round());
    int leftStrongCols = 0;
    for (int c = minCol; c < minCol + leftCols; c++) {
      int colSum = 0;
      for (int r = minRow; r <= maxRow; r++) {
        if (cleaned[r * imgW + c] == 1) colSum++;
      }
      if (colSum >= totalH * 0.72) {
        leftStrongCols++;
      }
    }

    if (leftStrongCols >= 2 && totalH >= sp * 3.0) {
      final distLine3 = (vecCenterY - staff.lineY[2]).abs();
      final distLine4 = (vecCenterY - staff.lineY[3]).abs();
      return distLine4 < distLine3
          ? theory.ClefType.tenor
          : theory.ClefType.alto;
    }

    return null;
  }

  ({
    ({double cx, double pitchY, _AccidentalKind kind})? accidental,
    ({double cx, double cy, int digit})? digit,
  })
  _classifyBitmapHeaderComponent({
    required _RasterComponent comp,
    required Uint8List cleaned,
    required int imgW,
    required int imgH,
    required StaffSystem staff,
  }) {
    final sp = staff.staffSpace;
    final w = comp.width.toDouble();
    final h = comp.height.toDouble();
    final vecCenterY = comp.vecCenterY(imgH);

    // 1. Verificar Sostenido (#): 2 columnas verticales fuertes y 2 filas horizontales fuertes
    if (h >= sp * 1.1 && h <= sp * 2.8 && w >= sp * 0.4 && w <= sp * 1.5) {
      final colHeights = List<int>.filled(comp.width, 0);
      final rowWidths = List<int>.filled(comp.height, 0);
      for (final (cc, cr) in comp.points) {
        colHeights[cc - comp.minCol]++;
        rowWidths[cr - comp.minRow]++;
      }

      final vPeaks = _countPeaks(colHeights, (h * 0.60).ceil());
      final hPeaks = _countPeaks(rowWidths, (w * 0.55).ceil());

      if (vPeaks >= 2 && hPeaks >= 2) {
        return (
          accidental: (
            cx: comp.centerX,
            pitchY: vecCenterY,
            kind: _AccidentalKind.sharp,
          ),
          digit: null,
        );
      }

      // 2. Verificar Bemol (b): 1 barra vertical fuerte izquierda + masa en mitad inferior derecha
      final leftThird = math.max(1, (comp.width * 0.38).ceil());
      int bestLeftCol = 0;
      int bestLeftCount = 0;
      for (int c = 0; c < leftThird; c++) {
        if (colHeights[c] > bestLeftCount) {
          bestLeftCount = colHeights[c];
          bestLeftCol = c;
        }
      }

      if (bestLeftCount >= (h * 0.70).round() && vPeaks == 1) {
        int upperRight = 0;
        int lowerRight = 0;
        int topArchRight = 0;
        double bellyRowSum = 0.0;
        int bellyCount = 0;
        final midRelRow = comp.height * 0.5;
        final topArchLimit = math.max(1, (comp.height * 0.25).ceil());
        for (final (cc, cr) in comp.points) {
          final rc = cc - comp.minCol;
          final rr = cr - comp.minRow;
          if (rc > bestLeftCol + 1) {
            if (rr < topArchLimit) {
              topArchRight++;
            }
            if (rr < midRelRow) {
              upperRight++;
            } else {
              lowerRight++;
              bellyRowSum += cr;
              bellyCount++;
            }
          }
        }
        final topArchArea =
            topArchLimit * math.max(1, comp.width - bestLeftCol - 2);
        final topArchDensity = topArchRight / topArchArea;
        if (topArchDensity < 0.15 &&
            bellyCount >= 3 &&
            lowerRight > upperRight * 1.5) {
          final bellyCenterRow = bellyRowSum / bellyCount;
          final pitchY = (imgH - 1) - bellyCenterRow;
          return (
            accidental: (
              cx: comp.centerX,
              pitchY: pitchY,
              kind: _AccidentalKind.flat,
            ),
            digit: null,
          );
        }
      }
    }

    // 3. Verificar Digito de Metrica (en mitad superior o inferior del pentagrama)
    if (h >= sp * 0.9 &&
        h <= sp * 2.3 &&
        w >= sp * 0.25 &&
        w <= sp * 1.8 &&
        vecCenterY >= staff.bottomY - sp * 0.4 &&
        vecCenterY <= staff.topY + sp * 0.4) {
      final digit = _classifyBinaryComponentDigit(comp, cleaned, imgW);
      if (digit != null) {
        return (
          accidental: null,
          digit: (cx: comp.centerX, cy: vecCenterY, digit: digit),
        );
      }
    }

    return (accidental: null, digit: null);
  }

  int _countPeaks(List<int> counts, int minThreshold) {
    int peaks = 0;
    bool inPeak = false;
    for (final v in counts) {
      if (v >= minThreshold) {
        if (!inPeak) {
          peaks++;
          inPeak = true;
        }
      } else {
        inPeak = false;
      }
    }
    return peaks;
  }

  void _decomposeBitmapNoteComponent({
    required _RasterComponent comp,
    required Uint8List cleaned,
    required int imgW,
    required int imgH,
    required StaffSystem staff,
    required List<OmrLine> outLines,
    required List<OmrRect> outRects,
  }) {
    final sp = staff.staffSpace;
    final cw = comp.width;

    final colMinRow = List<int>.filled(cw, comp.maxRow + 1);
    final colMaxRow = List<int>.filled(cw, comp.minRow - 1);
    final colCount = List<int>.filled(cw, 0);

    for (final (cc, cr) in comp.points) {
      final rc = cc - comp.minCol;
      colCount[rc]++;
      if (cr < colMinRow[rc]) colMinRow[rc] = cr;
      if (cr > colMaxRow[rc]) colMaxRow[rc] = cr;
    }

    // Identificar columnas pertenecientes a plicas verticales
    final stemMaskCols = List<bool>.filled(cw, false);
    int c = 0;
    while (c < cw) {
      final span = colMaxRow[c] - colMinRow[c] + 1;
      if (span >= sp * 1.6 && colCount[c] >= sp * 1.4) {
        int endC = c;
        int sMinR = colMinRow[c];
        int sMaxR = colMaxRow[c];
        while (endC + 1 < cw &&
            (colMaxRow[endC + 1] - colMinRow[endC + 1] + 1) >= sp * 1.6) {
          endC++;
          if (colMinRow[endC] < sMinR) sMinR = colMinRow[endC];
          if (colMaxRow[endC] > sMaxR) sMaxR = colMaxRow[endC];
        }
        final runWidth = endC - c + 1;
        if (runWidth <= math.max(3, (sp * 0.35).round())) {
          for (int k = c; k <= endC; k++) {
            stemMaskCols[k] = true;
          }
          final stemX = comp.minCol + (c + endC) / 2.0;
          outLines.add(
            OmrLine(
              x1: stemX,
              y1: ((imgH - 1) - sMaxR).toDouble(),
              x2: stemX,
              y2: ((imgH - 1) - sMinR).toDouble(),
            ),
          );
        }
        c = endC + 1;
      } else {
        c++;
      }
    }

    // Extraer cabezas de nota (bloques horizontales contiguos de columnas sin plica)
    int nc = 0;
    while (nc < cw) {
      final span = colMaxRow[nc] - colMinRow[nc] + 1;
      if (!stemMaskCols[nc] && span >= sp * 0.35 && span <= sp * 1.35) {
        int endNc = nc;
        int nMinR = colMinRow[nc];
        int nMaxR = colMaxRow[nc];
        while (endNc + 1 < cw &&
            !stemMaskCols[endNc + 1] &&
            (colMaxRow[endNc + 1] - colMinRow[endNc + 1] + 1) >= sp * 0.35 &&
            (colMaxRow[endNc + 1] - colMinRow[endNc + 1] + 1) <= sp * 1.35) {
          endNc++;
          if (colMinRow[endNc] < nMinR) nMinR = colMinRow[endNc];
          if (colMaxRow[endNc] > nMaxR) nMaxR = colMaxRow[endNc];
        }

        // Incluir columna de plica inmediatamente contigua si pertenece al ancho de la cabeza
        int boxMinC = comp.minCol + nc;
        int boxMaxC = comp.minCol + endNc;
        if (nc > 0 && stemMaskCols[nc - 1]) boxMinC--;
        if (endNc + 1 < cw && stemMaskCols[endNc + 1]) boxMaxC++;

        final nw = (boxMaxC - boxMinC + 1).toDouble();
        final nh = (nMaxR - nMinR + 1).toDouble();
        if (nw >= sp * 0.45 &&
            nw <= sp * 2.2 &&
            nh >= sp * 0.45 &&
            nh <= sp * 1.5) {
          // Evaluar nucleo interior para distinguir cabeza rellena vs hueca
          final coreC0 = boxMinC + (nw * 0.25).ceil();
          final coreC1 = boxMaxC - (nw * 0.25).ceil();
          final coreR0 = nMinR + (nh * 0.25).ceil();
          final coreR1 = nMaxR - (nh * 0.25).ceil();
          int coreInk = 0;
          int coreTotal = 0;
          for (int rr = coreR0; rr <= coreR1; rr++) {
            for (int cc = coreC0; cc <= coreC1; cc++) {
              coreTotal++;
              if (cleaned[rr * imgW + cc] == 1) coreInk++;
            }
          }
          final isFilled = coreTotal > 0 ? (coreInk / coreTotal) >= 0.45 : true;

          outRects.add(
            OmrRect(
              x: boxMinC.toDouble(),
              y: ((imgH - 1) - nMaxR).toDouble(),
              width: nw,
              height: nh,
              isFilled: isFilled,
            ),
          );
        }
        nc = endNc + 1;
      } else {
        nc++;
      }
    }
  }
}
