import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/pedagogy/domain/vocal_evaluation_result.dart';
import 'package:tunner/features/pedagogy_report/domain/pedagogical_report_models.dart';
import 'package:tunner/features/pedagogy_report/domain/pedagogical_session_aggregator.dart';
import 'package:tunner/features/practice_evaluator/domain/note_evaluation_entity.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_report_entity.dart';

NoteEvaluationEntity _evaluation({
  required bool accurate,
  required double cents,
  required int timingMs,
}) => NoteEvaluationEntity(
  expectedNote: HierarchicalNote(
    startTick: 0,
    durationTicks: 480,
    noteName: 'La4',
  ),
  soundingExpectedNoteName: 'La4',
  detectedNoteName: accurate ? 'La4' : 'Sol4',
  detectedFrequency: accurate ? 440 : 392,
  centsDeviation: cents,
  timingCategory: timingMs < 0
      ? NoteTimingCategory.early
      : NoteTimingCategory.onTime,
  timingDeltaMs: timingMs,
  sustainRatioPercentage: 90,
  isPitchAccurate: accurate,
  pitchScore: accurate ? 100 : 30,
  rhythmScore: 80,
  sustainScore: 90,
  overallScore: accurate ? 90 : 45,
);

PracticeReportEntity _report({
  required RhythmTendency tendency,
  List<String> criticalNotes = const [],
  List<NoteEvaluationEntity> evaluations = const [],
  double averageTimingDeltaMs = 0,
  double averageCentsDeviation = 0,
}) => PracticeReportEntity(
  songTitle: 'Estudio de prueba',
  timestamp: DateTime.utc(2026, 12, 14),
  totalNotes: 8,
  hitNotes: 6,
  pitchAccuracyPercentage: 75,
  averageCentsDeviation: averageCentsDeviation,
  rhythmAccuracyPercentage: 80,
  averageTimingDeltaMs: averageTimingDeltaMs,
  rhythmTendency: tendency,
  overallScore: 78,
  grade: PerformanceGrade.b,
  evaluations: evaluations,
  noteAccuracyMap: const {'La4': 75},
  criticalNotes: criticalNotes,
  masteredNotes: const ['Mi4'],
);

