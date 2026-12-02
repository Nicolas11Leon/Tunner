import '../../domain/theory/theory.dart';
import 'tunner_project_manifest_entity.dart';
import 'tunner_project_package_entity.dart';

/// Resultado inmutable de una migracion en memoria de [TunnerProjectPackageEntity].
class TunnerPackageMigrationResult {
  final TunnerProjectPackageEntity package;
  final bool migrated;
  final int fromSchemaVersion;
  final int toSchemaVersion;

  const TunnerPackageMigrationResult({
    required this.package,
    required this.migrated,
    required this.fromSchemaVersion,
    required this.toSchemaVersion,
  });
}

/// Migrador puro de dominio para paquetes canonicos `.tunner` ([TunnerProjectPackageEntity]).
///
/// Actualiza `manifest.schemaVersion` desde v1 (`1/16`) hacia v2 (`PPQ = 960`)
/// escalando `startTick`, `durationTicks` y `ticksPerQuarter` dentro de `scoreJson`
/// mediante [legacyTickToPpq960Factor] (`240`), manteniendo reversibilidad hacia v1.
class TunnerProjectMigrator {
  static const int legacySchemaVersion = 1;
  static const int currentSchemaVersion =
      TunnerProjectManifestEntity.currentSchemaVersion;

  const TunnerProjectMigrator();

  /// Migra un [TunnerProjectPackageEntity] a `schemaVersion = 2` (`PPQ = 960`).
  TunnerPackageMigrationResult migrate(TunnerProjectPackageEntity package) {
    final fromVersion = package.manifest.schemaVersion;
    if (fromVersion >= currentSchemaVersion) {
      return TunnerPackageMigrationResult(
        package: package,
        migrated: false,
        fromSchemaVersion: fromVersion,
        toSchemaVersion: fromVersion,
      );
    }

    final migratedScore = package.scoreJson != null
        ? migrateScoreJsonMap(
            package.scoreJson!,
            defaultBpm: package.manifest.bpm,
          )
        : null;

    final updatedManifest = package.manifest.copyWith(
      schemaVersion: currentSchemaVersion,
      modifiedAt: DateTime.now(),
      metadata: <String, dynamic>{
        ...package.manifest.metadata,
        'migratedFromSchemaVersion': fromVersion,
        'ppq': ppq,
      },
    );

    return TunnerPackageMigrationResult(
      package: package.copyWith(
        manifest: updatedManifest,
        scoreJson: migratedScore,
      ),
      migrated: true,
      fromSchemaVersion: fromVersion,
      toSchemaVersion: currentSchemaVersion,
    );
  }

  /// Revierte un [TunnerProjectPackageEntity] desde `schemaVersion = 2` hacia v1.
  TunnerPackageMigrationResult rollback(TunnerProjectPackageEntity package) {
    final fromVersion = package.manifest.schemaVersion;
    if (fromVersion <= legacySchemaVersion) {
      return TunnerPackageMigrationResult(
        package: package,
        migrated: false,
        fromSchemaVersion: fromVersion,
        toSchemaVersion: fromVersion,
      );
    }

    final revertedScore = package.scoreJson != null
        ? rollbackScoreJsonMap(package.scoreJson!)
        : null;

    final updatedMeta = Map<String, dynamic>.from(package.manifest.metadata)
      ..remove('migratedFromSchemaVersion')
      ..remove('ppq');

    final updatedManifest = package.manifest.copyWith(
      schemaVersion: legacySchemaVersion,
      modifiedAt: DateTime.now(),
      metadata: updatedMeta,
    );

    return TunnerPackageMigrationResult(
      package: package.copyWith(
        manifest: updatedManifest,
        scoreJson: revertedScore,
      ),
      migrated: true,
      fromSchemaVersion: fromVersion,
      toSchemaVersion: legacySchemaVersion,
    );
  }

