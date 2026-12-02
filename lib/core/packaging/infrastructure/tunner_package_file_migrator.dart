import 'dart:io';
import 'dart:typed_data';

import '../domain/tunner_project_migrator.dart';
import 'tunner_package_codec_service.dart';

/// Resultado de una migracion de archivo `.tunner` en disco.
class TunnerFileMigrationResult {
  final String filePath;
  final String? backupPath;
  final bool migrated;
  final int fromSchemaVersion;
  final int toSchemaVersion;

  const TunnerFileMigrationResult({
    required this.filePath,
    this.backupPath,
    required this.migrated,
    required this.fromSchemaVersion,
    required this.toSchemaVersion,
  });
}

/// Servicio de infraestructura para migrar archivos `.tunner` en contenedor ZIP (`PK\x03\x04`)
/// con escritura atomica, creacion previa de respaldo `<ruta>.bak` y restauracion reversible.
class TunnerPackageFileMigrator {
  final TunnerPackageCodecService _codec;
  final TunnerProjectMigrator _migrator;

  const TunnerPackageFileMigrator({
    TunnerPackageCodecService codec = const TunnerPackageCodecService(),
    TunnerProjectMigrator migrator = const TunnerProjectMigrator(),
  }) : _codec = codec,
       _migrator = migrator;

  /// Migra el archivo `.tunner` en [filePath] a `schemaVersion = 2` (`PPQ = 960`).
  /// Antes de sobrescribir, guarda los bytes originales exactos en `<filePath>.bak`.
  Future<TunnerFileMigrationResult> migrateFile(String filePath) async {
    final targetFile = File(filePath);
    if (!await targetFile.exists()) {
      throw FileSystemException(
        'El archivo .tunner a migrar no existe.',
        filePath,
      );
    }

    final originalBytes = await targetFile.readAsBytes();
    final decoded = _codec.decodePackage(originalBytes, verifyHashes: true);
    final result = _migrator.migrate(decoded);
    if (!result.migrated) {
      return TunnerFileMigrationResult(
        filePath: filePath,
        backupPath: null,
        migrated: false,
        fromSchemaVersion: result.fromSchemaVersion,
        toSchemaVersion: result.toSchemaVersion,
      );
    }

    final migratedBytes = _codec.encodePackage(result.package);
    final backupPath = await _writeWithBackupAtomically(
      filePath: filePath,
      originalBytes: originalBytes,
      newBytes: migratedBytes,
    );

    return TunnerFileMigrationResult(
      filePath: filePath,
      backupPath: backupPath,
      migrated: true,
      fromSchemaVersion: result.fromSchemaVersion,
      toSchemaVersion: result.toSchemaVersion,
    );
  }

  /// Revierte una migracion restaurando el contenido exacto de `<filePath>.bak`.
  Future<void> restoreFromBackup(String filePath) async {
    final bakFile = File('$filePath.bak');
    if (!await bakFile.exists()) {
      throw FileSystemException(
        'No existe respaldo .bak para restaurar el archivo .tunner.',
        bakFile.path,
      );
    }
    final bakBytes = await bakFile.readAsBytes();
    await writeBytesAtomically(filePath, bakBytes);
  }

  Future<String> _writeWithBackupAtomically({
    required String filePath,
    required Uint8List originalBytes,
    required Uint8List newBytes,
  }) async {
    final bakPath = '$filePath.bak';
    await writeBytesAtomically(bakPath, originalBytes);
    await writeBytesAtomically(filePath, newBytes);
    return bakPath;
  }

  /// Escribe [bytes] de forma atomica mediante archivo temporal `.tmp`, `flush: true` y `rename`.
  static Future<void> writeBytesAtomically(
    String filePath,
    Uint8List bytes,
  ) async {
    final targetFile = File(filePath);
    await targetFile.parent.create(recursive: true);
    final tmpFile = File(
      '$filePath.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await tmpFile.writeAsBytes(bytes, flush: true);
      await tmpFile.rename(filePath);
    } catch (_) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }
}