void main() {
  group('PedagogicalSessionAggregator', () {
    test('builds a neutral session when the aggregate has no samples', () {
      final data = PedagogicalSessionAggregator().buildSessionData(
        sessionTitle: 'Sesión vacía',
        sessionDate: DateTime.utc(2026, 12, 14),
      );

      expect(data.sessionTitle, 'Sesión vacía');
      expect(data.totalEvaluatedNotes, 0);
      expect(data.tuningAccuracyPercentage, 0);
      expect(data.duration, Duration.zero);
      expect(data.masteryLevel, 'Iniciacion');
      expect(data.recommendations, hasLength(1));
    });

    test('uses finite cents samples, telemetry, and derived duration', () {
      final aggregator = PedagogicalSessionAggregator()
        ..addCentsSample(0, -8)
        ..addCentsSample(1, 16)
        ..addCentsSample(double.nan, 2)
        ..addCentsSample(2, double.infinity)
        ..setSpectralTelemetry(
          spectralCentroidHz: 1200,
          thdPercentage: 3.5,
          harmonicRatios: const [1, 0.4, 0.2],
        )
        ..setSpectralTelemetry(
          spectralCentroidHz: double.nan,
          thdPercentage: double.infinity,
          harmonicRatios: const [],
        )
        ..setRhythmMeanBpm(96)
        ..setRhythmMeanBpm(double.nan)
        ..setRhythmMeanBpm(0);

      final data = aggregator.buildSessionData(
        sessionTitle: 'Cents',
        inTuneThresholdCents: 10,
      );
      expect(data.totalEvaluatedNotes, 2);
      expect(data.inTuneNotesCount, 1);
      expect(data.tuningAccuracyPercentage, 50);
      expect(data.averageCentsDeviation, 12);
      expect(data.centsStabilityDelta, 12);
      expect(data.duration, const Duration(seconds: 1));
      expect(data.spectralCentroidHz, 1200);
      expect(data.thdPercentage, 3.5);
      expect(data.harmonicRatios, [1, 0.4, 0.2]);
      expect(data.rhythmMeanBpm, 96);
      expect(data.recommendations.first, contains('dron'));
    });

    test('note evaluations take precedence and contribute rhythm jitter', () {
      final aggregator = PedagogicalSessionAggregator()
        ..addCentsSample(0, 1)
        ..addCentsSample(1, 2)
        ..addNoteEvaluation(
          _evaluation(accurate: true, cents: -4, timingMs: -10),
        )
        ..addNoteEvaluation(
          _evaluation(accurate: false, cents: 20, timingMs: 30),
        );

      final data = aggregator.buildSessionData(sessionTitle: 'Evaluaciones');
      expect(data.totalEvaluatedNotes, 2);
      expect(data.inTuneNotesCount, 1);
      expect(data.tuningAccuracyPercentage, 50);
      expect(data.averageCentsDeviation, 12);
      expect(data.rhythmJitterMs, 20);
      expect(data.timedPitchSamples, hasLength(2));
      expect(data.masteryLevel, 'Iniciacion');
    });

    test(
      'fromPracticeReport maps critical notes, tempo tendency and vocal cues',
      () {
        final vocal = VocalEvaluationResult(
          evaluationId: 'vocal-1',
          timestamp: DateTime.utc(2026, 12, 14),
          targetFrequencyHz: 440,
          measuredMeanFrequencyHz: 442,
          centsDeviation: 8,
          jitterPercent: 1.5,
          shimmerPercent: 0.8,
          vibratoRateHz: 5,
          vibratoDepthCents: 25,
          overallScore: 82,
          classificationLabel: 'Estable',
        );
        final report = _report(
          tendency: RhythmTendency.rushing,
          criticalNotes: const ['Fa4', 'Do5'],
          averageTimingDeltaMs: -22,
          averageCentsDeviation: 14,
        );
        final samples = [
          const TimedCentsSample(timeSec: 0, cents: 3),
          const TimedCentsSample(timeSec: 0.5, cents: -4),
        ];

        final data = PedagogicalSessionAggregator.fromPracticeReport(
          report,
          duration: const Duration(seconds: 12),
          spectralCentroidHz: 2200,
          thdPercentage: 2,
          rhythmMeanBpm: 108,
          timedPitchSamples: samples,
          vocalEvaluation: vocal,
          sessionTitle: 'Informe vocal',
        );

        expect(data.sessionTitle, 'Informe vocal');
        expect(data.sessionDate, report.timestamp);
        expect(data.duration, const Duration(seconds: 12));
        expect(data.totalEvaluatedNotes, 8);
        expect(data.inTuneNotesCount, 6);
        expect(data.rhythmJitterMs, 22);
        expect(data.timedPitchSamples, samples);
        expect(data.pedagogicalDiagnostic, contains('Apresurado'));
        expect(data.pedagogicalDiagnostic, contains('Fa4, Do5'));
        expect(data.pedagogicalDiagnostic, contains('Estabilidad vocal'));
        expect(data.recommendations, hasLength(4));
      },
    );

    test(
      'uses report samples and handles dragging, stable and note jitter branches',
      () {
        final dragging = PedagogicalSessionAggregator.fromPracticeReport(
          _report(
            tendency: RhythmTendency.dragging,
            criticalNotes: const ['Si3'],
            evaluations: [
              _evaluation(accurate: true, cents: 2, timingMs: -20),
              _evaluation(accurate: true, cents: 4, timingMs: 20),
            ],
            averageTimingDeltaMs: 6,
            averageCentsDeviation: 3,
          ),
        );
        expect(dragging.sessionTitle, 'Estudio de prueba');
        expect(dragging.timedPitchSamples, hasLength(2));
        expect(dragging.pedagogicalDiagnostic, contains('Retrasado'));
        expect(dragging.recommendations, hasLength(3));

        final stable = PedagogicalSessionAggregator.fromPracticeReport(
          _report(
            tendency: RhythmTendency.stable,
            averageTimingDeltaMs: -18,
            averageCentsDeviation: 1,
          ),
        );
        expect(stable.timedPitchSamples, hasLength(0));
        expect(stable.rhythmJitterMs, 18);
        expect(stable.recommendations, hasLength(1));
      },
    );

    test(
      'reset restores defaults and prevents callers mutating exposed lists',
      () {
        final aggregator = PedagogicalSessionAggregator()
          ..addCentsSample(1, 2)
          ..addNoteEvaluation(
            _evaluation(accurate: true, cents: 2, timingMs: 0),
          )
          ..setSpectralTelemetry(
            spectralCentroidHz: 900,
            harmonicRatios: [1, 0.5],
          )
          ..setRhythmMeanBpm(100);

        expect(() => aggregator.centsSamples.clear(), throwsUnsupportedError);
        expect(
          () => aggregator.noteEvaluations.clear(),
          throwsUnsupportedError,
        );
        aggregator.reset();
        final data = aggregator.buildSessionData(sessionTitle: 'Reset');
        expect(data.totalEvaluatedNotes, 0);
        expect(data.spectralCentroidHz, isNull);
        expect(data.thdPercentage, isNull);
        expect(data.rhythmMeanBpm, isNull);
        expect(data.rhythmJitterMs, isNull);
        expect(data.hasTempoTelemetry, isFalse);
        expect(data.hasSpectralTelemetry, isFalse);
        expect(data.harmonicRatios, isEmpty);
      },
    );

    test(
      'distinguishes absent telemetry from real measured 120 BPM and preserves spectral values',
      () {
        final empty = PedagogicalSessionAggregator().buildSessionData(
          sessionTitle: 'Sin telemetria',
        );
        expect(empty.hasTempoTelemetry, isFalse);
        expect(empty.hasSpectralTelemetry, isFalse);
        expect(empty.rhythmMeanBpm, isNull);
        expect(empty.spectralCentroidHz, isNull);
        expect(empty.thdPercentage, isNull);
        expect(empty.harmonicRatios, isEmpty);

        final measured120 = PedagogicalSessionAggregator()
          ..setRhythmMeanBpm(120.0)
          ..setSpectralTelemetry(
            spectralCentroidHz: 950.0,
            thdPercentage: 4.2,
            harmonicRatios: const [1.0, 0.5, 0.25],
          );
        final data = measured120.buildSessionData(sessionTitle: 'Real 120 BPM');
        expect(data.hasTempoTelemetry, isTrue);
        expect(data.rhythmMeanBpm, 120.0);
        expect(data.hasSpectralTelemetry, isTrue);
        expect(data.spectralCentroidHz, 950.0);
        expect(data.thdPercentage, 4.2);
        expect(data.harmonicRatios, const [1.0, 0.5, 0.25]);
      },
    );

    test(
      'PedagogicalSessionData.fromJson marks empty report without level/date as missing data (TF-IN01)',
      () {
        final parsed = PedagogicalSessionData.fromJson({
          'sessionTitle': 'Vacia',
          'totalEvaluatedNotes': 0,
        });

        expect(parsed.masteryLevel, 'Sin datos');
        expect(parsed.sessionDate.millisecondsSinceEpoch, 0);
      },
    );
  });
}
