import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Produces PDF fixtures with byte-accurate offsets including the free entry.
Uint8List classicPdf(List<String> objects, {String trailerEntries = ''}) {
  final body = BytesBuilder()..add(latin1.encode('%PDF-1.4\n'));
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(body.length);
    body.add(latin1.encode('${i + 1} 0 obj\n${objects[i]}\nendobj\n'));
  }
  final xref = body.length;
  final rows = offsets
      .map((n) => '${n.toString().padLeft(10, '0')} 00000 n \n')
      .join();
  final count = offsets.length + 1;
  body.add(
    latin1.encode(
      'xref\n0 $count\n0000000000 65535 f \n${rows}trailer\n'
      '<< /Size $count /Root 1 0 R $trailerEntries >>\nstartxref\n$xref\n%%EOF\n',
    ),
  );
  return body.toBytes();
}

String pdfStream(String text, {bool compress = false}) {
  final source = latin1.encode(text);
  final data = compress ? ZLibEncoder().encode(source) : source;
  final filter = compress ? ' /Filter /FlateDecode' : '';
  return '<< /Length ${data.length}$filter >>\nstream\n${latin1.decode(data)}\nendstream';
}

Uint8List staffPdf(
  String drawing, {
  String? title,
  bool compress = false,
}) => classicPdf([
  '<< /Type /Catalog /Pages 2 0 R >>',
  '<< /Type /Pages /Kids [3 0 R] /Count 1 /Resources << >> /MediaBox [0 0 600 500] >>',
  '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
  pdfStream(drawing, compress: compress),
  if (title != null) '<< /Title ($title) >>',
], trailerEntries: title != null ? '/Info 5 0 R' : '');
