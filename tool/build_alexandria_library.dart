import 'dart:io';

import 'package:tunner/features/song_library/data/alexandria_library_file_exporter.dart';

void main() async {
  final dir = Directory('assets/alexandria_library');
  final manifest = await AlexandriaLibraryFileExporter.exportCatalogToDirectory(
    dir,
  );
  stdout.writeln(
    'Exported ${manifest['songCount']} songs to ${dir.path}: '
    '${manifest['totalCompressedBytes']} bytes vs '
    '${manifest['totalEquivalentWavBytes']} equiv WAV bytes '
    '(ratio ${(manifest['overallCompressionRatio'] as double).toStringAsFixed(1)}x)',
  );
}
