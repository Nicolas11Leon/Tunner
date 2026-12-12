part of 'pdf_score_parser.dart';

class _PdfToken {
  final String value;
  final bool isStringLiteral;

  const _PdfToken(this.value, {this.isStringLiteral = false});
}

class _PdfPoint {
  final double x;
  final double y;

  const _PdfPoint(this.x, this.y);

  double distanceTo(_PdfPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }
}

class _PdfMatrix {
  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;

  const _PdfMatrix(this.a, this.b, this.c, this.d, this.e, this.f);

  static const _PdfMatrix identity = _PdfMatrix(1.0, 0.0, 0.0, 1.0, 0.0, 0.0);

  _PdfPoint transform(double x, double y) {
    return _PdfPoint(a * x + c * y + e, b * x + d * y + f);
  }

  /// Pre-multiplica `this * other` conforme a ISO 32000-1 (`M_new * CTM`).
  _PdfMatrix multiply(_PdfMatrix other) {
    return _PdfMatrix(
      a * other.a + b * other.c,
      a * other.b + b * other.d,
      c * other.a + d * other.c,
      c * other.b + d * other.d,
      e * other.a + f * other.c + other.e,
      e * other.b + f * other.d + other.f,
    );
  }
}

class _PdfSubpath {
  final _PdfPoint startPoint;
  _PdfPoint currentPoint;
  final bool isRect;
  bool isClosed;
  bool hasCurve = false;

  double minX;
  double maxX;
  double minY;
  double maxY;

  final List<OmrLine> lineSegments = [];

  _PdfSubpath(this.startPoint, {this.isRect = false, this.isClosed = false})
    : currentPoint = startPoint,
      minX = startPoint.x,
      maxX = startPoint.x,
      minY = startPoint.y,
      maxY = startPoint.y;

  void includePoint(double x, double y) {
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }

  void addLineTo(_PdfPoint end) {
    lineSegments.add(
      OmrLine(x1: currentPoint.x, y1: currentPoint.y, x2: end.x, y2: end.y),
    );
    includePoint(end.x, end.y);
    currentPoint = end;
  }

  void addCubicTo(_PdfPoint p1, _PdfPoint p2, _PdfPoint p3) {
    hasCurve = true;
    final p0 = currentPoint;
    _updateCubicBounds1D(p0.x, p1.x, p2.x, p3.x, (val) {
      if (val < minX) minX = val;
      if (val > maxX) maxX = val;
    });
    _updateCubicBounds1D(p0.y, p1.y, p2.y, p3.y, (val) {
      if (val < minY) minY = val;
      if (val > maxY) maxY = val;
    });
    currentPoint = p3;
  }

  void close() {
    if (!isClosed &&
        !hasCurve &&
        !isRect &&
        currentPoint.distanceTo(startPoint) > 0.01) {
      lineSegments.add(
        OmrLine(
          x1: currentPoint.x,
          y1: currentPoint.y,
          x2: startPoint.x,
          y2: startPoint.y,
        ),
      );
    }
    isClosed = true;
    currentPoint = startPoint;
  }

  static void _updateCubicBounds1D(
    double p0,
    double p1,
    double p2,
    double p3,
    void Function(double val) onExtremum,
  ) {
    onExtremum(p0);
    onExtremum(p3);

    final v0 = p1 - p0;
    final v1 = p2 - p1;
    final v2 = p3 - p2;
    final a = v0 - 2.0 * v1 + v2;
    final b = v1 - v0;
    final c = v0;

    double eval(double t) {
      final mt = 1.0 - t;
      return mt * mt * mt * p0 +
          3.0 * mt * mt * t * p1 +
          3.0 * mt * t * t * p2 +
          t * t * t * p3;
    }

    if (a.abs() < 1e-9) {
      if (b.abs() > 1e-9) {
        final t = -c / (2.0 * b);
        if (t > 0.0 && t < 1.0) onExtremum(eval(t));
      }
      return;
    }

    final disc = b * b - a * c;
    if (disc >= 0.0) {
      final sqrtDisc = math.sqrt(disc);
      final t1 = (-b + sqrtDisc) / a;
      final t2 = (-b - sqrtDisc) / a;
      if (t1 > 0.0 && t1 < 1.0) onExtremum(eval(t1));
      if (t2 > 0.0 && t2 < 1.0) onExtremum(eval(t2));
    }
  }
}
