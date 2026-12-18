import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Immutable pagination & margin specification for multi-page vector PDF export.
class CanonicalPdfLayoutConfig {
  final double pageWidth;
  final double pageHeight;
  final double marginLeft;
  final double marginRight;
  final double marginTop;
  final double marginBottom;
  final double staffSpace;
  final double systemGap;
  final int measuresPerSystem;
  final bool showRunningHeaders;

  const CanonicalPdfLayoutConfig({
    this.pageWidth = 595.28,
    this.pageHeight = 841.89,
    this.marginLeft = 45.0,
    this.marginRight = 45.0,
    this.marginTop = 50.0,
    this.marginBottom = 50.0,
    this.staffSpace = 8.0,
    this.systemGap = 65.0,
    this.measuresPerSystem = 4,
    this.showRunningHeaders = true,
  });

  double get staffHeight => staffSpace * 4.0;
  double get systemStep => staffHeight + systemGap;

  int get firstPageCapacity {
    final usable = pageHeight - marginTop - marginBottom - 85.0 - 24.0;
    return math.max(1, (usable / systemStep).floor().clamp(1, 6));
  }

  int get continuationPageCapacity {
    final headerReserve = showRunningHeaders ? 34.0 : 12.0;
    final usable = pageHeight - marginTop - marginBottom - headerReserve - 24.0;
    return math.max(1, (usable / systemStep).floor().clamp(1, 7));
  }

  /// Splits [totalSystems] into `(startSystemIndex, endSystemIndex)` page slices.
  List<({int startSystem, int endSystem})> planPages(int totalSystems) {
    if (totalSystems <= 0) {
      return const [(startSystem: 0, endSystem: 1)];
    }
    final pages = <({int startSystem, int endSystem})>[];
    int cursor = 0;
    while (cursor < totalSystems) {
      final cap = pages.isEmpty ? firstPageCapacity : continuationPageCapacity;
      final end = math.min(totalSystems, cursor + cap);
      pages.add((startSystem: cursor, endSystem: end));
      cursor = end;
    }
    return pages;
  }
}

/// Low-level PDF (ISO 32000-1) object compiler, header/footer formatter,
/// and reusable vector clef/rest primitives for [CanonicalPdfExporter].
abstract final class CanonicalPdfDocumentWriter {
  static String sanitizePdfText(String text) {
    return text
        .replaceAll(r'\', r'\\')
        .replaceAll('(', r'\(')
        .replaceAll(')', r'\)')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '');
  }

  static void renderFirstPageHeader(
    StringBuffer buf, {
    required CanonicalPdfLayoutConfig layout,
    required String title,
    required String composer,
    required int bpm,
  }) {
    final cleanTitle = sanitizePdfText(title);
    final cleanComposer = sanitizePdfText(composer);

    buf.writeln('BT');
    buf.writeln('/F1 20 Tf');
    buf.writeln(
      '1 0 0 1 ${layout.pageWidth / 2} ${layout.pageHeight - layout.marginTop - 15.0} Tm',
    );
    buf.writeln('($cleanTitle) Tj');
    buf.writeln('ET');

    buf.writeln('BT');
    buf.writeln('/F2 10 Tf');
    buf.writeln(
      '1 0 0 1 ${layout.pageWidth - layout.marginRight - 140.0} ${layout.pageHeight - layout.marginTop - 38.0} Tm',
    );
    buf.writeln('($cleanComposer) Tj');
    buf.writeln('ET');

    buf.writeln('BT');
    buf.writeln('/F1 11 Tf');
    buf.writeln(
      '1 0 0 1 ${layout.marginLeft} ${layout.pageHeight - layout.marginTop - 58.0} Tm',
    );
    buf.writeln('(Tempo: q = $bpm BPM) Tj');
    buf.writeln('ET');
  }

  static void renderContinuationHeader(
    StringBuffer buf, {
    required CanonicalPdfLayoutConfig layout,
    required String title,
    required int pageNumber,
    required int totalPages,
  }) {
    if (!layout.showRunningHeaders) return;
    final cleanTitle = sanitizePdfText(title);
    final y = layout.pageHeight - layout.marginTop + 6.0;
    buf.writeln('BT');
    buf.writeln('/F2 9 Tf');
    buf.writeln('1 0 0 1 ${layout.marginLeft} $y Tm');
    buf.writeln('($cleanTitle) Tj');
    buf.writeln(
      '1 0 0 1 ${layout.pageWidth - layout.marginRight - 55.0} $y Tm',
    );
    buf.writeln('(Pag. $pageNumber/$totalPages) Tj');
    buf.writeln('ET');
    buf.writeln('0.4 w');
    buf.writeln(
      '${layout.marginLeft} ${y - 6.0} m ${layout.pageWidth - layout.marginRight} ${y - 6.0} l S',
    );
  }

