import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Resultado inmutable de una migracion o rollback de [HierarchicalScore].
class ScoreMigrationResult {
  final HierarchicalScore score;
  final bool migrated;
  final int fromSchemaVersion;
  final int toSchemaVersion;
  final int scaleFactor;

  const ScoreMigrationResult({
    required this.score,
    required this.migrated,
    required this.fromSchemaVersion,
    required this.toSchemaVersion,
    required this.scaleFactor,
  });
}

/// Migrador puro de dominio para actualizar partituras [HierarchicalScore] desde
/// la rejilla legacy de semicorcheas (`schemaVersion = 1`, `ticksPerQuarter = 4`)
/// hacia la rejilla canonica `PPQ = 960` (`schemaVersion = 2`, `ticksPerQuarter = 960`),
/// asi como su rollback determinista.
///
/// Derivacion del factor de escala (ADR-0226):
/// En la rejilla legacy `1/16`, 1 negra equivale a `4` ticks (`16` ticks por redonda en `4/4`).
/// En la rejilla canonica `PPQ = 960`, 1 negra equivale a `960` ticks (`3840` ticks en `4/4`).
/// Por lo tanto:
/// $$\text{ticks}_{960} = \text{ticks}_{16} \times \frac{960}{4} = \text{ticks}_{16} \times 240$$
class HierarchicalScoreMigrator {
  static const int legacySchemaVersion = HierarchicalScore.legacySchemaVersion;
  static const int currentSchemaVersion =
      HierarchicalScore.currentSchemaVersion;

  /// Factor exacto para escalar ticks legacy (4 por negra) a PPQ 960 (960 por negra).
  static const int legacyToPpq960ScaleFactor = theory.legacyTickToPpq960Factor;

  const HierarchicalScoreMigrator();

  /// Migra un [HierarchicalScore] a `schemaVersion = 2` (`PPQ = 960`) de forma idempotente.
  HierarchicalScore migrateToPpq960(HierarchicalScore score) {
    return migrate(score).score;
  }

  /// Ejecuta la migracion retornando metadatos detallados de version y escala.
  ScoreMigrationResult migrate(HierarchicalScore score) {
    if (score.schemaVersion >= currentSchemaVersion &&
        score.ticksPerQuarter == theory.ppq) {
      return ScoreMigrationResult(
        score: score,
        migrated: false,
        fromSchemaVersion: score.schemaVersion,
        toSchemaVersion: score.schemaVersion,
        scaleFactor: 1,
      );
    }

    final sourceTpq = score.ticksPerQuarter > 0
        ? score.ticksPerQuarter
        : theory.legacyTicksPerQuarter;
    final scaleFactor = theory.ppq ~/ sourceTpq;

    final migratedMeasures = <MeasureEntity>[];
    final keyChanges = <theory.KeyChange>[];
    int absTick = 0;

    for (final measure in score.measures) {
      final measureScale = measure.ticksPerQuarter == theory.ppq
          ? 1
          : (theory.ppq ~/
                (measure.ticksPerQuarter > 0
                    ? measure.ticksPerQuarter
                    : sourceTpq));
      final scaledNotes = measure.notes
          .map(
            (n) => n.copyWith(
              startTick: n.startTick * measureScale,
              durationTicks: n.durationTicks * measureScale,
            ),
          )
          .toList();

      if (keyChanges.isEmpty ||
          keyChanges.last.fifths != measure.keySignatureFifths ||
          keyChanges.last.mode != measure.keyMode) {
        keyChanges.add(
          theory.KeyChange(
            tick: absTick,
            fifths: measure.keySignatureFifths.clamp(-7, 7),
            mode: measure.keyMode,
          ),
        );
      }

      migratedMeasures.add(
        measure.copyWith(notes: scaledNotes, ticksPerQuarter: theory.ppq),
      );
      absTick += measure.timeSignature.totalTicks960;
    }

    final safeBpm = score.baseBpm > 0 ? score.baseBpm.toDouble() : 120.0;
    final migratedScore = score.copyWith(
      schemaVersion: currentSchemaVersion,
      ticksPerQuarter: theory.ppq,
      measures: migratedMeasures,
      tempoMap: score.tempoMap ?? theory.TempoMap.constant(safeBpm),
      keyMap: score.keyMap ?? theory.KeyMap.fromChanges(keyChanges),
    );

    return ScoreMigrationResult(
      score: migratedScore,
      migrated: true,
      fromSchemaVersion: score.schemaVersion,
      toSchemaVersion: currentSchemaVersion,
      scaleFactor: scaleFactor,
    );
  }

  /// Revierte una partitura PPQ 960 (`schemaVersion = 2`) a la rejilla legacy `1/16` (`schemaVersion = 1`).
  HierarchicalScore rollbackToLegacy16(HierarchicalScore score) {
    if (score.schemaVersion <= legacySchemaVersion &&
        score.ticksPerQuarter == theory.legacyTicksPerQuarter) {
      return score;
    }

    final factor = score.ticksPerQuarter == theory.ppq
        ? legacyToPpq960ScaleFactor
        : (score.ticksPerQuarter ~/ theory.legacyTicksPerQuarter);
    final safeFactor = factor > 0 ? factor : legacyToPpq960ScaleFactor;

    final rolledBackMeasures = score.measures.map((measure) {
      final scaledNotes = measure.notes
          .map(
            (n) => n.copyWith(
              startTick: n.startTick ~/ safeFactor,
              durationTicks: (n.durationTicks / safeFactor).round().clamp(
                1,
                1 << 20,
              ),
            ),
          )
          .toList();
      return measure.copyWith(
        notes: scaledNotes,
        ticksPerQuarter: theory.legacyTicksPerQuarter,
      );
    }).toList();

    return score.copyWith(
      schemaVersion: legacySchemaVersion,
      ticksPerQuarter: theory.legacyTicksPerQuarter,
      measures: rolledBackMeasures,
    );
  }

  /// Migra un mapa serializado de [HierarchicalScore] si corresponde a v1.
  Map<String, dynamic> migrateScoreMap(Map<String, dynamic> scoreMap) {
    final parsed = HierarchicalScore.fromMap(scoreMap);
    return migrateToPpq960(parsed).toMap();
  }

  /// Revierte un mapa serializado de [HierarchicalScore] v2 a v1.
  Map<String, dynamic> rollbackScoreMap(Map<String, dynamic> scoreMap) {
    final parsed = HierarchicalScore.fromMap(scoreMap);
    return rollbackToLegacy16(parsed).toMap();
  }
}
