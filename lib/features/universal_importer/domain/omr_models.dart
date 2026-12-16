import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';
import 'omr_recognition_options.dart';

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
  final OmrConfidenceAssessment? confidence;

  const OmrAnalysisResult({
    required this.score,
    required this.staffHeaders,
    required this.detectedClef,
    required this.detectedKeySignatureFifths,
    required this.detectedTimeSignature,
    this.confidence,
  });
}
