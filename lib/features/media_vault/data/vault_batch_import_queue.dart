import 'dart:async';
import 'dart:isolate';

class BatchImportProgress {
  const BatchImportProgress({
    required this.processedCount,
    required this.totalCount,
    required this.importedPaths,
    required this.skippedPaths,
  });

  final int processedCount;
  final int totalCount;
  final List<String> importedPaths;
  final List<String> skippedPaths;

  double get fraction =>
      totalCount <= 0 ? 1.0 : (processedCount / totalCount).clamp(0.0, 1.0);
}

/// Isolate-backed batch folder sample importer with progress reporting and
/// extension filtering.
class VaultBatchImportQueue {
  const VaultBatchImportQueue._();

  static const Set<String> supportedExtensions = <String>{
    '.wav',
    '.flac',
    '.mp3',
    '.ogg',
    '.aiff',
    '.m4a',
  };

  static bool isSupportedAudioPath(String path) {
    final lower = path.toLowerCase();
    return supportedExtensions.any(lower.endsWith);
  }

  static Future<BatchImportProgress> runInIsolate(
    List<String> candidatePaths, {
    void Function(BatchImportProgress progress)? onProgress,
  }) async {
    final total = candidatePaths.length;
    final result = await Isolate.run(() {
      final imported = <String>[];
      final skipped = <String>[];
      for (final p in candidatePaths) {
        if (isSupportedAudioPath(p)) {
          imported.add(p);
        } else {
          skipped.add(p);
        }
      }
      return BatchImportProgress(
        processedCount: total,
        totalCount: total,
        importedPaths: imported,
        skippedPaths: skipped,
      );
    });
    onProgress?.call(result);
    return result;
  }
}
