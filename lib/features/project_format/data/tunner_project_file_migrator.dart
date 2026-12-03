import 'dart:io';

import '../../../core/packaging/infrastructure/tunner_package_codec_service.dart';
import '../../../core/packaging/infrastructure/tunner_package_file_migrator.dart';
import '../../sheet_music/domain/hierarchical_score_migrator.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../domain/tunner_project_package.dart';
import 'tunner_binary_project_codec.dart';

/// Migrador unificado en disco para archivos `.tunner` en formato binario (`TUNP`)
/// o contenedor ZIP (`PK\x03\x04`), con `schemaVersion = 2` (`PPQ = 960`),
/// respaldo `<ruta>.bak` reversible y escritura atomica.
class TunnerProjectFileMigrator {
  final TunnerBinaryProjectCodec _binaryCodec;
  final TunnerPackageFileMigrator _zipMigrator;
  final HierarchicalScoreMigrator _scoreMigrator;

  TunnerProjectFileMigrator({
    TunnerBinaryProjectCodec? binaryCodec,
    TunnerPackageFileMigrator? zipMigrator,
    HierarchicalScoreMigrator scoreMigrator = const HierarchicalScoreMigrator(),
  }) : _binaryCodec = binaryCodec ?? TunnerBinaryProjectCodec(),
       _zipMigrator = zipMigrator ?? const TunnerPackageFileMigrator(),
       _scoreMigrator = scoreMigrator;

  /// Migra un paquete en memoria [TunnerProjectPackage] a `schemaVersion = 2` (`PPQ = 960`).
  TunnerProjectPackage migratePackage(TunnerProjectPackage package) {
    if (package.schemaVersion >= TunnerProjectPackage.currentSchemaVersion) {
      return package;
    }

    final migratedSongs = package.songPackages.map((song) {
      final migratedScore = _scoreMigrator.migrateToPpq960(song.score);
      final migratedStems = <String, HierarchicalScore>{};
      for (final entry in song.stemScores.entries) {
        migratedStems[entry.key] = _scoreMigrator.migrateToPpq960(entry.value);
      }
      return song.copyWith(score: migratedScore, stemScores: migratedStems);
    }).toList();

    return package.copyWith(
      schemaVersion: TunnerProjectPackage.currentSchemaVersion,
      songPackages: migratedSongs,
    );
  }

  /// Migra un archivo `.tunner` en disco (despachando `PK\x03\x04` vs `TUNP`),
  /// escribiendo los bytes originales en `<filePath>.bak` antes de sobrescribir.
  Future<TunnerFileMigrationResult> migrateFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException(
        'El archivo .tunner a migrar no existe.',
        filePath,
      );
    }

    final originalBytes = await file.readAsBytes();
    TunnerPackageCodecService.validateMagicBytes(originalBytes);

    if (TunnerPackageCodecService.isZipMagicBytes(originalBytes)) {
      return _zipMigrator.migrateFile(filePath);
    }

    final package = _binaryCodec.decodeProject(originalBytes);
    final fromVersion = package.schemaVersion;
    if (fromVersion >= TunnerProjectPackage.currentSchemaVersion) {
      return TunnerFileMigrationResult(
        filePath: filePath,
        backupPath: null,
        migrated: false,
        fromSchemaVersion: fromVersion,
        toSchemaVersion: fromVersion,
      );
    }

    final migratedPackage = migratePackage(package);
    final migratedBytes = _binaryCodec.encodeProject(migratedPackage);

    final bakPath = '$filePath.bak';
    await TunnerPackageFileMigrator.writeBytesAtomically(
      bakPath,
      originalBytes,
    );
    await TunnerPackageFileMigrator.writeBytesAtomically(
      filePath,
      migratedBytes,
    );

    return TunnerFileMigrationResult(
      filePath: filePath,
      backupPath: bakPath,
      migrated: true,
      fromSchemaVersion: fromVersion,
      toSchemaVersion: TunnerProjectPackage.currentSchemaVersion,
    );
  }

  /// Restaura atomicamente el archivo `.tunner` desde su respaldo `<filePath>.bak`.
  Future<void> restoreFromBackup(String filePath) =>
      _zipMigrator.restoreFromBackup(filePath);
}