  /// Escala un mapa JSON de partitura (`HierarchicalScore` o legacy score) de v1 a v2 (`PPQ = 960`).
  static Map<String, dynamic> migrateScoreJsonMap(
    Map<String, dynamic> scoreJson, {
    double defaultBpm = 120.0,
  }) {
    final currentVersion = (scoreJson['schemaVersion'] as num?)?.toInt() ?? 1;
    final currentTpq =
        (scoreJson['ticksPerQuarter'] as num?)?.toInt() ??
        (currentVersion >= currentSchemaVersion ? ppq : legacyTicksPerQuarter);
    if (currentVersion >= currentSchemaVersion && currentTpq == ppq) {
      return Map<String, dynamic>.from(scoreJson);
    }

    final scaleFactor = currentTpq > 0
        ? (ppq ~/ currentTpq)
        : legacyTickToPpq960Factor;
    final out = Map<String, dynamic>.from(scoreJson);
    out['schemaVersion'] = currentSchemaVersion;
    out['ticksPerQuarter'] = ppq;

    final rawMeasures = scoreJson['measures'];
    if (rawMeasures is List) {
      out['measures'] = rawMeasures.map((rawMeasure) {
        if (rawMeasure is! Map) return rawMeasure;
        final measureMap = Map<String, dynamic>.from(rawMeasure);
        final measureTpq =
            (measureMap['ticksPerQuarter'] as num?)?.toInt() ?? currentTpq;
        final measureScale = measureTpq == ppq
            ? 1
            : (measureTpq > 0 ? (ppq ~/ measureTpq) : scaleFactor);
        measureMap['ticksPerQuarter'] = ppq;

        final rawNotes = measureMap['notes'];
        if (rawNotes is List) {
          measureMap['notes'] = rawNotes.map((rawNote) {
            if (rawNote is! Map) return rawNote;
            final noteMap = Map<String, dynamic>.from(rawNote);
            if (noteMap['startTick'] is num) {
              noteMap['startTick'] =
                  (noteMap['startTick'] as num).toInt() * measureScale;
            }
            if (noteMap['durationTicks'] is num) {
              noteMap['durationTicks'] =
                  (noteMap['durationTicks'] as num).toInt() * measureScale;
            }
            return noteMap;
          }).toList();
        }
        return measureMap;
      }).toList();
    }

    if (!out.containsKey('tempoMap')) {
      final rawBpm = (out['baseBpm'] as num?)?.toDouble() ?? defaultBpm;
      final safeBpm = rawBpm > 0 ? rawBpm : 120.0;
      out['tempoMap'] = TempoMap.constant(safeBpm).toJson();
    }

    return out;
  }

  /// Revierte un mapa JSON de partitura desde `PPQ = 960` hacia v1 (`1/16`).
  static Map<String, dynamic> rollbackScoreJsonMap(
    Map<String, dynamic> scoreJson,
  ) {
    final currentVersion = (scoreJson['schemaVersion'] as num?)?.toInt() ?? 1;
    final currentTpq =
        (scoreJson['ticksPerQuarter'] as num?)?.toInt() ??
        (currentVersion >= currentSchemaVersion ? ppq : legacyTicksPerQuarter);
    if (currentVersion <= legacySchemaVersion &&
        currentTpq == legacyTicksPerQuarter) {
      return Map<String, dynamic>.from(scoreJson);
    }

    final factor = currentTpq > legacyTicksPerQuarter
        ? (currentTpq ~/ legacyTicksPerQuarter)
        : legacyTickToPpq960Factor;

    final out = Map<String, dynamic>.from(scoreJson);
    out['schemaVersion'] = legacySchemaVersion;
    out['ticksPerQuarter'] = legacyTicksPerQuarter;

    final rawMeasures = scoreJson['measures'];
    if (rawMeasures is List) {
      out['measures'] = rawMeasures.map((rawMeasure) {
        if (rawMeasure is! Map) return rawMeasure;
        final measureMap = Map<String, dynamic>.from(rawMeasure);
        measureMap['ticksPerQuarter'] = legacyTicksPerQuarter;

        final rawNotes = measureMap['notes'];
        if (rawNotes is List) {
          measureMap['notes'] = rawNotes.map((rawNote) {
            if (rawNote is! Map) return rawNote;
            final noteMap = Map<String, dynamic>.from(rawNote);
            if (noteMap['startTick'] is num) {
              noteMap['startTick'] =
                  (noteMap['startTick'] as num).toInt() ~/ factor;
            }
            if (noteMap['durationTicks'] is num) {
              final rawDur = (noteMap['durationTicks'] as num).toInt();
              noteMap['durationTicks'] = (rawDur / factor).round().clamp(
                1,
                1 << 20,
              );
            }
            return noteMap;
          }).toList();
        }
        return measureMap;
      }).toList();
    }

    return out;
  }
}
