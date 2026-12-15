import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// MusicXML 4.0 ZIP container. The first entry is the uncompressed MIME marker.
class CompressedMusicXmlExporter {
  const CompressedMusicXmlExporter();

  Uint8List encode(String musicXml) {
    final archive = Archive();
    final mime = ascii.encode('application/vnd.recordare.musicxml');
    archive.addFile(
      ArchiveFile('mimetype', mime.length, mime)
        ..compression = CompressionType.none,
    );
    final manifest = utf8.encode(
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<container><rootfiles><rootfile full-path="score.musicxml" '
      'media-type="application/vnd.recordare.musicxml+xml"/>'
      '</rootfiles></container>',
    );
    archive.addFile(
      ArchiveFile('META-INF/container.xml', manifest.length, manifest),
    );
    final score = utf8.encode(musicXml);
    archive.addFile(ArchiveFile('score.musicxml', score.length, score));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}
