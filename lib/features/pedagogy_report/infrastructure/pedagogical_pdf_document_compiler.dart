import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Utilidades de compilacion binaria PDF 1.4 (ISO 32000-1) y primitivas
/// vectoriales/tipograficas para reportes pedagogicos.
class PedagogicalPdfDocumentCompiler {
  static const double pageWidth = 595.28;
  static const double pageHeight = 841.89;

  const PedagogicalPdfDocumentCompiler._();

  static Uint8List compileDocument(
    List<String> pageStreams, {
    required String title,
    required String author,
  }) {
    final cleanTitle = sanitize(title);
    final cleanAuthor = sanitize(author);

    const fontF1 =
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>';
    const fontF2 =
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>';

    final totalPages = pageStreams.length;
    final objects = <String>[];

    objects.add('<< /Type /Catalog /Pages 2 0 R >>');

    final kidsRefs = StringBuffer();
    for (int p = 0; p < totalPages; p++) {
      final pageObjIndex = 5 + (p * 2);
      kidsRefs.write('$pageObjIndex 0 R ');
    }
    objects.add('<< /Type /Pages /Kids [ $kidsRefs] /Count $totalPages >>');
    objects.add(fontF1);
    objects.add(fontF2);

    for (int p = 0; p < totalPages; p++) {
      final streamObjIndex = 6 + (p * 2);
      final pageObject =
          '<< /Type /Page /Parent 2 0 R '
          '/MediaBox [0 0 $pageWidth $pageHeight] '
          '/Contents $streamObjIndex 0 R '
          '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> >>';
      objects.add(pageObject);

      final streamData = utf8.encode(pageStreams[p]);
      final streamLength = streamData.length;
      final contentStreamObject =
          '<< /Length $streamLength >>\nstream\n${pageStreams[p]}\nendstream';
      objects.add(contentStreamObject);
    }

    final infoObject =
        '<< /Title ($cleanTitle) '
        '/Author ($cleanAuthor) '
        '/Creator (Tunner Open-Source Platform) '
        '/Producer (Tunner Pedagogical Report Generator ISO 32000-1) >>';
    objects.add(infoObject);
    final infoObjIndex = objects.length;

    final header = '%PDF-1.4\n%\xE2\xE3\xCF\xD3\n';
    final headerBytes = latin1.encode(header);
    final bytesBuilder = BytesBuilder();
    bytesBuilder.add(headerBytes);

    final offsets = <int>[];
    int currentOffset = headerBytes.length;

    for (int i = 0; i < objects.length; i++) {
      offsets.add(currentOffset);
      final objDef = '${i + 1} 0 obj\n${objects[i]}\nendobj\n';
      final encoded = utf8.encode(objDef);
      bytesBuilder.add(encoded);
      currentOffset += encoded.length;
    }

    final startXref = currentOffset;
    final xrefBuilder = StringBuffer();
    final totalObjectsCount = objects.length + 1;
    xrefBuilder.writeln('xref');
    xrefBuilder.writeln('0 $totalObjectsCount');
    xrefBuilder.writeln('0000000000 65535 f ');

    for (final off in offsets) {
      final padded = off.toString().padLeft(10, '0');
      xrefBuilder.writeln('$padded 00000 n ');
    }

    xrefBuilder.writeln('trailer');
    xrefBuilder.writeln(
      '<< /Size $totalObjectsCount /Root 1 0 R /Info $infoObjIndex 0 R >>',
    );
    xrefBuilder.writeln('startxref');
    xrefBuilder.writeln('$startXref');
    xrefBuilder.writeln('%%EOF');

    bytesBuilder.add(utf8.encode(xrefBuilder.toString()));
    return bytesBuilder.toBytes();
  }

  /// Divide un parrafo en lineas de longitud maxima [maxChars] respetando limites de palabra.
  static List<String> wrapLines(String text, {int maxChars = 85}) {
    final normalized = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return const [''];
    if (normalized.length <= maxChars) return [normalized];

    final words = normalized.split(' ');
    final lines = <String>[];
    final current = StringBuffer();

    for (final word in words) {
      if (current.isEmpty) {
        _appendWord(word, maxChars, lines, current);
      } else if (current.length + 1 + word.length <= maxChars) {
        current.write(' $word');
      } else {
        lines.add(current.toString());
        current.clear();
        _appendWord(word, maxChars, lines, current);
      }
    }

    if (current.isNotEmpty) {
      lines.add(current.toString());
    }
    return lines;
  }

