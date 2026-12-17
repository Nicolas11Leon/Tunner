import 'package:tunner/core/music_domain/song_package_entity.dart';

import '../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../metronome/domain/tap_tempo_result.dart';
import '../../pedagogy_report/domain/pedagogical_report_models.dart';
import '../../practice_evaluator/domain/note_evaluation_entity.dart';
import '../../practice_evaluator/domain/practice_report_entity.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';

PedagogicalSessionData buildScoreEditorPedagogicalSessionData({
  required SongPackage activePackage,
  required List<PracticeReportEntity> sessionHistory,
  required MultiTrackSessionEntity multiTrackSession,
  required double cents,
  required int bpm,
  required TapTempoResult? lastTapTempoResult,
  TimbreAnalysisResult? timbreAnalysis,
  List<NoteEvaluationEntity> activeEvaluations = const [],
}) {
  final lastReport = sessionHistory.isNotEmpty ? sessionHistory.last : null;
  final lastTake = multiTrackSession.takes.isNotEmpty
      ? multiTrackSession.takes.last
      : null;

  final title = lastReport?.songTitle ?? activePackage.title;
  final int notes;
  final int inTune;
  final double accuracy;
  final double avgCents;

  if (lastReport != null) {
    notes = lastReport.totalNotes;
    inTune = lastReport.hitNotes;
    accuracy = lastReport.pitchAccuracyPercentage;
    avgCents = lastReport.averageCentsDeviation;
  } else if (activeEvaluations.isNotEmpty) {
    notes = activeEvaluations.length;
    inTune = activeEvaluations.where((e) => e.isPitchAccurate).length;
    accuracy = notes > 0 ? (inTune / notes) * 100.0 : 0.0;
    final sumCents = activeEvaluations.fold<double>(
      0.0,
      (acc, e) => acc + e.centsDeviation.abs(),
    );
    avgCents = notes > 0 ? sumCents / notes : 0.0;
  } else {
    notes = 0;
    inTune = 0;
    accuracy = 0.0;
    avgCents = cents.abs() < 50 ? cents : 0.0;
  }

  final List<TimedCentsSample> samples;
  if (lastTake != null && lastTake.pitchTrack.isNotEmpty) {
    samples = lastTake.pitchTrack
        .map(
          (s) => TimedCentsSample(
            timeSec: s.timeMs / 1000.0,
            cents: s.centsDeviation,
          ),
        )
        .toList(growable: false);
  } else {
    samples = const <TimedCentsSample>[];
  }

  final double jitter =
      lastTapTempoResult != null && lastTapTempoResult.jitterMs > 0
      ? lastTapTempoResult.jitterMs
      : 0.0;

  final double stabilityDelta;
  if (samples.length >= 2) {
    final mean =
        samples.fold<double>(0.0, (a, b) => a + b.cents) / samples.length;
    double variance = 0.0;
    for (final s in samples) {
      final d = s.cents - mean;
      variance += d * d;
    }
    stabilityDelta = variance > 0 ? (variance / samples.length) : 0.0;
  } else {
    stabilityDelta = 0.0;
  }

  final double centroidHz = timbreAnalysis?.spectralCentroidHz ?? 0.0;
  final double thdPct = timbreAnalysis?.totalHarmonicDistortionPercent ?? 0.0;
  final List<double> harmonicRatios =
      timbreAnalysis != null && timbreAnalysis.harmonics.isNotEmpty
      ? timbreAnalysis.harmonics
            .map((h) => h.relativeAmplitude)
            .toList(growable: false)
      : const <double>[];

  final String level;
  if (notes == 0) {
    level = 'Sin sesiones registradas';
  } else if (accuracy >= 90 && jitter <= 12) {
    level = 'Virtuoso / Conservatorio';
  } else if (accuracy >= 80) {
    level = 'Avanzado';
  } else if (accuracy >= 65) {
    level = 'Intermedio';
  } else {
    level = 'Iniciacion';
  }

  final rhythmAccuracy = lastReport?.rhythmAccuracyPercentage;
  final dynamicRecommendations = _buildDynamicRecommendations(
    notesCount: notes,
    pitchAccuracy: accuracy,
    rhythmAccuracy: rhythmAccuracy,
    centsError: avgCents,
    rhythmJitterMs: jitter,
  );

  final bool hasTempo =
      (lastTapTempoResult != null && lastTapTempoResult.bpm > 0) || notes > 0;
  final double? resolvedBpm =
      lastTapTempoResult != null && lastTapTempoResult.bpm > 0
      ? lastTapTempoResult.bpm.toDouble()
      : (notes > 0 ? bpm.toDouble() : null);
  final double? resolvedJitter =
      lastTapTempoResult != null && lastTapTempoResult.jitterMs > 0
      ? lastTapTempoResult.jitterMs
      : null;
  final bool hasSpectral =
      timbreAnalysis != null && timbreAnalysis.harmonics.isNotEmpty;

  return PedagogicalSessionData(
    sessionTitle: title,
    sessionDate: lastReport?.timestamp ?? DateTime.now(),
    duration: lastTake?.duration ?? Duration.zero,
    totalEvaluatedNotes: notes,
    inTuneNotesCount: inTune,
    tuningAccuracyPercentage: accuracy,
    averageCentsDeviation: avgCents,
    centsStabilityDelta: stabilityDelta,
    spectralCentroidHz: centroidHz,
    thdPercentage: thdPct,
    harmonicRatios: harmonicRatios,
    rhythmMeanBpm: resolvedBpm,
    rhythmJitterMs: resolvedJitter,
    hasTempoTelemetry: hasTempo,
    hasSpectralTelemetry: hasSpectral,
    timedPitchSamples: samples,
    masteryLevel: level,
    pedagogicalDiagnostic: notes == 0
        ? 'Aun no se han evaluado notas en esta sesion. Inicia una practica guiada para medir afinacion y pulso.'
        : 'Precision medida: ${accuracy.toStringAsFixed(1)}% sobre $notes notas evaluadas (desviacion media ${avgCents.toStringAsFixed(1)} cents).',
    recommendations: dynamicRecommendations,
  );
}

