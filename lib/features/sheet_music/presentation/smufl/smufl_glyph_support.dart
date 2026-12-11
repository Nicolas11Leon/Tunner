part of 'smufl_glyph_path_engine.dart';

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

extension _SmuflStaffGlyphs on SmuflGlyphPathEngine {
  /// Dibuja lineas adicionales del pentagrama derivando grosor y extension de `engravingDefaults`.
  void _drawLedgerLines(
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

  /// Dibuja la llave (brace) SMuFL (`0xE000`) para unir los dos pentagramas del Gran Pentagrama.
  void _drawBrace(
    Canvas canvas, {
    required Offset topLeft,
    required double totalHeight,
    required double staffSpace,
    required Color color,
  }) {
    if (totalHeight <= 0 || !totalHeight.isFinite) return;
    drawGlyphByCodepoint(
      canvas,
      codepoint: 0xE000,
      origin: Offset(topLeft.dx - (staffSpace * 0.4), topLeft.dy + totalHeight),
      staffSpace: totalHeight / 4.0,
      color: color,
      glyphName: 'brace',
      centerHorizontally: false,
    );
  }
}