  static void _appendWord(
    String word,
    int maxChars,
    List<String> lines,
    StringBuffer current,
  ) {
    if (word.length <= maxChars) {
      current.write(word);
      return;
    }
    for (int i = 0; i < word.length; i += maxChars) {
      final end = math.min(i + maxChars, word.length);
      final chunk = word.substring(i, end);
      if (end < word.length) {
        lines.add(chunk);
      } else {
        current.write(chunk);
      }
    }
  }

  /// Aproxima un circulo en el Content Stream PDF mediante 4 curvas de Bezier cubicas (`c`).
  static void appendCirclePath(
    StringBuffer b,
    double cx,
    double cy,
    double r, {
    required String op,
  }) {
    const k = 0.55228475;
    final c = r * k;
    b.writeln('${cx + r} $cy m');
    b.writeln('${cx + r} ${cy + c} ${cx + c} ${cy + r} $cx ${cy + r} c');
    b.writeln('${cx - c} ${cy + r} ${cx - r} ${cy + c} ${cx - r} $cy c');
    b.writeln('${cx - r} ${cy - c} ${cx - c} ${cy - r} $cx ${cy - r} c');
    b.writeln('${cx + c} ${cy - r} ${cx + r} ${cy - c} ${cx + r} $cy c $op');
  }

  /// Sanitiza cadenas para literales seguros en sintaxis PDF (...)
  /// y normaliza caracteres acentuados para compatibilidad con WinAnsiEncoding Type 1.
  static String sanitize(String text) {
    return text
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('Á', 'A')
        .replaceAll('É', 'E')
        .replaceAll('Í', 'I')
        .replaceAll('Ó', 'O')
        .replaceAll('Ú', 'U')
        .replaceAll('ñ', 'n')
        .replaceAll('Ñ', 'N')
        .replaceAll('\\', '\\\\')
        .replaceAll('(', '\\(')
        .replaceAll(')', '\\)');
  }

  static void drawKpiCard(
    StringBuffer b, {
    required double x,
    required double y,
    required double w,
    required double h,
    required String title,
    required String value,
    required String subtitle,
    required double accentR,
    required double accentG,
    required double accentB,
  }) {
    b.writeln('q');
    b.writeln('0.97 0.98 0.99 rg');
    b.writeln('$x $y $w $h re f');

    b.writeln('0.85 0.88 0.92 RG 1 w');
    b.writeln('$x $y $w $h re S');

    b.writeln('$accentR $accentG $accentB rg');
    b.writeln('$x $y 4 $h re f');

    b.writeln('BT');
    b.writeln('/F1 8 Tf');
    b.writeln('0.4 0.45 0.5 rg');
    b.writeln('${x + 10} ${y + h - 16} Td');
    b.writeln('(${sanitize(title)}) Tj');

    b.writeln('/F2 14 Tf');
    b.writeln('0.1 0.15 0.22 rg');
    b.writeln('0 -18 Td');
    b.writeln('(${sanitize(value)}) Tj');

    b.writeln('/F1 7.5 Tf');
    b.writeln('0.5 0.55 0.6 rg');
    b.writeln('0 -14 Td');
    b.writeln('(${sanitize(subtitle)}) Tj');
    b.writeln('ET');
    b.writeln('Q');
  }

  static void drawOrnamentalCorner(
    StringBuffer b,
    double cx,
    double cy,
    double dx,
    double dy,
  ) {
    const len = 20.0;
    b.writeln('$cx $cy m ${cx + (dx * len)} $cy l S');
    b.writeln('$cx $cy m $cx ${cy + (dy * len)} l S');
    appendCirclePath(b, cx + (dx * 6), cy + (dy * 6), 2.5, op: 'f');
  }

  static void drawAcousticSeal(StringBuffer b, double cx, double cy) {
    b.writeln('q');
    b.writeln('0.75 0.6 0.2 RG 1.5 w');
    appendCirclePath(b, cx, cy, 38.0, op: 'S');
    b.writeln('0.15 0.2 0.3 RG 0.8 w');
    appendCirclePath(b, cx, cy, 32.0, op: 'S');

    b.writeln('BT');
    b.writeln('/F2 8 Tf');
    b.writeln('0.75 0.6 0.2 rg');
    b.writeln('1 0 0 1 ${cx - 18} ${cy + 6} Tm');
    b.writeln('(${sanitize("TUNNER")}) Tj');
    b.writeln('/F1 6.5 Tf');
    b.writeln('1 0 0 1 ${cx - 24} ${cy - 8} Tm');
    b.writeln('(${sanitize("ACCREDITED")}) Tj');
    b.writeln('ET');
    b.writeln('Q');
  }
}
