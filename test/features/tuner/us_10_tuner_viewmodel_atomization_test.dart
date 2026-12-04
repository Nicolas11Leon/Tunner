import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/persistence/domain/app_user_settings_entity.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_session_ports.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _FakePitchDetector extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

void main() {
  const int maxLoc = 700;

  group('US-10 (#277): TunerViewModel Atomization <= 700 LOC', () {
    test(
      'tuner_viewmodel.dart and all controllers/ files are <= $maxLoc LOC',
      () {
        final vmFile = File(
          'lib/features/tuner/presentation/tuner_viewmodel.dart',
        );
        expect(vmFile.existsSync(), isTrue);
        final vmLoc = vmFile.readAsLinesSync().length;
        expect(
          vmLoc,
          lessThanOrEqualTo(maxLoc),
          reason: 'tuner_viewmodel.dart has $vmLoc LOC (limit: $maxLoc)',
        );

        final controllersDir = Directory(
          'lib/features/tuner/presentation/controllers',
        );
        expect(controllersDir.existsSync(), isTrue);

        final dartFiles =
            controllersDir
                .listSync(recursive: true)
                .whereType<File>()
                .where((f) => f.path.endsWith('.dart'))
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));

        expect(dartFiles.length, greaterThanOrEqualTo(6));

        final violations = <String>[];
        for (final file in dartFiles) {
          final loc = file.readAsLinesSync().length;
          if (loc > maxLoc) {
            violations.add('${file.path}: $loc LOC');
          }
        }

        expect(
          violations,
          isEmpty,
          reason:
              'Controllers exceeding $maxLoc LOC:\n${violations.join('\n')}',
        );
      },
    );

    test(
      'Zero part / part of directives and no controller imports tuner_viewmodel.dart',
      () {
        final partRegex = RegExp(r'^\s*(part|part of)\s+', multiLine: true);
        final vmFile = File(
          'lib/features/tuner/presentation/tuner_viewmodel.dart',
        );
        expect(partRegex.hasMatch(vmFile.readAsStringSync()), isFalse);

        final controllersDir = Directory(
          'lib/features/tuner/presentation/controllers',
        );
        for (final entity in controllersDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final content = entity.readAsStringSync();
          expect(
            partRegex.hasMatch(content),
            isFalse,
            reason: '${entity.path} contains part/part of directive',
          );
          expect(
            content.contains('tuner_viewmodel.dart'),
            isFalse,
            reason: '${entity.path} must not import tuner_viewmodel.dart',
          );
        }
      },
    );

    test(
      'TunerViewModel preserves public API and core delegated behaviors',
      () async {
        final vm = TunerViewModel(pitchService: _FakePitchDetector());

        expect(vm, isA<IGuidedLessonSessionPort>());
        expect(vm, isA<IChordAnalyzerSessionPort>());
        expect(vm, isA<IScoreEditorSessionPort>());
        expect(TunerViewModel.autoRecordRmsThreshold, 0.03);

        vm.setReferencePitch(442.0);
        expect(vm.referencePitch, 442.0);

        vm.setTemperament('werckmeister_iii');
        expect(vm.selectedTemperament.id, 'werckmeister_iii');

        vm.setInstrumentProfile(InstrumentProfileEntity.violin);
        expect(vm.activeInstrument.id, InstrumentProfileEntity.violin.id);

        vm.updateBpm(108);
        expect(vm.bpm, 108);

        vm.setDisplayMode(AppDisplayMode.essential);
        expect(vm.isEssentialMode, isTrue);

        vm.toggleChordRecognition();
        expect(vm.isChordRecognitionActive, isTrue);

        vm.insertOrUpdateScoreNote(
          measureIndex: 0,
          startTick: 0,
          durationTicks: 4,
          noteName: 'Sol4',
          playAudibleFeedback: false,
        );
        expect(vm.canUndoScoreEdit, isTrue);
        vm.undoScoreEdit();
        expect(vm.canRedoScoreEdit, isTrue);
        vm.redoScoreEdit();

        await vm.toggleRecording();
        await Future<void>.delayed(Duration.zero);
        expect(vm.isRecording, isTrue);
        expect(vm.telemetryListenable.value.isRecording, isTrue);

        vm.dispose();
      },
    );
  });
}
