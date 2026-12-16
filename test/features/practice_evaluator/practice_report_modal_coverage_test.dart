import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/practice_evaluator/domain/practice_report_entity.dart';
import 'package:tunner/features/practice_evaluator/presentation/practice_report_modal.dart';
import 'package:tunner/features/practice_recorder/domain/practice_recording_entity.dart';

PracticeReportEntity _report({
  required String title,
  required PerformanceGrade grade,
  PracticeRecordingEntity? recording,
}) => PracticeReportEntity(
  songTitle: title,
  instrumentName: 'Flauta',
  timestamp: DateTime(2026, 12, 15),
  totalNotes: 4,
  hitNotes: 3,
  pitchAccuracyPercentage: 85,
  averageCentsDeviation: 4,
  rhythmAccuracyPercentage: 92,
  averageTimingDeltaMs: -4,
  sustainAccuracyPercentage: 96,
  overallScore: 88,
  grade: grade,
  evaluations: const [],
  noteAccuracyMap: const {},
  criticalNotes: const [],
  masteredNotes: const [],
  recording: recording,
);

void main() {
  testWidgets(
    'updates report grades and renders mobile metrics with a recording',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      var retries = 0;
      final recording = PracticeRecordingEntity(
        id: 'take-coverage',
        filePath: '/tmp/take.wav',
        recordedAt: DateTime(2026, 12, 15, 10, 30),
        duration: const Duration(seconds: 65),
        songTitle: 'Escala móvil',
        bpm: 90,
      );

      Widget app(PracticeReportEntity report) => MaterialApp(
        home: Scaffold(
          body: PracticeReportModal(
            key: const ValueKey('practice-report'),
            report: report,
            palette: TunnerThemePalette.obsidianStudio,
            onRetry: () => retries++,
            onClose: () {},
          ),
        ),
      );

      await tester.pumpWidget(
        app(_report(title: 'Primera sesión', grade: PerformanceGrade.s)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Primera sesión'), findsOneWidget);

      for (final grade in PerformanceGrade.values) {
        final title = 'Reporte ${grade.letter}';
        await tester.pumpWidget(
          app(
            _report(
              title: title,
              grade: grade,
              recording: recording,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text(grade.letter), findsOneWidget);
        expect(find.text('AFINACIÓN'), findsOneWidget);
        expect(find.text('TEMPO & ATAQUE'), findsOneWidget);
        expect(find.text('SOSTENIMIENTO'), findsOneWidget);
        expect(find.text('ACIERTOS'), findsOneWidget);
      }

      expect(find.text('Toma Grabada (01:05)'), findsOneWidget);
      expect(find.byKey(const Key('report_listen_take_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(retries, 0);
    },
  );
}