  static void renderPageFooter(
    StringBuffer buf, {
    required CanonicalPdfLayoutConfig layout,
    required int pageNumber,
    required int totalPages,
  }) {
    buf.writeln('BT');
    buf.writeln('/F2 9 Tf');
    buf.writeln(
      '1 0 0 1 ${layout.pageWidth / 2 - 40.0} ${layout.marginBottom} Tm',
    );
    buf.writeln('(Tunner - Pagina $pageNumber de $totalPages) Tj');
    buf.writeln('ET');
  }

  static void writeFilledRectPath(
    StringBuffer buf,
    double x,
    double y,
    double w,
    double h,
  ) {
    buf.writeln('$x $y m ${x + w} $y l ${x + w} ${y + h} l $x ${y + h} l h f');
  }

  static void renderTrebleClef(
    StringBuffer buf, {
    required double x,
    required double bottomY,
    required double staffSpace,
  }) {
    buf.writeln('1.1 w');
    final gLineY = bottomY + staffSpace;
    final topY = bottomY + (staffSpace * 4.0) + 10.0;
    final botY = bottomY - 6.0;
    buf.writeln('$x $botY m');
    buf.writeln(
      '${x - 4.0} ${botY + 2.0} ${x - 3.0} ${botY + 6.0} ${x + 1.0} ${botY + 6.0} c',
    );
    buf.writeln(
      '${x + 3.0} ${botY + 6.0} ${x + 3.0} ${botY + 12.0} $x ${gLineY - 4.0} c',
    );
    buf.writeln(
      '${x - 7.0} $gLineY ${x - 6.0} ${gLineY + 9.0} $x ${gLineY + 9.0} c',
    );
    buf.writeln(
      '${x + 6.0} ${gLineY + 9.0} ${x + 7.0} $gLineY $x ${gLineY - 2.0} c',
    );
    buf.writeln(
      '${x - 3.5} ${gLineY - 2.0} ${x - 2.5} ${gLineY + 4.0} $x ${gLineY + 4.0} c',
    );
    buf.writeln(
      '${x + 3.0} ${gLineY + 12.0} ${x - 2.0} ${topY - 6.0} $x $topY c',
    );
    buf.writeln('${x + 2.0} $topY ${x + 3.5} ${topY - 4.0} $x ${topY - 8.0} c');
    buf.writeln('$x $botY l S');
    writeFilledRectPath(buf, x - 2.0, botY + 2.0, 3.0, 3.0);
  }

  static void renderBassClef(
    StringBuffer buf, {
    required double x,
    required double bottomY,
    required double staffSpace,
  }) {
    final fLineY = bottomY + (staffSpace * 3.0);
    buf.writeln('1.4 w');
    buf.writeln('$x $fLineY m');
    buf.writeln(
      '${x + 2.0} ${fLineY + 7.0} ${x + 11.0} ${fLineY + 5.0} ${x + 11.0} $fLineY c',
    );
    buf.writeln(
      '${x + 11.0} ${fLineY - 7.0} ${x + 4.0} ${fLineY - 12.0} ${x - 2.0} ${fLineY - 16.0} c S',
    );
    writeFilledRectPath(buf, x - 2.0, fLineY - 2.0, 4.0, 4.0);
    writeFilledRectPath(buf, x + 15.0, fLineY + 2.0, 2.4, 2.4);
    writeFilledRectPath(buf, x + 15.0, fLineY - 4.5, 2.4, 2.4);
  }

  static void renderCClef(
    StringBuffer buf, {
    required double x,
    required double anchorY,
    required double staffSpace,
  }) {
    final halfSpan = staffSpace * 2.0;
    final topY = anchorY + halfSpan;
    final botY = anchorY - halfSpan;
    buf.writeln('1.8 w');
    buf.writeln('$x $botY m $x $topY l S');
    buf.writeln('0.9 w');
    buf.writeln('${x + 3.5} $botY m ${x + 3.5} $topY l S');
    buf.writeln('1.2 w');
    buf.writeln('${x + 3.5} $topY m');
    buf.writeln(
      '${x + 14.0} $topY ${x + 14.0} ${anchorY + 2.0} ${x + 5.5} $anchorY c',
    );
    buf.writeln(
      '${x + 14.0} ${anchorY - 2.0} ${x + 14.0} $botY ${x + 3.5} $botY c S',
    );
  }

