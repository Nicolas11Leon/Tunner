import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

class PedagogySessionPoint {
  const PedagogySessionPoint({
    required this.label,
    required this.pitchAccuracyPercent,
    required this.rhythmAccuracyPercent,
  });

  final String label;
  final double pitchAccuracyPercent;
  final double rhythmAccuracyPercent;
}

/// Generates a minimal valid single-page PDF pedagogical report with vector
/// pitch & rhythm progress bar charts inside a background `Isolate`.
class PedagogyProgressPdfReport {
  const PedagogyProgressPdfReport._();

  static Future<Uint8List> generateInIsolate({
    required String studentName,
    required List<PedagogySessionPoint> points,
  }) {
    return Isolate.run(() => _buildPdf(studentName, points));
  }

  static Uint8List _buildPdf(
    String studentName,
    List<PedagogySessionPoint> points,
  ) {
    final stream = StringBuffer()
      ..writeln(
        'BT /F1 14 Tf 50 750 Td (Tunner Pedagogy Report: $studentName) Tj ET',
      );

    var y = 710.0;
    for (final pt in points.take(12)) {
      final pW = (pt.pitchAccuracyPercent.clamp(0.0, 100.0) * 2.0)
          .toStringAsFixed(1);
      final rW = (pt.rhythmAccuracyPercent.clamp(0.0, 100.0) * 2.0)
          .toStringAsFixed(1);
      stream
        ..writeln('0.18 0.65 0.90 rg 160 ${y.toStringAsFixed(1)} $pW 8 re f')
        ..writeln(
          '0.20 0.80 0.45 rg 160 ${(y - 10).toStringAsFixed(1)} $rW 8 re f',
        )
        ..writeln(
          '0 0 0 rg BT /F1 9 Tf 50 ${(y - 4).toStringAsFixed(1)} Td (${pt.label}) Tj ET',
        );
      y -= 32.0;
    }

    final contentBytes = utf8.encode(stream.toString());
    final objs = <String>[
      '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n',
      '2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n',
      '3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj\n',
      '4 0 obj << /Length ${contentBytes.length} >>\nstream\n${stream.toString()}endstream\nendobj\n',
      '5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n',
    ];

    final pdf = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[0];
    for (final o in objs) {
      offsets.add(pdf.length);
      pdf.write(o);
    }
    final xrefOffset = pdf.length;
    pdf.writeln('xref\n0 ${objs.length + 1}');
    pdf.writeln('0000000000 65535 f ');
    for (var i = 1; i < offsets.length; i++) {
      pdf.writeln('${offsets[i].toString().padLeft(10, '0')} 00000 n ');
    }
    pdf.writeln('trailer << /Size ${objs.length + 1} /Root 1 0 R >>');
    pdf.writeln('startxref\n$xrefOffset\n%%EOF');
    return Uint8List.fromList(utf8.encode(pdf.toString()));
  }
}
