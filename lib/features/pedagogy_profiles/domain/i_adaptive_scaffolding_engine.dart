import 'learner_profile_entity.dart';

/// Resultado de una evaluación pedagógica adaptativa instantánea.
class PedagogicalDiagnosticResult {
  final bool isInTune;
  final double effectiveToleranceCents;
  final String primaryFeedback;
  final String? biomechanicalCue;
  final String motivationalCue;
  final int? suggestedBpmAdjustment;
  final int scaffoldingLevel;

  const PedagogicalDiagnosticResult({
    required this.isInTune,
    required this.effectiveToleranceCents,
    required this.primaryFeedback,
    this.biomechanicalCue,
    required this.motivationalCue,
    this.suggestedBpmAdjustment,
    required this.scaffoldingLevel,
  });
}

/// Contrato de dominio puro para el motor de andamiaje adaptativo y
/// diagnóstico pedagógico instantáneo.
abstract class IAdaptiveScaffoldingEngine {
  double computeEffectiveTolerance({
    required LearnerProfileEntity profile,
    int consecutiveSuccesses = 0,
  });

  bool isNoteInTune({
    required double centsDeviation,
    required LearnerProfileEntity profile,
    int consecutiveSuccesses = 0,
  });

  PedagogicalDiagnosticResult evaluateNote({
    required double centsDeviation,
    required LearnerProfileEntity profile,
    int consecutiveSuccesses = 0,
    int consecutiveErrors = 0,
    bool isSharp = false,
  });
}
