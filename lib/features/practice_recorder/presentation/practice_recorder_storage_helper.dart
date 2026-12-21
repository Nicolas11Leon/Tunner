import 'dart:typed_data';

import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../domain/i_practice_recorder_service.dart';
import '../domain/practice_recording_entity.dart';

/// Resuelve rutas de destino y lectura de bytes WAV para tomas de práctica.
class PracticeRecorderStorageHelper {
  final IPlatformFileGateway _platformFileGateway;
  final IPracticeRecorderService _recorderService;
  final Future<String> Function()? _recordingPathProvider;
  final IStudioLogger _logger;

  const PracticeRecorderStorageHelper({
    required IPlatformFileGateway platformFileGateway,
    required IPracticeRecorderService recorderService,
    required IStudioLogger logger,
    Future<String> Function()? recordingPathProvider,
  }) : _platformFileGateway = platformFileGateway,
       _recorderService = recorderService,
       _recordingPathProvider = recordingPathProvider,
       _logger = logger;

  /// Retorna la ruta WAV de destino con respaldo seguro si el gateway de documentos falla.
  Future<String> resolveRecordingPath() async {
    if (_recordingPathProvider != null) {
      return _recordingPathProvider();
    }
    try {
      final dirPath = await _platformFileGateway.getDocumentsDirectoryPath();
      return '$dirPath/take_${DateTime.now().millisecondsSinceEpoch}.wav';
    } catch (e, st) {
      _logger.warning(
        'PracticeRecorderController',
        'Fallback a directorio temporal para grabacion: $e',
        error: e,
        stackTrace: st,
      );
      try {
        final tempDir = await _platformFileGateway.getTemporaryDirectoryPath();
        return '$tempDir/tunner_take_${DateTime.now().millisecondsSinceEpoch}.wav';
      } catch (tempError, tempSt) {
        _logger.warning(
          'PracticeRecorderController',
          'Fallback a ruta relativa para grabacion: $tempError',
          error: tempError,
          stackTrace: tempSt,
        );
        return 'tunner_take_${DateTime.now().millisecondsSinceEpoch}.wav';
      }
    }
  }

  /// Lee los bytes WAV reales de [recording] sin acoplar el controlador a `dart:io`.
  Future<Uint8List?> readRecordedWavBytes(PracticeRecordingEntity recording) async {
    final path = recording.filePath.trim();
    if (path.isEmpty) return null;

    final gateway = _platformFileGateway;
    if (gateway is IStudioFileBytesReader) {
      try {
        final bytes = await (gateway as IStudioFileBytesReader).readFileBytes(
          path,
        );
        if (bytes != null && bytes.isNotEmpty) {
          return bytes;
        }
      } catch (e, st) {
        _logger.warning(
          'PracticeRecorderController',
          'Error leyendo toma grabada via gateway: $e',
          error: e,
          stackTrace: st,
        );
      }
    }

    final recorder = _recorderService;
    if (recorder is IRecordedTakeAudioReader) {
      return (recorder as IRecordedTakeAudioReader).readRecordedWavBytes(path);
    }
    return null;
  }
}
