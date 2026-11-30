import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunner/features/chord_analyzer/domain/chord_entity.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_pitch_entity.dart';
import 'package:tunner/features/instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/acoustic_telemetry_bus.dart';
import 'package:tunner/features/tuner/presentation/tuner_acoustic_telemetry.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _FakePitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

class _FakeMetronomeService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

List<double> _generateSineWindow({
  required double frequencyHz,
  int length = 512,
  double amplitude = 0.4,
  double sampleRate = 44100.0,
}) {
  return Float64List.fromList(
    List<double>.generate(
      length,
      (int i) =>
          amplitude * math.sin(2.0 * math.pi * frequencyHz * i / sampleRate),
    ),
  );
}

void main() {
  group('A2-US-1.1 AcousticTelemetryBus & Zero-Notify Audio Callbacks', () {
    testWidgets(
      '43 audio hops over 1 simulated second cause 0 rebuilds on context.watch<TunerViewModel>() while coalescing channel updates per vsync',
      (WidgetTester tester) async {
        final _FakePitchService pitchService = _FakePitchService();
        final TunerViewModel viewModel = TunerViewModel(
          pitchService: pitchService,
          metronomeService: _FakeMetronomeService(),
        );
        addTearDown(viewModel.dispose);

        await viewModel.toggleRecording();
        viewModel.setChordRecognitionActive(true);

        int vmWatchBuildCount = 0;
        int snapshotBuildCount = 0;
        int pitchBuildCount = 0;
        int rmsBuildCount = 0;
        int clarityBuildCount = 0;
        int chordBuildCount = 0;
        int spectrumBuildCount = 0;

        int snapshotListenerCalls = 0;
        void snapshotListener() {
          snapshotListenerCalls++;
        }

        viewModel.telemetryListenable.addListener(snapshotListener);
        addTearDown(
          () => viewModel.telemetryListenable.removeListener(snapshotListener),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: <Widget>[
                    Builder(
                      builder: (BuildContext context) {
                        final TunerViewModel watched = context
                            .watch<TunerViewModel>();
                        vmWatchBuildCount++;
                        return Text('watch:${watched.bpm}');
                      },
                    ),
                    ValueListenableBuilder<TunerAcousticTelemetry>(
                      valueListenable: viewModel.telemetryListenable,
                      builder:
                          (
                            BuildContext context,
                            TunerAcousticTelemetry telemetry,
                            _,
                          ) {
                            snapshotBuildCount++;
                            return Text(
                              'snap:${telemetry.noteName}:${telemetry.frequency.toStringAsFixed(1)}',
                            );
                          },
                    ),
                    ValueListenableBuilder<AcousticPitchTelemetry>(
                      valueListenable: viewModel.telemetryBus.pitch,
                      builder:
                          (
                            BuildContext context,
                            AcousticPitchTelemetry pitch,
                            _,
                          ) {
                            pitchBuildCount++;
                            return Text('pitch:${pitch.noteName}');
                          },
                    ),
                    ValueListenableBuilder<double>(
                      valueListenable: viewModel.telemetryBus.rms,
                      builder: (BuildContext context, double rms, _) {
                        rmsBuildCount++;
                        return Text('rms:${rms.toStringAsFixed(3)}');
                      },
                    ),
                    ValueListenableBuilder<double>(
                      valueListenable: viewModel.telemetryBus.clarity,
                      builder: (BuildContext context, double clarity, _) {
                        clarityBuildCount++;
                        return Text('clarity:${clarity.toStringAsFixed(2)}');
                      },
                    ),
                    ValueListenableBuilder<AcousticChordTelemetry>(
                      valueListenable: viewModel.telemetryBus.chord,
                      builder:
                          (
                            BuildContext context,
                            AcousticChordTelemetry chord,
                            _,
                          ) {
                            chordBuildCount++;
                            return Text('chord:${chord.chord.symbol}');
                          },
                    ),
                    ValueListenableBuilder<AcousticSpectrumTelemetry>(
                      valueListenable: viewModel.telemetryBus.spectrum,
                      builder:
                          (
                            BuildContext context,
                            AcousticSpectrumTelemetry spectrum,
                            _,
                          ) {
                            spectrumBuildCount++;
                            return Text(
                              'spectrum:${spectrum.audioSamples.length}',
                            );
                          },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(vmWatchBuildCount, equals(1));
        expect(snapshotBuildCount, equals(1));

        final int baselineSnapshotListenerCalls = snapshotListenerCalls;
        final int baselineSnapshotBuilds = snapshotBuildCount;

        // Inject 43 synthetic audio hops across ~1 simulated second (43 * 23ms = 989ms).
        for (int hop = 0; hop < 43; hop++) {
          final double freq = 440.0 + (hop % 5) * 0.5;
          final double rms = 0.05 + (hop % 7) * 0.01;
          final double clarity = 0.85 + (hop % 4) * 0.02;
          final List<double> window = _generateSineWindow(
            frequencyHz: freq,
            amplitude: rms,
          );

          pitchService.onRmsLevelChanged?.call(rms);
          pitchService.onClarityDetected?.call(clarity);
          pitchService.onAudioWindowCaptured?.call(window);
          pitchService.onPitchDetected?.call(freq);

          // Synchronous getters remain immediately coherent for unit callers.
          expect(viewModel.frequency, equals(freq));
          expect(viewModel.currentMicRmsLevel, equals(rms));
          expect(viewModel.lastClarity, equals(clarity));
          expect(viewModel.noteName, equals('La4'));

          await tester.pump(const Duration(milliseconds: 23));
        }

        // Zero rebuilds on context.watch<TunerViewModel>() during all 43 audio hops.
        expect(vmWatchBuildCount, equals(1));

        // Coalesced: at most 1 snapshot publication per hop/frame (never 4x per hop).
        final int emittedSnapshots =
            snapshotListenerCalls - baselineSnapshotListenerCalls;
        expect(emittedSnapshots, greaterThan(0));
        expect(emittedSnapshots, lessThanOrEqualTo(43));
        expect(
          snapshotBuildCount - baselineSnapshotBuilds,
          equals(emittedSnapshots),
        );

        // Each channel ValueListenable received updates.
        expect(pitchBuildCount, greaterThan(1));
        expect(rmsBuildCount, greaterThan(1));
        expect(clarityBuildCount, greaterThan(1));
        expect(chordBuildCount, greaterThanOrEqualTo(1));
        expect(spectrumBuildCount, greaterThan(1));

        // Verify multiple bursts inside a SINGLE frame coalesce to <= 1 snapshot publish.
        final int beforeBurstListeners = snapshotListenerCalls;
        for (int i = 0; i < 6; i++) {
          pitchService.onRmsLevelChanged?.call(0.11 + i * 0.01);
          pitchService.onClarityDetected?.call(0.90 + i * 0.01);
          pitchService.onAudioWindowCaptured?.call(
            _generateSineWindow(frequencyHz: 523.25 + i),
          );
          pitchService.onPitchDetected?.call(523.25 + i);
        }
        await tester.pump();
        expect(snapshotListenerCalls - beforeBurstListeners, equals(1));

        // Let the 350ms silence timer expire and verify it also causes 0 VM rebuilds.
        await tester.pump(const Duration(milliseconds: 360));
        expect(vmWatchBuildCount, equals(1));
        expect(viewModel.frequency, equals(0.0));
        expect(viewModel.noteName, equals('--'));
        expect(viewModel.telemetryListenable.value.frequency, equals(0.0));
      },
    );

    testWidgets(
      'Discrete user state changes still notify TunerViewModel listeners while bus ingests remain silent to ChangeNotifier',
      (WidgetTester tester) async {
        final _FakePitchService pitchService = _FakePitchService();
        final TunerViewModel viewModel = TunerViewModel(
          pitchService: pitchService,
          metronomeService: _FakeMetronomeService(),
        );
        addTearDown(viewModel.dispose);

        int vmWatchBuildCount = 0;
        await tester.pumpWidget(
          ChangeNotifierProvider<TunerViewModel>.value(
            value: viewModel,
            child: MaterialApp(
              home: Builder(
                builder: (BuildContext context) {
                  final TunerViewModel watched = context
                      .watch<TunerViewModel>();
                  vmWatchBuildCount++;
                  return Text(
                    '${watched.bpm}:${watched.referencePitch}:${watched.activeInstrument.id}',
                  );
                },
              ),
            ),
          ),
        );
        expect(vmWatchBuildCount, equals(1));

        // Bus ingest methods must not trigger notifyListeners().
        viewModel.ingestBusAudioPcm(
          _generateSineWindow(frequencyHz: 440.0, length: 256),
        );
        viewModel.ingestBusPitchFrame(
          frequencyHz: 440.0,
          noteName: 'La4',
          centsOffset: 0.0,
          clarity: 0.96,
        );
        await tester.pump();
        expect(vmWatchBuildCount, equals(1));
        expect(viewModel.telemetryListenable.value.frequency, equals(440.0));

        // Discrete user actions MUST still notify ChangeNotifier consumers.
        await viewModel.toggleRecording();
        await tester.pump();
        expect(vmWatchBuildCount, equals(2));

        viewModel.updateBpm(108);
        await tester.pump();
        expect(vmWatchBuildCount, equals(3));

        viewModel.setReferencePitch(442.0);
        await tester.pump();
        expect(vmWatchBuildCount, equals(4));

        viewModel.setInstrumentProfile(InstrumentProfileEntity.violin);
        await tester.pump();
        expect(vmWatchBuildCount, equals(5));
      },
    );

    test(
      'TunerAcousticTelemetry implements deterministic structural == and hashCode',
      () {
        const TunerAcousticTelemetry a = TunerAcousticTelemetry(
          frequency: 440.0,
          cents: -1.5,
          noteName: 'La4',
          micRmsLevel: 0.25,
          isRecording: true,
        );
        const TunerAcousticTelemetry b = TunerAcousticTelemetry(
          frequency: 440.0,
          cents: -1.5,
          noteName: 'La4',
          micRmsLevel: 0.25,
          isRecording: true,
        );
        final TunerAcousticTelemetry diffFreq = a.copyWith(frequency: 442.0);
        final TunerAcousticTelemetry diffCents = a.copyWith(cents: 0.0);
        final TunerAcousticTelemetry diffNote = a.copyWith(noteName: 'Si4');
        final TunerAcousticTelemetry diffRms = a.copyWith(micRmsLevel: 0.5);
        final TunerAcousticTelemetry diffRec = a.copyWith(isRecording: false);

        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
        expect(a, isNot(equals(diffFreq)));
        expect(a, isNot(equals(diffCents)));
        expect(a, isNot(equals(diffNote)));
        expect(a, isNot(equals(diffRms)));
        expect(a, isNot(equals(diffRec)));

        const TunerAcousticTelemetry nanA = TunerAcousticTelemetry(
          frequency: double.nan,
          cents: double.nan,
          micRmsLevel: double.nan,
        );
        const TunerAcousticTelemetry nanB = TunerAcousticTelemetry(
          frequency: double.nan,
          cents: double.nan,
          micRmsLevel: double.nan,
        );
        expect(nanA, equals(nanB));
        expect(nanA.hashCode, equals(nanB.hashCode));
      },
    );

    test(
      'AcousticTelemetryBus coalesces staged updates per frame, deduplicates equal values, and cancels pending frame on dispose',
      () {
        final Map<int, FrameCallback> scheduledCallbacks =
            <int, FrameCallback>{};
        final List<int> cancelledIds = <int>[];
        int nextCallbackId = 1;

        final AcousticTelemetryBus bus = AcousticTelemetryBus(
          canScheduleVsyncFrame: () => true,
          scheduleFrameCallback: (FrameCallback callback) {
            final int id = nextCallbackId++;
            scheduledCallbacks[id] = callback;
            return id;
          },
          cancelFrameCallback: (int id) {
            cancelledIds.add(id);
            scheduledCallbacks.remove(id);
          },
        );

        int pitchNotifications = 0;
        int rmsNotifications = 0;
        int clarityNotifications = 0;
        int chordNotifications = 0;
        int spectrumNotifications = 0;
        int snapshotNotifications = 0;

        bus.pitch.addListener(() => pitchNotifications++);
        bus.rms.addListener(() => rmsNotifications++);
        bus.clarity.addListener(() => clarityNotifications++);
        bus.chord.addListener(() => chordNotifications++);
        bus.spectrum.addListener(() => spectrumNotifications++);
        bus.snapshot.addListener(() => snapshotNotifications++);

        // Stage multiple updates within a single frame -> only 1 callback scheduled.
        bus.publishPitch(
          const AcousticPitchTelemetry(
            frequency: 440.0,
            cents: 0.0,
            noteName: 'La4',
          ),
        );
        bus.publishPitch(
          const AcousticPitchTelemetry(
            frequency: 441.0,
            cents: 3.9,
            noteName: 'La4',
          ),
        );
        bus.publishRms(0.12);
        bus.publishRms(0.24);
        bus.publishClarity(0.88);
        bus.publishClarity(0.94);
        bus.publishChord(
          AcousticChordTelemetry(
            chord: const ChordEntity(
              rootNoteIndex: 0,
              quality: ChordQuality.major,
              confidence: 0.92,
              chromaVector: <double>[1, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0],
              notes: <String>['Do', 'Mi', 'Sol'],
            ),
            chromaVector: const <double>[1, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0],
            multiToneResult: PolyphonicMultiToneAnalysisResult.empty,
          ),
        );
        bus.publishSpectrum(
          const AcousticSpectrumTelemetry(
            audioSamples: <double>[0.1, -0.1, 0.2],
            chromaVector: <double>[1, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0],
            sampleRateHz: 44100.0,
          ),
        );
        bus.publishSnapshot(
          const TunerAcousticTelemetry(
            frequency: 441.0,
            cents: 3.9,
            noteName: 'La4',
            micRmsLevel: 0.24,
            isRecording: true,
          ),
        );

        expect(scheduledCallbacks.length, equals(1));
        expect(pitchNotifications, equals(0));
        expect(snapshotNotifications, equals(0));

        // Simulate vsync frame callback firing.
        final FrameCallback frameCb = scheduledCallbacks.values.single;
        scheduledCallbacks.clear();
        frameCb(const Duration(milliseconds: 16));

        expect(pitchNotifications, equals(1));
        expect(rmsNotifications, equals(1));
        expect(clarityNotifications, equals(1));
        expect(chordNotifications, equals(1));
        expect(spectrumNotifications, equals(1));
        expect(snapshotNotifications, equals(1));

        expect(bus.pitch.value.frequency, equals(441.0));
        expect(bus.rms.value, equals(0.24));
        expect(bus.clarity.value, equals(0.94));
        expect(bus.chord.value.chord.symbol, equals('C'));
        expect(
          bus.spectrum.value.audioSamples,
          equals(const <double>[0.1, -0.1, 0.2]),
        );
        expect(bus.snapshot.value.frequency, equals(441.0));

        // Re-publishing identical values must emit 0 redundant notifications.
        bus.publishPitch(
          const AcousticPitchTelemetry(
            frequency: 441.0,
            cents: 3.9,
            noteName: 'La4',
          ),
        );
        bus.publishRms(0.24);
        bus.publishClarity(0.94);
        bus.publishSnapshot(
          const TunerAcousticTelemetry(
            frequency: 441.0,
            cents: 3.9,
            noteName: 'La4',
            micRmsLevel: 0.24,
            isRecording: true,
          ),
        );
        bus.flushPendingForTest();

        expect(pitchNotifications, equals(1));
        expect(rmsNotifications, equals(1));
        expect(clarityNotifications, equals(1));
        expect(snapshotNotifications, equals(1));

        // Scheduling a pending update and disposing must cancel the frame callback.
        bus.publishRms(0.5);
        expect(scheduledCallbacks.length, equals(1));
        bus.dispose();
        expect(cancelledIds, hasLength(2));
        expect(scheduledCallbacks, isEmpty);

        // Publishing after dispose is a safe no-op.
        bus.publishRms(0.9);
        bus.flushPendingForTest();
      },
    );
  });
}
