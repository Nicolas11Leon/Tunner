import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../core/file_system/data/atomic_file_writer.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../domain/app_user_settings_entity.dart';
import '../domain/i_local_persistence_service.dart';

/// Implementacion Pure Dart para persistencia local offline atomica en archivos JSON.
///
/// Cumple con escritura atomica mediante [AtomicFileWriter], cuarentena de archivos
/// corruptos en `.corrupt-<timestamp>`, parseo tolerante, cola secuencial sin busy-waiting
/// y resolucion de directorio inyectable (sin dependencias de `package:flutter/` ni `path_provider`).
class AtomicJsonFilePersistenceService implements ILocalPersistenceService {
  final Future<Directory> Function() _directoryProvider;
  final String _fileName;
  final IStudioLogger _logger;
  final AtomicFileWriter _atomicFileWriter;
  Future<void>? _pendingSaveOperation;

  AtomicJsonFilePersistenceService({
    Directory? directory,
    Future<Directory> Function()? directoryProvider,
    Future<String> Function()? directoryPathProvider,
    String fileName = 'tunner_settings.json',
    IStudioLogger logger = const NoOpStudioLogger(),
    AtomicFileWriter atomicFileWriter = const AtomicFileWriter(),
  }) : _directoryProvider = _resolveDirectoryProvider(
         directory: directory,
         directoryProvider: directoryProvider,
         directoryPathProvider: directoryPathProvider,
       ),
       _fileName = fileName,
       _logger = logger,
       _atomicFileWriter = atomicFileWriter;

  static Future<Directory> Function() _resolveDirectoryProvider({
    Directory? directory,
    Future<Directory> Function()? directoryProvider,
    Future<String> Function()? directoryPathProvider,
  }) {
    if (directory != null) {
      return () async => directory;
    }
    if (directoryProvider != null) {
      return directoryProvider;
    }
    if (directoryPathProvider != null) {
      return () async => Directory(await directoryPathProvider());
    }
    throw StateError(
      'No directory or directory provider supplied to AtomicJsonFilePersistenceService. '
      'Silent fallback to Directory.systemTemp is prohibited in production.',
    );
  }

  Future<File> _getTargetFile() async {
    final directory = await _directoryProvider();
    final normalizedPath =
        directory.path.endsWith('/') || directory.path.endsWith('\\')
        ? directory.path.substring(0, directory.path.length - 1)
        : directory.path;
    return File('$normalizedPath/$_fileName');
  }

  Future<void> _quarantineCorruptFile(File file, Object reason) async {
    try {
      if (!await file.exists()) return;
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      var quarantinePath = '${file.path}.corrupt-$timestamp';
      var disambiguator = 1;
      while (FileSystemEntity.typeSync(quarantinePath, followLinks: false) !=
          FileSystemEntityType.notFound) {
        quarantinePath = '${file.path}.corrupt-$timestamp-$disambiguator';
        disambiguator++;
      }
      await file.rename(quarantinePath);
      _logger.warning(
        'AtomicJsonFilePersistenceService',
        'Archivo de configuracion corrupto movido a cuarentena ($quarantinePath): $reason',
      );
    } catch (e, st) {
      _logger.warning(
        'AtomicJsonFilePersistenceService',
        'No se pudo mover archivo corrupto a cuarentena: $e',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<AppUserSettingsEntity> loadSettings() async {
    final pending = _pendingSaveOperation;
    if (pending != null) {
      try {
        await pending;
      } catch (e, st) {
        _logger.warning(
          'AtomicJsonFilePersistenceService',
          'Pending save failed prior to loadSettings',
          error: e,
          stackTrace: st,
        );
      }
    }

    File? targetFile;
    try {
      targetFile = await _getTargetFile();
      if (!await targetFile.exists()) {
        return AppUserSettingsEntity.defaultSettings;
      }

      final content = await targetFile.readAsString();
      if (content.trim().isEmpty) {
        await _quarantineCorruptFile(
          targetFile,
          'Archivo de configuracion vacio',
        );
        return AppUserSettingsEntity.defaultSettings;
      }

      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) {
        await _quarantineCorruptFile(
          targetFile,
          'La raiz del JSON no es un objeto (${decoded.runtimeType})',
        );
        return AppUserSettingsEntity.defaultSettings;
      }

      return AppUserSettingsEntity.fromMap(
        decoded,
        onCorruptEntry: (message) {
          _logger.warning('AtomicJsonFilePersistenceService', message);
        },
      );
    } on FormatException catch (e, st) {
      _logger.warning(
        'AtomicJsonFilePersistenceService',
        'JSON corrupto detectado en loadSettings',
        error: e,
        stackTrace: st,
      );
      if (targetFile != null) {
        await _quarantineCorruptFile(targetFile, e);
      }
      return AppUserSettingsEntity.defaultSettings;
    } catch (e, st) {
      _logger.warning(
        'AtomicJsonFilePersistenceService',
        'Advertencia en loadSettings',
        error: e,
        stackTrace: st,
      );
      if (targetFile != null) {
        await _quarantineCorruptFile(targetFile, e);
      }
      return AppUserSettingsEntity.defaultSettings;
    }
  }

  @override
  Future<void> saveSettings(AppUserSettingsEntity settings) async {
    final previous = _pendingSaveOperation;
    final completer = Completer<void>();
    _pendingSaveOperation = completer.future;

    if (previous != null) {
      try {
        await previous;
      } catch (e, st) {
        _logger.warning(
          'AtomicJsonFilePersistenceService',
          'Previous save failed prior to saveSettings',
          error: e,
          stackTrace: st,
        );
      }
    }

    try {
      final targetFile = await _getTargetFile();
      final jsonString = jsonEncode(settings.toMap());
      await _atomicFileWriter.writeStringAtomically(
        targetFile.path,
        jsonString,
        keepBackup: true,
      );
    } catch (e, st) {
      _logger.error(
        'AtomicJsonFilePersistenceService',
        'Error critico al persistir configuraciones',
        error: e,
        stackTrace: st,
      );
      rethrow;
    } finally {
      completer.complete();
    }
  }

  @override
  Future<void> clearSettings() async {
    try {
      final targetFile = await _getTargetFile();
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      final backupFile = File('${targetFile.path}.bak');
      if (await backupFile.exists()) {
        await backupFile.delete();
      }
      final tempFile = File('${targetFile.path}.tmp');
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      final parentDir = targetFile.parent;
      if (await parentDir.exists()) {
        final targetBaseName = targetFile.path
            .replaceAll('\\', '/')
            .split('/')
            .last;
        final orphanPrefix = '$targetBaseName.';
        final atomicTempPrefix = '$targetBaseName.tmp.';
        await for (final entity in parentDir.list(followLinks: false)) {
          if (entity is! File) continue;
          final entityName = entity.path.replaceAll('\\', '/').split('/').last;
          final isLegacyOrphan =
              entityName.startsWith(orphanPrefix) &&
              entityName.endsWith('.tmp');
          final isAtomicTemp = entityName.startsWith(atomicTempPrefix);
          if (isLegacyOrphan || isAtomicTemp) {
            try {
              await entity.delete();
            } catch (e, st) {
              _logger.warning(
                'AtomicJsonFilePersistenceService',
                'Advertencia al eliminar temporal huerfano $entityName',
                error: e,
                stackTrace: st,
              );
            }
          }
        }
      }
    } catch (e, st) {
      _logger.warning(
        'AtomicJsonFilePersistenceService',
        'Advertencia al limpiar configuraciones',
        error: e,
        stackTrace: st,
      );
    }
  }
}
