import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

import 'omr_models.dart';
import 'omr_note_reconstructor.dart';
import 'omr_vector_header_recognizer.dart';
import 'omr_vector_clef_recognizer.dart';
import 'omr_accidental_kind.dart';
import 'omr_bitmap_recognizer.dart';
import 'omr_raster_component.dart';
import 'omr_staff_detector.dart';
import 'omr_repeat_detector.dart';
export 'omr_models.dart';

/// Motor de Reconocimiento Optico de Partituras Vectorial y Raster (OMR).
/// Analiza primitivas geometricas vectoriales o bitmaps sinteticos en Pure Dart,
/// detectando clave (`treble`, `bass`, `alto`, `tenor`), armadura (`-7..+7`),
/// compas real y alturas/duraciones diatonicas sin dependencia de red ni UI.
class VectorOmrEngine {
  const VectorOmrEngine();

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
    final staves = const OmrStaffDetector().detectStaffSystems(lines);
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
    final staffBands = const OmrBitmapRecognizer().extractBitmapStaffBands(
      ink,
      w,
      h,
    );
    final staffLines = <OmrLine>[
      for (final b in staffBands)
        OmrLine(
          x1: b.startX.toDouble(),
          y1: ((h - 1) - b.centerRow).toDouble(),
          x2: b.endX.toDouble(),
          y2: ((h - 1) - b.centerRow).toDouble(),
        ),
    ];

    final staves = const OmrStaffDetector().detectStaffSystems(staffLines);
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
    final components = const OmrBitmapRecognizer().extractConnectedComponents(
      cleaned,
      w,
      h,
    );

    // 4. Convertir componentes raster a primitivas vectoriales y pistas de cabecera
    final lines = <OmrLine>[...staffLines];
    final rects = <OmrRect>[];
    final glyphs = <OmrGlyphPrimitive>[];
    final rasterClefOverrides = <int, theory.ClefType>{};
    final rasterDigitHints = <int, List<({double cx, double cy, int digit})>>{};
    final rasterAccidentalHints =
        <int, List<({double cx, double pitchY, OmrAccidentalKind kind})>>{};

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
      final clefComps = <OmrRasterComponent>[];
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
          final classified = const OmrBitmapRecognizer()
              .classifyBitmapHeaderComponent(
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
        const OmrBitmapRecognizer().decomposeBitmapNoteComponent(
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
        final clef = const OmrBitmapRecognizer().classifyBitmapClef(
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
    Map<int, List<({double cx, double pitchY, OmrAccidentalKind kind})>>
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
      final clefResult = const OmrVectorClefRecognizer().detectClefForStaff(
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
      final staffAccidentals = const OmrVectorHeaderRecognizer()
          .detectVectorAccidentalsForStaff(
            staff: staff,
            lines: lines,
            rects: rects,
            consumedLineIndices: consumedLineIndices,
            consumedRectIndices: consumedRectIndices,
          );

      // Combinar con hints raster si vienen de bitmap
      final bitmapAccHints = extraAccidentalHints[sIdx] ?? const [];

      // 3. Detectar Armadura de Clave a la derecha de la clave
      final keySigResult = const OmrVectorHeaderRecognizer()
          .detectKeySignatureForStaff(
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
      final meterResult = const OmrVectorHeaderRecognizer()
          .detectTimeSignatureForStaff(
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

      final repeatMarks = const OmrRepeatDetector().detect(staff, lines, rects);
      for (final mark in repeatMarks) {
        consumedRectIndices.addAll(mark.dotIndices);
      }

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
        final notesInBar = const OmrNoteReconstructor().findNotesInStaffRegion(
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
            repeatStart: repeatMarks.any(
              (m) =>
                  m.forward &&
                  (m.x - bar.startX).abs() <= staff.staffSpace * 1.5,
            ),
            repeatEnd: repeatMarks.any(
              (m) =>
                  !m.forward &&
                  (m.x - bar.endX).abs() <= staff.staffSpace * 1.5,
            ),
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
  // ---------------------------------------------------------------------------
  // 2. Deteccion de Clave Musical (Treble, Bass, Alto, Tenor)
  // ---------------------------------------------------------------------------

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
}
