import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/core/packaging/domain/tunner_project_manifest_entity.dart';
import 'package:tunner/core/packaging/domain/tunner_project_migrator.dart';
import 'package:tunner/core/packaging/domain/tunner_project_package_entity.dart';

void main() {
  group('TunnerProjectMigrator score maps', () {
    test('scales legacy ticks and preserves heterogeneous entries', () {
      final source = <String, dynamic>{
        'schemaVersion': 1,
        'ticksPerQuarter': legacyTicksPerQuarter,
        'baseBpm': 0,
        'measures': [
          <String, dynamic>{
            'ticksPerQuarter': legacyTicksPerQuarter,
            'notes': [
              <String, dynamic>{'startTick': 2, 'durationTicks': 4},
              <String, dynamic>{'startTick': 'unknown', 'durationTicks': null},
              'opaque-note',
            ],
          },
          'opaque-measure',
          <String, dynamic>{
            'ticksPerQuarter': 0,
            'notes': [
              <String, dynamic>{'startTick': 1, 'durationTicks': 2},
            ],
          },
          <String, dynamic>{
            'ticksPerQuarter': ppq,
            'notes': [
              <String, dynamic>{'startTick': 2, 'durationTicks': 3},
            ],
          },
        ],
      };

      final migrated = TunnerProjectMigrator.migrateScoreJsonMap(source);
      final measures = migrated['measures']! as List<dynamic>;

      expect(
        migrated['schemaVersion'],
        TunnerProjectMigrator.currentSchemaVersion,
      );
      expect(migrated['ticksPerQuarter'], ppq);
      expect(migrated['tempoMap'], TempoMap.constant(120).toJson());
      expect((measures[0] as Map)['ticksPerQuarter'], ppq);
      final notes = (measures[0] as Map)['notes'] as List<dynamic>;
      expect((notes[0] as Map)['startTick'], 2 * legacyTickToPpq960Factor);
      expect((notes[0] as Map)['durationTicks'], 4 * legacyTickToPpq960Factor);
      expect((notes[1] as Map)['startTick'], 'unknown');
      expect((notes[1] as Map)['durationTicks'], isNull);
      expect(notes[2], 'opaque-note');
      expect(measures[1], 'opaque-measure');
      expect(
        (((measures[2] as Map)['notes'] as List).single as Map)['startTick'],
        legacyTickToPpq960Factor,
      );
      expect(
        (((measures[3] as Map)['notes'] as List).single as Map)['startTick'],
        2,
      );
      expect(
        source['schemaVersion'],
        1,
        reason: 'Migration must not mutate input.',
      );
    });

    test('keeps current maps and existing tempo maps unchanged', () {
      final source = <String, dynamic>{
        'schemaVersion': TunnerProjectMigrator.currentSchemaVersion,
        'ticksPerQuarter': ppq,
        'tempoMap': <String, dynamic>{'events': <dynamic>[]},
      };

      final migrated = TunnerProjectMigrator.migrateScoreJsonMap(source);
      expect(migrated, source);
      expect(identical(migrated, source), isFalse);
      expect(migrated.containsKey('baseBpm'), isFalse);
    });

    test('rolls PPQ maps back and clamps sub-legacy durations to one tick', () {
      final source = <String, dynamic>{
        'schemaVersion': TunnerProjectMigrator.currentSchemaVersion,
        'ticksPerQuarter': ppq,
        'measures': [
          <String, dynamic>{
            'notes': [
              <String, dynamic>{'startTick': 480, 'durationTicks': 240},
              <String, dynamic>{'startTick': 1, 'durationTicks': 1},
              'opaque-note',
            ],
          },
          'opaque-measure',
        ],
      };

      final rolledBack = TunnerProjectMigrator.rollbackScoreJsonMap(source);
      final measures = rolledBack['measures']! as List<dynamic>;
      final notes = (measures.first as Map)['notes'] as List<dynamic>;

      expect(rolledBack['schemaVersion'], 1);
      expect(rolledBack['ticksPerQuarter'], legacyTicksPerQuarter);
      expect((measures.first as Map)['ticksPerQuarter'], legacyTicksPerQuarter);
      expect((notes[0] as Map)['startTick'], 2);
      expect((notes[0] as Map)['durationTicks'], 1);
      expect((notes[1] as Map)['startTick'], 0);
      expect((notes[1] as Map)['durationTicks'], 1);
      expect(notes[2], 'opaque-note');
      expect(measures[1], 'opaque-measure');
      expect(
        source['schemaVersion'],
        TunnerProjectMigrator.currentSchemaVersion,
      );
    });

    test('returns an independent copy for legacy rollback no-op', () {
      final source = <String, dynamic>{
        'schemaVersion': 1,
        'ticksPerQuarter': legacyTicksPerQuarter,
        'measures': <dynamic>[],
      };

      final rolledBack = TunnerProjectMigrator.rollbackScoreJsonMap(source);
      expect(rolledBack, source);
      expect(identical(rolledBack, source), isFalse);
    });
  });

  group('TunnerProjectMigrator package transitions', () {
    final now = DateTime.utc(2026, 12, 14);

    TunnerProjectPackageEntity package({
      required int schemaVersion,
      Map<String, dynamic>? scoreJson,
    }) {
      return TunnerProjectPackageEntity(
        manifest: TunnerProjectManifestEntity(
          id: 'qa-project',
          title: 'QA migration',
          schemaVersion: schemaVersion,
          createdAt: now,
          modifiedAt: now,
          bpm: 96,
          metadata: const {'owner': 'qa'},
        ),
        scoreJson: scoreJson,
      );
    }

    test('migrates package manifest and score metadata together', () {
      final result = const TunnerProjectMigrator().migrate(
        package(schemaVersion: 1, scoreJson: <String, dynamic>{'baseBpm': 96}),
      );

      expect(result.migrated, isTrue);
      expect(result.fromSchemaVersion, 1);
      expect(
        result.toSchemaVersion,
        TunnerProjectMigrator.currentSchemaVersion,
      );
      expect(
        result.package.manifest.schemaVersion,
        TunnerProjectMigrator.currentSchemaVersion,
      );
      expect(result.package.manifest.metadata['owner'], 'qa');
      expect(result.package.manifest.metadata['migratedFromSchemaVersion'], 1);
      expect(result.package.manifest.metadata['ppq'], ppq);
      expect(result.package.scoreJson!['ticksPerQuarter'], ppq);
    });

    test(
      'migrates packages without scores and leaves current packages alone',
      () {
        final migrator = const TunnerProjectMigrator();
        final migrated = migrator.migrate(package(schemaVersion: 1));
        expect(migrated.migrated, isTrue);
        expect(migrated.package.scoreJson, isNull);

        final current = package(
          schemaVersion: TunnerProjectMigrator.currentSchemaVersion,
        );
        final unchanged = migrator.migrate(current);
        expect(unchanged.migrated, isFalse);
        expect(identical(unchanged.package, current), isTrue);
        expect(
          unchanged.fromSchemaVersion,
          TunnerProjectMigrator.currentSchemaVersion,
        );
      },
    );

    test('rolls back metadata and leaves already legacy packages alone', () {
      final migrator = const TunnerProjectMigrator();
      final currentPackage = package(
        schemaVersion: 2,
        scoreJson: <String, dynamic>{
          'schemaVersion': 2,
          'measures': [
            <String, dynamic>{
              'notes': [
                <String, dynamic>{'startTick': 480, 'durationTicks': 240},
              ],
            },
          ],
        },
      );
      final current = currentPackage.copyWith(
        manifest: currentPackage.manifest.copyWith(
          metadata: const {
            'owner': 'qa',
            'migratedFromSchemaVersion': 1,
            'ppq': ppq,
          },
        ),
      );
      final rolledBack = migrator.rollback(current);

      expect(rolledBack.migrated, isTrue);
      expect(rolledBack.toSchemaVersion, 1);
      expect(rolledBack.package.manifest.schemaVersion, 1);
      expect(rolledBack.package.manifest.metadata, {'owner': 'qa'});
      final rolledBackNote =
          (((rolledBack.package.scoreJson!['measures'] as List).single
                          as Map)['notes']
                      as List)
                  .single
              as Map;
      expect(rolledBackNote['startTick'], 2);
      expect(rolledBackNote['durationTicks'], 1);

      final legacy = package(schemaVersion: 1);
      final unchanged = migrator.rollback(legacy);
      expect(unchanged.migrated, isFalse);
      expect(identical(unchanged.package, legacy), isTrue);
    });
  });
}
