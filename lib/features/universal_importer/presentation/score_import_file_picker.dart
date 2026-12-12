import 'dart:typed_data';

import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/logging/domain/i_studio_logger.dart';

typedef FilePickerCallback =
    Future<({Uint8List bytes, String fileName})?> Function();

class ScoreImportFilePicker {
  static Future<({Uint8List bytes, String fileName})?> pick({
    IPlatformFileGateway? gateway,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) async {
    try {
      final effectiveGateway = gateway ?? const NoOpPlatformFileGateway();
      final picked = await effectiveGateway.pickFile(
        allowedExtensions: const [
          'mp3',
          'wav',
          'flac',
          'ogg',
          'm4a',
          'aac',
          'xml',
          'musicxml',
          'mxl',
          'mid',
          'midi',
          'abc',
          'pdf',
        ],
      );
      if (picked == null || picked.bytes == null) return null;
      return (bytes: picked.bytes!, fileName: picked.name);
    } catch (error, stackTrace) {
      logger.warning(
        'ScoreImportFilePicker',
        'No se pudo abrir el selector local de archivos: $error',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }
}
