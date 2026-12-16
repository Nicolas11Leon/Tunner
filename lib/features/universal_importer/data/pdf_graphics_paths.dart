part of 'pdf_score_parser.dart';

extension _PdfPaths on PdfScoreParser {
  void _flushSubpaths({
    required List<_PdfSubpath> subpaths,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    List<OmrGlyphPrimitive>? glyphs,
    required bool isFilled,
    required bool closeAll,
  }) {
    final curveCandidates =
        <({int index, _PdfSubpath subpath, double w, double h})>[];

    for (int i = 0; i < subpaths.length; i++) {
      final sp = subpaths[i];

      if (sp.isRect) {
        final w = sp.maxX - sp.minX;
        final h = sp.maxY - sp.minY;
        rects.add(
          OmrRect(
            x: sp.minX,
            y: sp.minY,
            width: w,
            height: h,
            isFilled: isFilled,
          ),
        );

        if (h <= 3.0 && w >= 40.0) {
          final midY = (sp.minY + sp.maxY) / 2.0;
          lines.add(OmrLine(x1: sp.minX, y1: midY, x2: sp.maxX, y2: midY));
        } else if (w <= 3.0 && h >= 15.0) {
          final midX = (sp.minX + sp.maxX) / 2.0;
          lines.add(OmrLine(x1: midX, y1: sp.minY, x2: midX, y2: sp.maxY));
        } else if (h <= 4.5 && w >= 12.0) {
          final midY = (sp.minY + sp.maxY) / 2.0;
          lines.add(OmrLine(x1: sp.minX, y1: midY, x2: sp.maxX, y2: midY));
        }
        continue;
      }

      if (closeAll || sp.isClosed) {
        sp.close();
      }

      lines.addAll(sp.lineSegments);

      if (!sp.hasCurve &&
          (sp.isClosed || closeAll) &&
          sp.lineSegments.length >= 3 &&
          sp.lineSegments.length <= 5) {
        final w = sp.maxX - sp.minX;
        final h = sp.maxY - sp.minY;
        final isAxisAligned = sp.lineSegments.every(
          (seg) => seg.isHorizontal || seg.isVertical,
        );
        if (isAxisAligned && w >= 1.5 && w <= 30.0 && h >= 1.5 && h <= 30.0) {
          rects.add(
            OmrRect(
              x: sp.minX,
              y: sp.minY,
              width: w,
              height: h,
              isFilled: isFilled,
            ),
          );
        }
      }

      if (sp.hasCurve) {
        final w = sp.maxX - sp.minX;
        final h = sp.maxY - sp.minY;
        final isClosedCurve =
            sp.isClosed ||
            closeAll ||
            isFilled ||
            sp.currentPoint.distanceTo(sp.startPoint) <= 1.5;

        if (glyphs != null &&
            w >= 2.0 &&
            h >= 2.0 &&
            w <= 120.0 &&
            h <= 120.0) {
          glyphs.add(
            OmrGlyphPrimitive(
              x: sp.minX,
              y: sp.minY,
              width: w,
              height: h,
              isFilled: isFilled,
              isClosed: isClosedCurve,
              hasCurve: true,
            ),
          );
        }

        if (isClosedCurve && w >= 3.0 && w <= 25.0 && h >= 3.0 && h <= 25.0) {
          curveCandidates.add((index: i, subpath: sp, w: w, h: h));
        }
      }
    }

    // Detectar si un trazado relleno contiene un anillo interior hueco (contorno + agujero)
    final skippedHoleIndices = <int>{};
    final hollowOverrideIndices = <int>{};
    if (isFilled && curveCandidates.length >= 2) {
      for (final outer in curveCandidates) {
        for (final inner in curveCandidates) {
          if (outer.index == inner.index) continue;
          final contains =
              inner.subpath.minX > outer.subpath.minX &&
              inner.subpath.maxX < outer.subpath.maxX &&
              inner.subpath.minY > outer.subpath.minY &&
              inner.subpath.maxY < outer.subpath.maxY;
          if (contains) {
            hollowOverrideIndices.add(outer.index);
            skippedHoleIndices.add(inner.index);
          }
        }
      }
    }

    for (final c in curveCandidates) {
      if (skippedHoleIndices.contains(c.index)) continue;
      final effectiveFilled = hollowOverrideIndices.contains(c.index)
          ? false
          : isFilled;
      rects.add(
        OmrRect(
          x: c.subpath.minX,
          y: c.subpath.minY,
          width: c.w,
          height: c.h,
          isFilled: effectiveFilled,
        ),
      );
    }

    subpaths.clear();
  }
}
