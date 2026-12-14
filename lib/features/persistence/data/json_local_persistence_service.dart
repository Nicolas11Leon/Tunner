import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../core/logging/domain/i_studio_logger.dart';
import '../../../core/logging/infrastructure/studio_debug_logger.dart';
import 'atomic_json_file_persistence_service.dart';

/// Adaptador Flutter de infraestructura para persistencia local offline atomica en JSON.
///
/// Delega toda la logica de E/S atomica en [AtomicJsonFilePersistenceService] (Pure Dart)
/// e inyecta por defecto `getApplicationDocumentsDirectory()` y [StudioDebugLogger].
class JsonLocalPersistenceService extends AtomicJsonFilePersistenceService {
  JsonLocalPersistenceService({
    Future<String> Function()? documentsPathProvider,
    super.fileName = 'tunner_settings.json',
    IStudioLogger? logger,
    super.atomicFileWriter,
  }) : super(
         directoryPathProvider: () => _documentsPathWithFallback(
           documentsPathProvider ?? _applicationDocumentsPath,
           logger ?? StudioDebugLogger.instance,
         ),
         logger: logger ?? StudioDebugLogger.instance,
       );

  static Future<String> _applicationDocumentsPath() async =>
      (await getApplicationDocumentsDirectory()).path;

  static Future<String> _documentsPathWithFallback(
    Future<String> Function() documentsPathProvider,
    IStudioLogger logger,
  ) async {
    try {
      return await documentsPathProvider();
    } catch (error, stackTrace) {
      logger.warning(
        'JsonLocalPersistenceService',
        'No se pudo resolver el directorio de documentos; se usará el temporal.',
        error: error,
        stackTrace: stackTrace,
      );
      return Directory.systemTemp.path;
    }
  }
}
