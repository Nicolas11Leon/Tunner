import 'dart:math' as math;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Canonical musical articulations affecting gate duration, velocity, and ornament oscillation.
enum ScoreArticulation {
  none,
  staccato,
  staccatissimo,
  tenuto,
  legato,
  accent,
  marcato,
  fermata,
  trill;

  static ScoreArticulation parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return ScoreArticulation.none;
    return switch (raw.trim().toLowerCase()) {
      'staccato' => ScoreArticulation.staccato,
      'staccatissimo' => ScoreArticulation.staccatissimo,
      'tenuto' => ScoreArticulation.tenuto,
      'legato' || 'slur' => ScoreArticulation.legato,
      'accent' => ScoreArticulation.accent,
      'marcato' => ScoreArticulation.marcato,
      'fermata' => ScoreArticulation.fermata,
      'trill' || 'trino' => ScoreArticulation.trill,
      _ => ScoreArticulation.none,
    };
  }
}

/// Playback envelope & ornament parameters computed for a single [HierarchicalNote].
class ArticulationPlaybackPlan {
  final ScoreArticulation articulation;
  final double gateRatio;
  final double durationMultiplier;
  final double velocityMultiplier;
  final bool isTrill;
  final int trillUpperSemitones;

  const ArticulationPlaybackPlan({
    required this.articulation,
    required this.gateRatio,
    required this.durationMultiplier,
    required this.velocityMultiplier,
    this.isTrill = false,
    this.trillUpperSemitones = 2,
  });

  /// Computes the effective sounding duration in ticks (at least 1 tick).
  int effectiveDurationTicks(int baseDurationTicks) {
    if (baseDurationTicks <= 0) return 0;
    final scaled = (baseDurationTicks * gateRatio * durationMultiplier).round();
    return math.max(1, scaled);
  }
}

/// Pure articulation & ornament playback engine for [ScorePlaybackCoordinator].
abstract final class ScoreArticulationEngine {
  static ArticulationPlaybackPlan planForNote(
    HierarchicalNote note, {
    int trillUpperSemitones = 2,
  }) {
    final art = ScoreArticulation.parse(note.articulation);
    return switch (art) {
      ScoreArticulation.staccato => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.staccato,
        gateRatio: 0.50,
        durationMultiplier: 1.0,
        velocityMultiplier: 1.05,
      ),
      ScoreArticulation.staccatissimo => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.staccatissimo,
        gateRatio: 0.30,
        durationMultiplier: 1.0,
        velocityMultiplier: 1.08,
      ),
      ScoreArticulation.tenuto => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.tenuto,
        gateRatio: 0.98,
        durationMultiplier: 1.0,
        velocityMultiplier: 1.02,
      ),
      ScoreArticulation.legato => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.legato,
        gateRatio: 1.00,
        durationMultiplier: 1.0,
        velocityMultiplier: 0.98,
      ),
      ScoreArticulation.accent => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.accent,
        gateRatio: 0.90,
        durationMultiplier: 1.0,
        velocityMultiplier: 1.18,
      ),
      ScoreArticulation.marcato => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.marcato,
        gateRatio: 0.80,
        durationMultiplier: 1.0,
        velocityMultiplier: 1.25,
      ),
      ScoreArticulation.fermata => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.fermata,
        gateRatio: 1.00,
        durationMultiplier: 2.0,
        velocityMultiplier: 1.00,
      ),
      ScoreArticulation.trill => ArticulationPlaybackPlan(
        articulation: ScoreArticulation.trill,
        gateRatio: 1.00,
        durationMultiplier: 1.0,
        velocityMultiplier: 1.02,
        isTrill: true,
        trillUpperSemitones: trillUpperSemitones,
      ),
      ScoreArticulation.none => const ArticulationPlaybackPlan(
        articulation: ScoreArticulation.none,
        gateRatio: 0.95,
        durationMultiplier: 1.0,
        velocityMultiplier: 1.0,
      ),
    };
  }

  /// Returns the MIDI pitch to sound at [elapsedTicks] within a trill note.
  static int trillPitchAtTick({
    required int baseMidi,
    required int elapsedTicks,
    int upperSemitones = 2,
    int ticksPerOscillation = 1,
  }) {
    final step = math.max(1, ticksPerOscillation);
    final phase = (elapsedTicks ~/ step) % 2;
    return phase == 0 ? baseMidi : (baseMidi + upperSemitones).clamp(0, 127);
  }
}
