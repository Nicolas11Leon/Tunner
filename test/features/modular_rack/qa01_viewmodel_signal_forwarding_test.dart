import 'package:tunner/features/vocal_autotune/data/vocal_autotune_worker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/modular_rack/domain/atomic_signal_event.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/modular_rack/domain/signal_type.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/practice_recorder/domain/practice_recording_entity.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

void main() {
  group('Modular rack signal forwarding', () {
    test('tuner pitch changes reach the connected score node once', () async {
      final tuner = TunerViewModel(
        pitchService: NoOpPitchDetectorService(),
        metronomeService: NoOpMetronomeService(),
        seedDefaults: false,
      );
      final rack = ModularRackViewModel(
        tunerViewModel: tuner,
        autoTuneWorkerFactory: VocalAutoTuneWorker.new,
      );
      addTearDown(rack.dispose);
      addTearDown(tuner.dispose);

      final score =
          rack.signalBus.registeredNodes['mod_score_notation_2']!
              as StandardRackNode;
      final pitchInput = score.declaredInputPorts.firstWhere(
        (port) => port.signalType == SignalType.pitchEvents,
      );
      final received = <PitchDetectionEvent>[];
      final subscription = rack.signalBus
          .subscribe<PitchDetectionEvent>(pitchInput)
          .listen(received.add);

      tuner.emitTelemetryForTesting(frequency: 440.0);
      tuner.setReferencePitch(442.0);
      await Future<void>.delayed(Duration.zero);

      expect(received, hasLength(1));
      expect(received.single.frequencyHz, closeTo(440.0, 0.001));
      expect(received.single.noteName, 'La4');
      expect(received.single.clarity, closeTo(0.95, 1e-6));
      expect(score.lastPitchHz, closeTo(440.0, 0.001));
      expect(score.lastPitchNoteName, 'La4');
      expect(score.processedEventsCount, 1);

      tuner.setTemperamentRoot(1);
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(1));
      expect(score.processedEventsCount, 1);
      await subscription.cancel();
    });

    test(
      'metronome ticks reach score without feeding back into the rack',
      () async {
        final metronome = NoOpMetronomeService();
        final tuner = TunerViewModel(
          pitchService: NoOpPitchDetectorService(),
          metronomeService: metronome,
          seedDefaults: false,
        );
        final rack = ModularRackViewModel(
          tunerViewModel: tuner,
          autoTuneWorkerFactory: VocalAutoTuneWorker.new,
        );
        addTearDown(rack.dispose);
        addTearDown(tuner.dispose);

        final score =
            rack.signalBus.registeredNodes['mod_score_notation_2']!
                as StandardRackNode;
        await tuner.startSongWithCountIn();
        for (final tick in [0, 4, 8, 12]) {
          metronome.onSubTick?.call(tick);
        }
        expect(tuner.isCountingIn, isFalse);
        expect(tuner.currentSubTick, -1);

        metronome.onSubTick?.call(0);
        await Future<void>.delayed(Duration.zero);
        expect(score.lastClockTickIndex, 0);
        expect(score.lastClockBpm, tuner.bpm.toDouble());
        expect(tuner.currentSubTick, 0);
        expect(score.processedEventsCount, 1);

        metronome.onSubTick?.call(1);
        await Future<void>.delayed(Duration.zero);
        expect(score.lastClockTickIndex, 1);
        expect(score.processedEventsCount, 2);
        await tuner.startSongWithCountIn();
        expect(tuner.isMetronomePlaying, isFalse);
      },
    );

    test(
      'calibration and unnamed pitch update attached tuner features',
      () async {
        final tuner = TunerViewModel(
          pitchService: NoOpPitchDetectorService(),
          metronomeService: NoOpMetronomeService(),
          seedDefaults: false,
        );
        await tuner.loadPersistedState();
        final rack = ModularRackViewModel(
          tunerViewModel: tuner,
          autoTuneWorkerFactory: VocalAutoTuneWorker.new,
        );
        addTearDown(rack.dispose);
        addTearDown(tuner.dispose);

        rack.addModule(RackModuleType.vocalAutoTune);
        rack.addModule(RackModuleType.guidedLessons);
        rack.addModule(RackModuleType.earTrainer);
        final autoTune =
            rack.signalBus.registeredNodes.values
                    .where(
                      (node) => node.moduleType == RackModuleType.vocalAutoTune,
                    )
                    .single
                as StandardRackNode;
        autoTune.onReceiveAtomicSignal(
          const TuningCalibrationEvent(
            eventId: 'calibration_1',
            sourcePort: ModularRackViewModel.masterPitchOutputPort,
            timestampMicros: 1,
            referenceA4Hz: 470,
            temperamentName: 'equal',
          ),
        );
        expect(autoTune.lastCalibratedA4Hz, 470);
        expect(tuner.referencePitch, 466);
        expect(tuner.autoTuneConfig.a4Reference, 466);

        final lessons =
            rack.signalBus.registeredNodes.values
                    .where(
                      (node) => node.moduleType == RackModuleType.guidedLessons,
                    )
                    .single
                as StandardRackNode;
        lessons.onReceiveAtomicSignal(
          const PitchDetectionEvent(
            eventId: 'pitch_1',
            sourcePort: ModularRackViewModel.masterPitchOutputPort,
            timestampMicros: 2,
            frequencyHz: 440,
            noteName: '',
            centsOffset: 0,
            clarity: 0.9,
            amplitude: 0.3,
          ),
        );
        expect(lessons.lastPitchHz, 440);
        expect(lessons.lastPitchNoteName, '');
        expect(tuner.frequency, 440);
        expect(tuner.noteName, isNot('--'));
        lessons.onReceiveAtomicSignal(
          const ClockTickEvent(
            eventId: 'lesson_clock_1',
            sourcePort: ModularRackViewModel.masterClockOutputPort,
            timestampMicros: 5,
            tickIndex: 3,
            beatsPerBar: 4,
            bpm: 123,
            tickDurationMs: 121.95,
          ),
        );
        expect(lessons.lastClockTickIndex, 3);
        expect(tuner.bpm, 123);
        final earTrainer =
            rack.signalBus.registeredNodes.values
                    .where(
                      (node) => node.moduleType == RackModuleType.earTrainer,
                    )
                    .single
                as StandardRackNode;
        earTrainer.onReceiveAtomicSignal(
          const PitchDetectionEvent(
            eventId: 'ear_pitch_1',
            sourcePort: ModularRackViewModel.masterPitchOutputPort,
            timestampMicros: 6,
            frequencyHz: 330,
            noteName: 'Mi4',
            centsOffset: 0,
            clarity: 0.9,
            amplitude: 0.2,
          ),
        );
        expect(earTrainer.lastPitchHz, 330);
        expect(tuner.frequency, 330);

        tuner.toggleAutoTune();
        autoTune.onReceiveAtomicSignal(
          const PitchDetectionEvent(
            eventId: 'autotune_pitch_1',
            sourcePort: ModularRackViewModel.masterPitchOutputPort,
            timestampMicros: 3,
            frequencyHz: 442,
            noteName: 'La4',
            centsOffset: 0,
            clarity: 0.95,
            amplitude: 0.4,
          ),
        );
        final tunedOutput = rack.signalBus
            .subscribe<AudioPcmEvent>(
              autoTune.declaredOutputPorts.firstWhere(
                (p) => p.signalType == SignalType.audioPcm,
              ),
            )
            .first;
        autoTune.onReceiveAtomicSignal(
          AudioPcmEvent(
            eventId: 'autotune_pcm_1',
            sourcePort: ModularRackViewModel.masterAudioInputPort,
            timestampMicros: 4,
            samples: List<double>.filled(64, 0.1),
            sampleRate: 48000,
            rmsLevel: 0.1,
          ),
        );
        expect(tuner.isAutoTuneActive, isTrue);
        expect(autoTune.pendingAutoTune, isNotNull);
        await autoTune.pendingAutoTune;
        expect(autoTune.lastPitchHz, 442);
        expect(autoTune.lastAutoTunedPcmSamples, hasLength(64));
        expect((await tunedOutput).samples, hasLength(64));
      },
    );

    test('recorder and tuner transport nodes start and stop work', () async {
      final audioEngine = MemoryStudioAudioEngine();
      final audioInput = MemoryStudioAudioInputEngine();
      final tuner = TunerViewModel(
        pitchService: NoOpPitchDetectorService(),
        metronomeService: NoOpMetronomeService(),
        seedDefaults: false,
      );
      final rack = ModularRackViewModel(
        tunerViewModel: tuner,
        audioEngine: audioEngine,
        audioInputEngine: audioInput,
      );
      addTearDown(rack.dispose);
      addTearDown(tuner.dispose);
      addTearDown(audioInput.dispose);
      addTearDown(audioEngine.dispose);

      final recorder =
          rack.signalBus.registeredNodes['mod_practice_recorder_3']!
              as StandardRackNode;
      recorder.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'record_1',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 1,
          command: TransportCommand.record,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isAudioRecording, isTrue);
      expect(audioInput.isCapturing, isTrue);
      await tuner.playActiveRecording(
        PracticeRecordingEntity(
          id: 'take_1',
          filePath: '/tmp/take_1.wav',
          recordedAt: DateTime(2026),
          duration: const Duration(seconds: 2),
          songTitle: 'Test take',
          bpm: 120,
        ),
      );
      expect(tuner.isPlayingAudio, isTrue);
      recorder.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'stop_recorder_1',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 2,
          command: TransportCommand.stop,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isAudioRecording, isFalse);
      expect(audioInput.isCapturing, isFalse);
      expect(tuner.isPlayingAudio, isFalse);
      recorder.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'toggle_record_1',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 3,
          command: TransportCommand.toggleRecord,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isAudioRecording, isTrue);
      recorder.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'stop_after_toggle_1',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 4,
          command: TransportCommand.stop,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isAudioRecording, isFalse);
      recorder.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'rewind_1',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 5,
          command: TransportCommand.rewind,
        ),
      );

      final strobe =
          rack.signalBus.registeredNodes['mod_strobe_tuner_0']!
              as StandardRackNode;
      strobe.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'tuner_play',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 4,
          command: TransportCommand.play,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isRecording, isTrue);
      strobe.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'tuner_pause',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 6,
          command: TransportCommand.pause,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isRecording, isFalse);
      expect(audioInput.isCapturing, isTrue);
      strobe.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'tuner_restart',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 7,
          command: TransportCommand.play,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isRecording, isTrue);
      strobe.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'tuner_stop',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 8,
          command: TransportCommand.stop,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tuner.isRecording, isFalse);
      expect(audioInput.isCapturing, isFalse);

      recorder.onReceiveAtomicSignal(
        const ClockTickEvent(
          eventId: 'recorder_clock_1',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 9,
          tickIndex: 4,
          beatsPerBar: 4,
          bpm: 126,
          tickDurationMs: 119.05,
        ),
      );
      expect(tuner.currentSubTick, 4);

      final metronome =
          rack.signalBus.registeredNodes['mod_metronome_1']!
              as StandardRackNode;
      metronome.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'metro_stop',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 6,
          command: TransportCommand.stop,
        ),
      );

      for (final type in [
        RackModuleType.harmonicDrone,
        RackModuleType.earTrainer,
        RackModuleType.vocalAutoTune,
        RackModuleType.spectrogram,
        RackModuleType.chordAnalyzer,
        RackModuleType.guidedLessons,
        RackModuleType.djConsole,
        RackModuleType.stemMixer,
      ]) {
        rack.addModule(type);
        final module = rack.activeModules.last;
        final node =
            rack.signalBus.registeredNodes[module.moduleId]!
                as StandardRackNode;
        node.onReceiveAtomicSignal(
          const TransportControlEvent(
            eventId: 'module_pause',
            sourcePort: ModularRackViewModel.masterClockOutputPort,
            timestampMicros: 7,
            command: TransportCommand.pause,
          ),
        );
      }
      final score =
          rack.signalBus.registeredNodes['mod_score_notation_2']!
              as StandardRackNode;
      score.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'score_rewind',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 8,
          command: TransportCommand.rewind,
        ),
      );
      score.onReceiveAtomicSignal(
        const TransportControlEvent(
          eventId: 'score_stop',
          sourcePort: ModularRackViewModel.masterClockOutputPort,
          timestampMicros: 9,
          command: TransportCommand.stop,
        ),
      );
    });

    test('active strobe node ingests PCM frames into the tuner', () {
      final tuner = TunerViewModel(
        pitchService: NoOpPitchDetectorService(),
        metronomeService: NoOpMetronomeService(),
        seedDefaults: false,
      );
      final rack = ModularRackViewModel(
        tunerViewModel: tuner,
        autoTuneWorkerFactory: VocalAutoTuneWorker.new,
      );
      addTearDown(rack.dispose);
      addTearDown(tuner.dispose);
      final strobe =
          rack.signalBus.registeredNodes['mod_strobe_tuner_0']!
              as StandardRackNode;

      strobe.onReceiveAtomicSignal(
        AudioPcmEvent(
          eventId: 'pcm_1',
          sourcePort: ModularRackViewModel.masterAudioInputPort,
          timestampMicros: 1,
          samples: const [0.5, -0.5],
          sampleRate: 48000,
          rmsLevel: 0.5,
        ),
      );
      expect(strobe.lastPcmSamples, [0.5, -0.5]);
      expect(strobe.lastPcmRms, 0.5);
      expect(tuner.latestAudioSamples, [0.5, -0.5]);
    });

    test('active chord analyzer receives PCM through its module node', () {
      final tuner = TunerViewModel(
        pitchService: NoOpPitchDetectorService(),
        metronomeService: NoOpMetronomeService(),
        seedDefaults: false,
      );
      final rack = ModularRackViewModel(
        tunerViewModel: tuner,
        autoTuneWorkerFactory: VocalAutoTuneWorker.new,
      );
      addTearDown(rack.dispose);
      addTearDown(tuner.dispose);
      rack.addModule(RackModuleType.chordAnalyzer);
      tuner.setChordRecognitionActive(true);
      final analyzer =
          rack.signalBus.registeredNodes.values
                  .where(
                    (node) => node.moduleType == RackModuleType.chordAnalyzer,
                  )
                  .single
              as StandardRackNode;

      analyzer.onReceiveAtomicSignal(
        AudioPcmEvent(
          eventId: 'chord_pcm_1',
          sourcePort: ModularRackViewModel.masterAudioInputPort,
          timestampMicros: 1,
          samples: List<double>.filled(64, 0.1),
          sampleRate: 48000,
          rmsLevel: 0.1,
        ),
      );
      expect(analyzer.lastPcmRms, 0.1);
      expect(tuner.latestAudioSamples, hasLength(64));
    });
  });
}