List<String> _buildDynamicRecommendations({
  required int notesCount,
  required double pitchAccuracy,
  required double? rhythmAccuracy,
  required double centsError,
  required double rhythmJitterMs,
}) {
  if (notesCount == 0) {
    return const [
      'Activa el modo practica sobre una partitura o ejercicio para registrar metricas reales.',
    ];
  }

  final recs = <String>[];

  if (pitchAccuracy < 70.0) {
    recs.add(
      'Afinacion por debajo del 70% (${pitchAccuracy.toStringAsFixed(1)}%): practicar notas largas lentas con Dron Armonico y Smart Wait.',
    );
  } else if (pitchAccuracy < 90.0) {
    recs.add(
      'Precision tonal intermedia (${pitchAccuracy.toStringAsFixed(1)}%): aislar pasajes con intervalos amplios para estabilizar la embocadura.',
    );
  } else {
    recs.add(
      'Excelente precision tonal (${pitchAccuracy.toStringAsFixed(1)}%): consolidar memoria muscular incrementando gradualmente el tempo.',
    );
  }

  if (centsError > 10.0) {
    recs.add(
      'Tendencia aguda (+${centsError.toStringAsFixed(1)} cents): relajar la tension laringea o presion de embocadura para bajar el centro tonal.',
    );
  } else if (centsError < -10.0) {
    recs.add(
      'Tendencia grave (${centsError.toStringAsFixed(1)} cents): incrementar el soporte costodiafragmatico y la velocidad del flujo aereo.',
    );
  } else {
    recs.add(
      'Centro tonal equilibrado (${centsError.toStringAsFixed(1)} cents): mantener consistencia de afinacion en cambios de dinamica.',
    );
  }

  if ((rhythmAccuracy != null && rhythmAccuracy < 75.0) ||
      rhythmJitterMs > 20.0) {
    recs.add(
      'Pulso ritmico inestable (${rhythmJitterMs.toStringAsFixed(1)} ms jitter): trabajar subdivisiones con metronomo a menor BPM.',
    );
  } else if ((rhythmAccuracy != null && rhythmAccuracy < 90.0) ||
      rhythmJitterMs > 12.0) {
    recs.add(
      'Regularidad de pulso mejorable (${rhythmJitterMs.toStringAsFixed(1)} ms jitter): practicar acentos alternos y ataques sincronizados.',
    );
  } else {
    recs.add(
      'Pulso solido (${rhythmJitterMs.toStringAsFixed(1)} ms jitter): sostener precision ritmica en articulaciones complejas.',
    );
  }

  return List<String>.unmodifiable(recs);
}