  static void renderRest(
    StringBuffer buf, {
    required int ticks,
    required double x,
    required double bottomY,
    required double staffSpace,
  }) {
    if (ticks >= 16) {
      final y = bottomY + (staffSpace * 3.0) - 3.5;
      writeFilledRectPath(buf, x - 5.0, y, 10.0, 3.5);
    } else if (ticks >= 8) {
      final y = bottomY + (staffSpace * 2.0);
      writeFilledRectPath(buf, x - 5.0, y, 10.0, 3.5);
    } else if (ticks >= 4) {
      final midY = bottomY + (staffSpace * 2.0);
      buf.writeln('1.2 w');
      buf.writeln(
        '${x - 2.0} ${midY + 10.0} m ${x + 3.0} ${midY + 4.0} l ${x - 3.0} $midY l ${x + 2.0} ${midY - 6.0} l ${x - 1.0} ${midY - 10.0} l S',
      );
    } else if (ticks >= 2) {
      final y = bottomY + (staffSpace * 2.0);
      buf.writeln('1.0 w');
      buf.writeln('${x + 2.0} ${y + 7.0} m ${x - 3.0} ${y - 7.0} l S');
      writeFilledRectPath(buf, x - 1.0, y + 4.0, 2.5, 2.5);
    } else {
      final y = bottomY + (staffSpace * 2.0);
      buf.writeln('1.0 w');
      buf.writeln('${x + 2.0} ${y + 10.0} m ${x - 4.0} ${y - 8.0} l S');
      writeFilledRectPath(buf, x - 1.0, y + 6.0, 2.2, 2.2);
      writeFilledRectPath(buf, x - 2.5, y + 0.5, 2.2, 2.2);
    }
  }

  static Uint8List buildPdfDocument(
    List<String> pageContents, {
    required CanonicalPdfLayoutConfig layout,
    required String title,
    required String composer,
  }) {
    final pageCount = pageContents.length;
    final objects = <String>[];
    final cleanTitle = sanitizePdfText(title);
    final cleanComposer = sanitizePdfText(composer);

    objects.add('<<\n  /Type /Catalog\n  /Pages 2 0 R\n>>');
    final kids = List.generate(
      pageCount,
      (i) => '${4 + (i * 2)} 0 R',
    ).join(' ');
    objects.add('<<\n  /Type /Pages\n  /Kids [$kids]\n  /Count $pageCount\n>>');
    objects.add(
      '<<\n'
      '  /Title ($cleanTitle)\n'
      '  /Author ($cleanComposer)\n'
      '  /Creator (Tunner Music Studio)\n'
      '  /Producer (Tunner Canonical PDF Exporter)\n'
      '>>',
    );

    for (int p = 0; p < pageCount; p++) {
      final pageObjIndex = 4 + (p * 2);
      final contentObjIndex = pageObjIndex + 1;
      final contentStr = pageContents[p];
      final contentBytes = utf8.encode(contentStr);

      objects.add(
        '<<\n'
        '  /Type /Page\n'
        '  /Parent 2 0 R\n'
        '  /MediaBox [0 0 ${layout.pageWidth} ${layout.pageHeight}]\n'
        '  /Contents $contentObjIndex 0 R\n'
        '  /Resources <<\n'
        '    /Font <<\n'
        '      /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\n'
        '      /F2 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\n'
        '    >>\n'
        '  >>\n'
        '>>',
      );
      objects.add(
        '<<\n  /Length ${contentBytes.length}\n>>\nstream\n$contentStr\nendstream',
      );
    }

    final totalObjects = objects.length;
    final buffer = BytesBuilder();
    buffer.add(latin1.encode('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n'));
    final offsets = <int>[];

    for (int i = 0; i < totalObjects; i++) {
      offsets.add(buffer.length);
      buffer.add(utf8.encode('${i + 1} 0 obj\n${objects[i]}\nendobj\n'));
    }

    final startXref = buffer.length;
    final xrefBuf = StringBuffer()
      ..writeln('xref')
      ..writeln('0 ${totalObjects + 1}')
      ..writeln('0000000000 65535 f ');
    for (int i = 0; i < totalObjects; i++) {
      xrefBuf.writeln('${offsets[i].toString().padLeft(10, '0')} 00000 n ');
    }
    xrefBuf
      ..writeln('trailer')
      ..writeln('<<')
      ..writeln('  /Size ${totalObjects + 1}')
      ..writeln('  /Root 1 0 R')
      ..writeln('  /Info 3 0 R')
      ..writeln('>>')
      ..writeln('startxref')
      ..writeln('$startXref')
      ..writeln('%%EOF');
    buffer.add(utf8.encode(xrefBuf.toString()));
    return buffer.toBytes();
  }
}
