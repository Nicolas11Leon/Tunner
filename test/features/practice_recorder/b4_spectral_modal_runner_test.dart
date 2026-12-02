import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/concurrency/domain/i_heavy_compute_runner.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/practice_recorder/domain/multitrack_session_entity.dart';
import 'package:tunner/features/practice_recorder/presentation/spectral_comparator_modal.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _FakeMetroService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

class _CountingRunner implements IHeavyComputeRunner {
  int runCalls = 0;

  @override
  Future<R> run<R>(FutureOr<R> Function() job) async {
    runCalls++;
    return job();
  }
}

PracticeTakeEntity _take(String id, double cents) => PracticeTakeEntity(
  id: id,
  name: id,
  timestamp: DateTime.utc(2026, 11, 30),
  duration: const Duration(seconds: 4),
  filePath: '',
  pitchTrack: <TimedPitchSample>[
    TimedPitchSample(
      timeMs: 0,
      frequencyHz: 440.0,
      centsDeviation: cents,
      targetNoteName: 'A4',
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('B4: SpectralComparatorModal delega la comparacion en el '
      'IHeavyComputeRunner del ViewModel (sin Isolate en presentacion)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final runner = _CountingRunner();
    final vm = TunerViewModel(
      pitchService: _FakePitchService(),
      metronomeService: _FakeMetroService(),
      heavyComputeRunner: runner,
    );
    addTearDown(vm.dispose);
    vm.addPracticeTake(_take('take_alpha', 4.0));
    vm.addPracticeTake(_take('take_beta', 1.0));
    vm.selectComparisonTakes(takeAId: 'take_alpha', takeBId: 'take_beta');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SpectralComparatorModal(viewModel: vm)),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(runner.runCalls, 1);
    expect(find.text('COMPARADOR ESPECTRAL DE TOMAS'), findsOneWidget);
  });
}
