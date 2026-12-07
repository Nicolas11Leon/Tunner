import 'dart:convert';
import 'dart:io';

import '../domain/alexandria_library_catalog.dart';
import '../domain/sequence_lossless_codec.dart';

/// Disk exporter for [AlexandriaLibraryCatalog] `.tunner.seq` files and `manifest.json`.
class AlexandriaLibraryFileExporter {
  const AlexandriaLibraryFileExporter._();

  /// Exports all presets as `.tunner.seq` files plus `manifest.json` into [targetDir].
  static Future<Map<String, dynamic>> exportCatalogToDirectory(
    Directory targetDir,
  ) async {
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }

    final entries = <Map<String, dynamic>>[];
    int totalCompressedBytes = 0;
    int totalEquivalentWavBytes = 0;

    for (final preset in AlexandriaLibraryCatalog.presets) {
      final doc = preset.buildDocument();
      final encoded = SymbolicSequenceCodec.encodeSong(doc);
      final fileName = '${preset.id}.tunner.seq';
      final file = File('${targetDir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(encoded.bytes, flush: true);

      totalCompressedBytes += encoded.stats.compressedBytes;
      totalEquivalentWavBytes += encoded.stats.originalBytes;

      entries.add({
        'id': preset.id,
        'title': preset.title,
        'genre': preset.genre,
        'bpm': preset.bpm,
        'file': fileName,
        'compressedBytes': encoded.stats.compressedBytes,
        'equivalentWavBytes': encoded.stats.originalBytes,
        'compressionRatio': encoded.stats.compressionRatio,
        'uniqueMotifs': encoded.stats.predictorOrder,
      });
    }

    final manifest = {
      'library': 'Tunner Alexandria Sequence Library',
      'songCount': entries.length,
      'totalCompressedBytes': totalCompressedBytes,
      'totalEquivalentWavBytes': totalEquivalentWavBytes,
      'overallCompressionRatio': totalCompressedBytes == 0
          ? 0.0
          : totalEquivalentWavBytes / totalCompressedBytes,
      'songs': entries,
    };

    final manifestFile = File(
      '${targetDir.path}${Platform.pathSeparator}manifest.json',
    );
    await manifestFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(manifest),
      flush: true,
    );

    return manifest;
  }
}
