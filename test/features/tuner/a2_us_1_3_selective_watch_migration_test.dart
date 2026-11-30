import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tunner/features/tuner/presentation/concert_pitch_selector_modal.dart';
import 'package:tunner/features/tuner/presentation/temperament_selector_modal.dart';
import 'package:tunner/features/pedagogy_profiles/presentation/learner_profile_selector_modal.dart';
import 'package:tunner/features/drone/presentation/harmonic_drone_modal.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

void main() {
  group('A2-US-1.3 Selective Watch Migration & Rebuild Tests', () {
    test(
      'Static analysis: verify none of the 11 migrated files contain context.watch<TunerViewModel>()',
      () {
        const filesToCheck = [
          'lib/features/drone/presentation/harmonic_drone_modal.dart',
          'lib/features/score_editor/presentation/score_editor_modal.dart',
          'lib/features/vocal_autotune/presentation/vocal_autotune_modal.dart',
          'lib/features/guided_lessons/presentation/guided_lessons_modal.dart',
          'lib/features/tuner/presentation/temperament_selector_modal.dart',
          'lib/features/tuner/presentation/concert_pitch_selector_modal.dart',
          'lib/features/pedagogy_profiles/presentation/learner_profile_selector_modal.dart',
          'lib/features/practice_recorder/presentation/practice_recording_player_modal.dart',
          'lib/features/practice_recorder/presentation/practice_recorder_dock.dart',
          'lib/features/navigation/presentation/home_dashboard_screen.dart',
          'lib/features/tuner/presentation/tuner_screen.dart',
        ];

        for (final path in filesToCheck) {
          final file = File(path);
          expect(file.existsSync(), isTrue, reason: 'File $path must exist');
          final content = file.readAsStringSync();
          expect(
            content.contains('context.watch<TunerViewModel>()'),
            isFalse,
            reason:
                'File $path must not contain context.watch<TunerViewModel>()',
          );
          expect(
            content.contains('Provider.of<TunerViewModel>(context)') &&
                !content.contains('listen: false'),
            isFalse,
            reason:
                'File $path must not contain unselective Provider.of<TunerViewModel>',
          );
        }
      },
    );

    testWidgets(
      'ConcertPitchSelectorModal renders successfully with selective watch',
      (tester) async {
        final vm = TunerViewModel();

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider<TunerViewModel>.value(
              value: vm,
              child: const Scaffold(body: ConcertPitchSelectorModal()),
            ),
          ),
        );

        await tester.pump();
        expect(find.byType(ConcertPitchSelectorModal), findsOneWidget);
        expect(find.text('Calibración de Concierto A4'), findsOneWidget);
        vm.dispose();
      },
    );

    testWidgets(
      'TemperamentSelectorModal renders successfully with selective watch',
      (tester) async {
        final vm = TunerViewModel();

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider<TunerViewModel>.value(
              value: vm,
              child: const Scaffold(body: TemperamentSelectorModal()),
            ),
          ),
        );

        await tester.pump();
        expect(find.byType(TemperamentSelectorModal), findsOneWidget);
        vm.dispose();
      },
    );

    testWidgets(
      'LearnerProfileSelectorModal renders successfully with selective watch',
      (tester) async {
        final vm = TunerViewModel();

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider<TunerViewModel>.value(
              value: vm,
              child: const Scaffold(body: LearnerProfileSelectorModal()),
            ),
          ),
        );

        await tester.pump();
        expect(find.byType(LearnerProfileSelectorModal), findsOneWidget);
        vm.dispose();
      },
    );

    testWidgets(
      'HarmonicDroneModal renders successfully with selective watch',
      (tester) async {
        final vm = TunerViewModel();

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider<TunerViewModel>.value(
              value: vm,
              child: const Scaffold(body: HarmonicDroneModal()),
            ),
          ),
        );

        await tester.pump();
        expect(find.byType(HarmonicDroneModal), findsOneWidget);
        expect(find.text('Estudio de Dron Armónico'), findsOneWidget);
        vm.dispose();
      },
    );
  });
}
