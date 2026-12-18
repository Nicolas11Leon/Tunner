import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/vault_batch_import_queue.dart';

void main() {
  test(
    'VaultBatchImportQueue filters audio files in Isolate and reports progress',
    () async {
      BatchImportProgress? reported;
      final result = await VaultBatchImportQueue.runInIsolate(const [
        '/samples/kick.wav',
        '/samples/readme.txt',
        '/samples/pad.flac',
        '/samples/bass.mp3',
      ], onProgress: (p) => reported = p);

      expect(reported, isNotNull);
      expect(result.fraction, 1.0);
      expect(result.importedPaths.length, 3);
      expect(result.skippedPaths, ['/samples/readme.txt']);
    },
  );
}
