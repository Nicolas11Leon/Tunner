part of 'modular_rack_viewmodel.dart';

mixin _ModularRackViewModelSignals on _ModularRackViewModelBase {
  @override
  void _onTunerViewModelChanged() {
    final vm = _tunerViewModel;
    if (_isDisposed || _isDispatchingFromBus || vm == null) return;

    final nowMicros = DateTime.now().microsecondsSinceEpoch;

    if (vm.frequency > 20.0 &&
        (vm.frequency != _lastForwardedPitchHz ||
            vm.noteName != _lastForwardedNoteName)) {
      _lastForwardedPitchHz = vm.frequency;
      _lastForwardedNoteName = vm.noteName;

      final tunerMod = _findActiveModuleByType(RackModuleType.strobeTuner);
      if (tunerMod != null && tunerMod.isPoweredOn) {
        final pitchPort = tunerMod.outputPorts.firstWhere(
          (p) => p.signalType == SignalType.pitchEvents,
          orElse: () => ModularRackViewModel.masterPitchOutputPort,
        );
        signalBus.emitAtomicEvent(
          PitchDetectionEvent(
            eventId: 'pitch_$nowMicros',
            sourcePort: pitchPort,
            timestampMicros: nowMicros,
            frequencyHz: vm.frequency,
            noteName: vm.noteName,
            centsOffset: vm.cents,
            clarity: vm.lastClarity > 0.0 ? vm.lastClarity : 0.95,
            amplitude: vm.currentMicRmsLevel.clamp(0.0, 1.0),
          ),
        );
      }
    }

    if (vm.isMetronomePlaying &&
        vm.currentSubTick >= 0 &&
        vm.currentSubTick != _lastForwardedSubTick) {
      _lastForwardedSubTick = vm.currentSubTick;
      final metroMod = _findActiveModuleByType(RackModuleType.metronome);
      if (metroMod != null && metroMod.isPoweredOn) {
        final clockPort = metroMod.outputPorts.firstWhere(
          (p) => p.signalType == SignalType.temporalClock,
          orElse: () => ModularRackViewModel.masterClockOutputPort,
        );
        final ts = vm.currentMeasureTimeSignature;
        signalBus.emitAtomicEvent(
          ClockTickEvent(
            eventId: 'clk_$nowMicros',
            sourcePort: clockPort,
            timestampMicros: nowMicros,
            tickIndex: vm.currentSubTick,
            beatsPerBar: ts.numerator,
            bpm: vm.bpm.toDouble(),
            isDownbeat: vm.currentSubTick == 0,
            tickDurationMs: 60000.0 / math.max(1, vm.bpm) / 4.0,
          ),
        );
      }
    }

    if ((vm.referencePitch - _lastForwardedRefPitch).abs() > 0.01 ||
        vm.selectedTemperament.id != _lastForwardedTemperament) {
      _lastForwardedRefPitch = vm.referencePitch;
      _lastForwardedTemperament = vm.selectedTemperament.id;
      signalBus.broadcastGlobalSignal(
        TuningCalibrationEvent(
          eventId: 'tuner_calib_$nowMicros',
          sourcePort: ModularRackViewModel.masterPitchOutputPort,
          timestampMicros: nowMicros,
          referenceA4Hz: vm.referencePitch,
          temperamentName: vm.selectedTemperament.id,
        ),
      );
    }
  }

  RackModuleEntity? _findActiveModuleByType(RackModuleType type) {
    for (final mod in _activeModules) {
      if (mod.moduleType == type) return mod;
    }
    return null;
  }

  void _dispatchSignalToNode(StandardRackNode node, AtomicSignalEvent event) {
    _runWithoutBusFeedback(() {
      switch (event) {
        case TransportControlEvent():
          _handleNodeTransportEvent(node, event);
        case TuningCalibrationEvent():
          _handleNodeCalibrationEvent(node, event);
        case ClockTickEvent():
          _handleNodeClockTickEvent(node, event);
        case PitchDetectionEvent():
          _handleNodePitchEvent(node, event);
        case AudioPcmEvent():
          _handleNodeAudioPcmEvent(node, event);
        case SpectralDataEvent():
          node.lastSpectralMagnitudes = event.magnitudes;
      }
    });
  }

  void _handleNodeTransportEvent(
    StandardRackNode node,
    TransportControlEvent event,
  ) {
    node.lastTransportCommand = event.command;
    final vm = _tunerViewModel;
    final cmd = event.command;

    switch (node.moduleType) {
      case RackModuleType.metronome:
        if (cmd == TransportCommand.play &&
            vm != null &&
            !vm.isMetronomePlaying) {
          _fireAndLog(vm.startSongWithCountIn(), 'startMetronomeFromBus');
        } else if ((cmd == TransportCommand.pause ||
                cmd == TransportCommand.stop) &&
            vm != null &&
            vm.isMetronomePlaying) {
          vm.stopSong();
        } else if (cmd == TransportCommand.stop) {
          _fireAndLog(
            audioEngine?.getChannel('metronome_click').stop(),
            'stopMetronomeChannel',
          );
        }
      case RackModuleType.practiceRecorder:
        if (cmd == TransportCommand.record) {
          if (audioInputEngine != null && !audioInputEngine!.isCapturing) {
            _fireAndLog(
              audioInputEngine!.startCapture(),
              'startCaptureForRecorder',
            );
          }
          if (vm != null && !vm.isAudioRecording) {
            _fireAndLog(
              vm.startPracticeRecording(),
              'startPracticeRecordingFromBus',
            );
          }
        } else if (cmd == TransportCommand.toggleRecord) {
          _fireAndLog(
            vm?.togglePracticeRecording(),
            'togglePracticeRecordingFromBus',
          );
        } else if (cmd == TransportCommand.stop ||
            cmd == TransportCommand.pause) {
          if (vm != null && vm.isAudioRecording) {
            _fireAndLog(
              vm.stopPracticeRecording(),
              'stopPracticeRecordingFromBus',
            );
          }
          if (vm != null && vm.isPlayingAudio) {
            _fireAndLog(
              vm.stopActiveRecordingPlayback(),
              'stopPlaybackFromBus',
            );
          }
          if (cmd == TransportCommand.stop) {
            if (audioInputEngine != null && audioInputEngine!.isCapturing) {
              _fireAndLog(
                audioInputEngine!.stopCapture(),
                'stopCaptureFromRecorderBus',
              );
            }
            _fireAndLog(
              audioEngine?.getChannel('practice_take').stop(),
              'stopPracticeChannel',
            );
          }
        } else if (cmd == TransportCommand.rewind) {
          _fireAndLog(
            vm?.seekPlayback(Duration.zero),
            'rewindPracticePlayback',
          );
        }
      case RackModuleType.strobeTuner:
        if (cmd == TransportCommand.play || cmd == TransportCommand.record) {
          if (audioInputEngine != null && !audioInputEngine!.isCapturing) {
            _fireAndLog(
              audioInputEngine!.startCapture(),
              'startCaptureForTuner',
            );
          }
          if (vm != null && !vm.isRecording) {
            _fireAndLog(vm.toggleRecording(), 'startTunerFromBus');
          }
        } else if (cmd == TransportCommand.stop ||
            cmd == TransportCommand.pause) {
          if (vm != null && vm.isRecording) {
            _fireAndLog(vm.toggleRecording(), 'stopTunerFromBus');
          }
          if (cmd == TransportCommand.stop &&
              audioInputEngine != null &&
              audioInputEngine!.isCapturing) {
            _fireAndLog(audioInputEngine!.stopCapture(), 'stopCaptureFromBus');
          }
        }
      case RackModuleType.harmonicDrone:
        if (cmd == TransportCommand.stop || cmd == TransportCommand.pause) {
          _fireAndLog(vm?.stopDrone(), 'stopDroneFromBus');
          _fireAndLog(
            audioEngine?.getChannel('harmonic_drone').stop(),
            'stopDroneChannel',
          );
        }
      case RackModuleType.scoreNotation:
        if (cmd == TransportCommand.rewind) {
          vm?.resetSongState();
        } else if (cmd == TransportCommand.stop) {
          vm?.scorePlaybackCoordinator.stopPlayback();
        }
      case RackModuleType.earTrainer:
        if (cmd == TransportCommand.stop || cmd == TransportCommand.pause) {
          _fireAndLog(vm?.stopReferenceTone(), 'stopReferenceToneFromBus');
          _fireAndLog(
            audioEngine?.getChannel('tuning_diapason').stop(),
            'stopDiapasonChannel',
          );
        }
      case RackModuleType.vocalAutoTune:
      case RackModuleType.spectrogram:
      case RackModuleType.chordAnalyzer:
      case RackModuleType.guidedLessons:
      case RackModuleType.djConsole:
      case RackModuleType.stemMixer:
        break;
    }
  }

  void _handleNodeCalibrationEvent(
    StandardRackNode node,
    TuningCalibrationEvent event,
  ) {
    node.lastCalibratedA4Hz = event.referenceA4Hz;
    node.lastTemperamentName = event.temperamentName;
    _lastReferenceA4Hz = event.referenceA4Hz;
    _lastTemperamentName = event.temperamentName;

    final vm = _tunerViewModel;
    if (vm == null) return;

    vm.setReferencePitch(event.referenceA4Hz);
    if (event.temperamentName.isNotEmpty) {
      vm.setTemperament(event.temperamentName);
    }
    if (node.moduleType == RackModuleType.vocalAutoTune) {
      final clampedA4 = event.referenceA4Hz.clamp(415.0, 466.0);
      if ((vm.autoTuneConfig.a4Reference - clampedA4).abs() > 0.01) {
        vm.updateAutoTuneConfig(
          vm.autoTuneConfig.copyWith(a4Reference: clampedA4),
        );
      }
    }
    _syncSnapshotFromTuner(vm);
  }

  void _handleNodeClockTickEvent(StandardRackNode node, ClockTickEvent event) {
    node.lastClockBpm = event.bpm;
    node.lastClockTickIndex = event.tickIndex;
    _lastProcessedBpm = event.bpm;
    _lastTickIndex = event.tickIndex;

    final vm = _tunerViewModel;
    if (vm == null) return;

    if (node.moduleType == RackModuleType.scoreNotation ||
        node.moduleType == RackModuleType.guidedLessons ||
        node.moduleType == RackModuleType.practiceRecorder) {
      vm.ingestBusClockTick(tickIndex: event.tickIndex, bpm: event.bpm);
      _syncSnapshotFromTuner(vm);
    }
  }

  void _handleNodePitchEvent(StandardRackNode node, PitchDetectionEvent event) {
    node.lastPitchHz = event.frequencyHz;
    node.lastPitchNoteName = event.noteName;
    node.lastPitchAmplitude = event.amplitude;
    _lastDetectedPitchHz = event.frequencyHz;
    if (event.noteName.isNotEmpty) {
      _lastDetectedNoteName = event.noteName;
    } else if (event.frequencyHz > 20.0) {
      _lastDetectedNoteName = NoteEntity.fromFrequency(
        event.frequencyHz,
        a4Ref: _lastReferenceA4Hz,
      ).name;
    }

    final vm = _tunerViewModel;
    if (vm == null) return;

    if (node.moduleType == RackModuleType.vocalAutoTune) {
      if (vm.isAutoTuneActive && event.frequencyHz > 20.0) {
        vm.autoTuneProcessor.evaluatePitchFrame(
          detectedPitchHz: event.frequencyHz,
        );
      }
      return;
    }

    if (node.moduleType == RackModuleType.scoreNotation ||
        node.moduleType == RackModuleType.guidedLessons ||
        node.moduleType == RackModuleType.earTrainer) {
      vm.ingestBusPitchFrame(
        frequencyHz: event.frequencyHz,
        noteName: event.noteName,
        centsOffset: event.centsOffset,
        clarity: event.clarity,
      );
      _syncSnapshotFromTuner(vm);
    }
  }

  void _handleNodeAudioPcmEvent(StandardRackNode node, AudioPcmEvent event) {
    node.lastPcmRms = event.rmsLevel;
    node.lastPcmSamples = event.samples;
    _lastPcmRms = event.rmsLevel;
    _audioCaptureFrameCount++;

    final vm = _tunerViewModel;
    final engine = audioEngine;

    if (engine != null &&
        (node.moduleType == RackModuleType.vocalAutoTune ||
            node.moduleType == RackModuleType.practiceRecorder ||
            node.moduleType == RackModuleType.earTrainer)) {
      _fireAndLog(
        engine
            .getChannel(node.nodeId)
            .setVolume(event.rmsLevel.clamp(0.0, 1.0)),
        'syncChannelVolume_${node.nodeId}',
      );
    }

    if (node.moduleType == RackModuleType.vocalAutoTune &&
        _autoTuneWorkerFactory != null &&
        vm != null &&
        vm.isAutoTuneActive &&
        event.samples.isNotEmpty &&
        _lastDetectedPitchHz > 20.0) {
      final worker = _autoTuneWorkers.putIfAbsent(
        node.nodeId,
        _autoTuneWorkerFactory,
      );
      final config = vm.autoTuneConfig;
      node.pendingAutoTune = worker
          .process(
            samples: Float64List.fromList(event.samples),
            pitchHz: _lastDetectedPitchHz,
            sampleRate: event.sampleRate,
            config: config,
          )
          .then<void>((processed) {
            if (worker.isClosed) {
              if (identical(_autoTuneWorkers[node.nodeId], worker)) {
                _autoTuneWorkers.remove(node.nodeId);
              }
              return;
            }
            if (processed == null ||
                _isDisposed ||
                !node.isProcessingActive ||
                !identical(signalBus.registeredNodes[node.nodeId], node) ||
                !identical(vm.autoTuneConfig, config)) {
              return;
            }
            node.lastAutoTunedPcmSamples = processed;
            final output = node.declaredOutputPorts.firstWhere(
              (port) => port.signalType == SignalType.audioPcm,
            );
            signalBus.emitAtomicEvent(
              AudioPcmEvent(
                eventId: '${event.eventId}_tuned',
                sourcePort: output,
                timestampMicros: event.timestampMicros,
                samples: processed,
                sampleRate: event.sampleRate,
                rmsLevel: event.rmsLevel,
              ),
            );
          });
    }

    if (vm == null) return;

    if (node.moduleType == RackModuleType.chordAnalyzer) {
      if (vm.isChordRecognitionActive && event.samples.isNotEmpty) {
        vm.processChordSamples(event.samples);
        _syncSnapshotFromTuner(vm);
      }
    } else if (node.moduleType == RackModuleType.strobeTuner ||
        node.moduleType == RackModuleType.spectrogram) {
      vm.ingestBusAudioPcm(event.samples);
      _syncSnapshotFromTuner(vm);
    }
  }
}
