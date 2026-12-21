part of 'modular_rack_viewmodel.dart';

mixin _ModularRackViewModelModules on _ModularRackViewModelBase {
  /// Configura el rack inicial por defecto con herramientas clave conectadas.
  @override
  void _initializeDefaultRack() {
    final tuner = RackModuleEntity.standard(RackModuleType.strobeTuner, 0);
    final metronome = RackModuleEntity.standard(RackModuleType.metronome, 1);
    final score = RackModuleEntity.standard(RackModuleType.scoreNotation, 2);
    final recorder = RackModuleEntity.standard(
      RackModuleType.practiceRecorder,
      3,
    );

    _activeModules.addAll([tuner, metronome, score, recorder]);

    _registerNodeForModule(tuner, {
      SignalType.audioPcm,
      SignalType.tuningCalibration,
    });
    _registerNodeForModule(metronome, {SignalType.transportControl});
    _registerNodeForModule(score, {
      SignalType.temporalClock,
      SignalType.pitchEvents,
    });
    _registerNodeForModule(recorder, {
      SignalType.audioPcm,
      SignalType.temporalClock,
      SignalType.transportControl,
    });

    final metroClock = metronome.outputPorts.firstWhere(
      (p) => p.signalType == SignalType.temporalClock,
    );
    final scoreClock = score.inputPorts.firstWhere(
      (p) => p.signalType == SignalType.temporalClock,
    );
    signalBus.addConnection(
      ModuleConnection.pointToPoint(
        source: metroClock,
        destination: scoreClock,
      ),
    );

    final tunerPitch = tuner.outputPorts.firstWhere(
      (p) => p.signalType == SignalType.pitchEvents,
    );
    final scorePitch = score.inputPorts.firstWhere(
      (p) => p.signalType == SignalType.pitchEvents,
    );
    signalBus.addConnection(
      ModuleConnection.pointToPoint(
        source: tunerPitch,
        destination: scorePitch,
      ),
    );
  }

  @override
  void _registerNodeForModule(
    RackModuleEntity module,
    Set<SignalType> acceptedTypes,
  ) {
    final node = StandardRackNode(
      nodeId: module.moduleId,
      moduleType: module.moduleType,
      parentVm: _rackViewModel,
      acceptedTypes: acceptedTypes,
    );
    signalBus.registerNode(node);
  }

  /// Cambia el instrumento universal activo y actualiza perfiles timbricos/visuales.
  void selectInstrument(UniversalInstrumentDefinition instrument) {
    _activeInstrument = instrument;
    _activeCustomization = InstrumentCustomizationProfile.defaultFor(
      instrument,
    );
    updateCustomization(_activeCustomization);
  }

  /// Devuelve el conjunto de tipos de senal compatibles para un tipo de modulo.
  @override
  Set<SignalType> getAcceptedSignalsForType(RackModuleType type) {
    switch (type) {
      case RackModuleType.strobeTuner:
      case RackModuleType.spectrogram:
        return {SignalType.audioPcm, SignalType.tuningCalibration};
      case RackModuleType.scoreNotation:
        return {
          SignalType.temporalClock,
          SignalType.pitchEvents,
          SignalType.transportControl,
        };
      case RackModuleType.practiceRecorder:
        return {
          SignalType.audioPcm,
          SignalType.temporalClock,
          SignalType.transportControl,
        };
      case RackModuleType.vocalAutoTune:
        return {
          SignalType.audioPcm,
          SignalType.pitchEvents,
          SignalType.tuningCalibration,
        };
      case RackModuleType.harmonicDrone:
        return {
          SignalType.tuningCalibration,
          SignalType.pitchEvents,
          SignalType.transportControl,
        };
      case RackModuleType.chordAnalyzer:
        return {SignalType.audioPcm, SignalType.pitchEvents};
      case RackModuleType.guidedLessons:
        return {SignalType.temporalClock, SignalType.pitchEvents};
      case RackModuleType.earTrainer:
        return {
          SignalType.pitchEvents,
          SignalType.audioPcm,
          SignalType.tuningCalibration,
          SignalType.transportControl,
        };
      case RackModuleType.metronome:
        return {SignalType.transportControl};
      case RackModuleType.djConsole:
        return {
          SignalType.audioPcm,
          SignalType.temporalClock,
          SignalType.transportControl,
        };
      case RackModuleType.stemMixer:
        return {SignalType.audioPcm, SignalType.transportControl};
    }
  }

  /// Agrega un nuevo modulo al rack e inicializa su nodo de interoperabilidad.
  @override
  void addModule(RackModuleType type) {
    final newOrder = _activeModules.length;
    final module = RackModuleEntity.standard(type, newOrder);
    _activeModules.add(module);

    _registerNodeForModule(module, getAcceptedSignalsForType(type));
    notifyListeners();
  }

  /// Resuelve un [RackModuleType] a partir de un identificador de herramienta o codigo.
  /// Inserta un nuevo modulo en [targetIndex], lo registra en el [SignalBus]
  /// y lo auto-registra/conecta en [patchbayService] si esta disponible.
  RackModuleEntity insertModuleAt(
    RackModuleType type,
    int targetIndex, {
    String? customTitle,
    bool autoConnectPatchbay = true,
  }) {
    final safeIndex = targetIndex.clamp(0, _activeModules.length);
    var suffix = _activeModules.length;
    var candidateId = 'mod_${type.code}_$suffix';
    while (_activeModules.any((m) => m.moduleId == candidateId)) {
      suffix++;
      candidateId = 'mod_${type.code}_$suffix';
    }

    var module = RackModuleEntity.standard(
      type,
      safeIndex,
      customId: candidateId,
    );
    if (customTitle != null && customTitle.trim().isNotEmpty) {
      module = module.copyWith(title: customTitle.trim());
    }

    _activeModules.insert(safeIndex, module);
    _reindexModules();
    _registerNodeForModule(module, getAcceptedSignalsForType(type));

    if (autoConnectPatchbay && patchbayService != null) {
      _autoRegisterInPatchbay(module);
    }

    notifyListeners();
    return _activeModules[safeIndex];
  }

  void _autoRegisterInPatchbay(RackModuleEntity module) {
    final patchbay = patchbayService;
    if (patchbay == null) return;

    final plugType = module.outputPorts.isNotEmpty
        ? StudioPlugType.audioOutput
        : StudioPlugType.audioInput;
    final plugId = '${module.moduleId}_${plugType.isOutput ? 'out' : 'in'}';

    final plug = StudioModularPlug(
      id: plugId,
      label: module.title,
      toolId: module.moduleId,
      type: plugType,
    );
    patchbay.registerPlug(plug);

    if (patchbay.channels.isNotEmpty) {
      patchbay.connectPlugToChannel(plugId, patchbay.channels.first.id);
    }
  }

  /// Elimina un modulo del rack, detiene su subsistema activo y desregistra
  /// sus puertos y nodo del SignalBus.
  void removeModule(String moduleId) {
    final index = _activeModules.indexWhere((m) => m.moduleId == moduleId);
    if (index != -1) {
      final mod = _activeModules[index];
      _disposeAutoTuneWorker(moduleId);
      _shutdownSubsystemForModule(mod);
      signalBus.unregisterNode(moduleId);
      _activeModules.removeAt(index);
      _reindexModules();
      notifyListeners();
    }
  }

  /// Reordena los modulos tras un gesto Drag & Drop del usuario.
  void reorderModules(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = _activeModules.removeAt(oldIndex);
    _activeModules.insert(newIndex, item);
    _reindexModules();
    notifyListeners();
  }

  /// Alterna entre vista compacta y expandida de un modulo.
  void toggleViewMode(String moduleId) {
    final index = _activeModules.indexWhere((m) => m.moduleId == moduleId);
    if (index != -1) {
      final mod = _activeModules[index];
      final newMode = mod.viewMode == ModuleViewMode.expanded
          ? ModuleViewMode.compact
          : ModuleViewMode.expanded;
      _activeModules[index] = mod.copyWith(viewMode: newMode);
      notifyListeners();
    }
  }

  /// Alterna el encendido / apagado de un modulo y detiene su subsistema activo
  /// al transicionar a estado apagado.
  void toggleModulePower(String moduleId) {
    final index = _activeModules.indexWhere((m) => m.moduleId == moduleId);
    if (index != -1) {
      final mod = _activeModules[index];
      final updated = mod.copyWith(isPoweredOn: !mod.isPoweredOn);
      _activeModules[index] = updated;
      if (!updated.isPoweredOn) {
        _disposeAutoTuneWorker(moduleId);
        _shutdownSubsystemForModule(updated);
      }
      notifyListeners();
    }
  }

  void _shutdownSubsystemForModule(RackModuleEntity module) {
    final hasOtherActive = _activeModules.any(
      (m) =>
          m.moduleId != module.moduleId &&
          m.moduleType == module.moduleType &&
          m.isPoweredOn,
    );
    if (hasOtherActive) return;

    final vm = _tunerViewModel;
    _runWithoutBusFeedback(() {
      switch (module.moduleType) {
        case RackModuleType.metronome:
          if (vm != null && vm.isMetronomePlaying) {
            vm.stopSong();
          }
          _fireAndLog(
            audioEngine?.getChannel('metronome_click').stop(),
            'shutdownMetronomeChannel',
          );
        case RackModuleType.harmonicDrone:
          if (vm != null) {
            _fireAndLog(vm.stopDrone(), 'shutdownDrone');
          }
          _fireAndLog(
            audioEngine?.getChannel('harmonic_drone').stop(),
            'shutdownDroneChannel',
          );
        case RackModuleType.practiceRecorder:
          _isRecording = false;
          if (vm != null && vm.isAudioRecording) {
            _fireAndLog(
              vm.stopPracticeRecording(),
              'shutdownPracticeRecording',
            );
          }
          if (vm != null && vm.isPlayingAudio) {
            _fireAndLog(
              vm.stopActiveRecordingPlayback(),
              'shutdownPracticePlayback',
            );
          }
          _fireAndLog(
            audioEngine?.getChannel('practice_take').stop(),
            'shutdownPracticeTakeChannel',
          );
          _stopCaptureIfNoActiveAudioConsumers(
            excludingModuleId: module.moduleId,
          );
        case RackModuleType.vocalAutoTune:
          if (vm != null && vm.isAutoTuneActive) {
            vm.toggleAutoTune();
          }
          _stopCaptureIfNoActiveAudioConsumers(
            excludingModuleId: module.moduleId,
          );
        case RackModuleType.strobeTuner:
          if (vm != null && vm.isRecording) {
            _fireAndLog(vm.toggleRecording(), 'shutdownStrobeTuner');
          }
          _stopCaptureIfNoActiveAudioConsumers(
            excludingModuleId: module.moduleId,
          );
        case RackModuleType.chordAnalyzer:
          if (vm != null && vm.isChordRecognitionActive) {
            vm.setChordRecognitionActive(false);
          }
          _stopCaptureIfNoActiveAudioConsumers(
            excludingModuleId: module.moduleId,
          );
        case RackModuleType.scoreNotation:
          if (vm != null) {
            vm.scorePlaybackCoordinator.stopPlayback();
            if (vm.isLiveTranscriptionActive) {
              vm.toggleLiveTranscription();
            }
            if (vm.isPolyphonicTranscriptionActive) {
              vm.togglePolyphonicLiveTranscription();
            }
          }
        case RackModuleType.guidedLessons:
          if (vm != null && vm.hasActiveGuidedLesson) {
            vm.cancelGuidedLesson();
          }
        case RackModuleType.earTrainer:
          if (vm != null) {
            _fireAndLog(vm.stopReferenceTone(), 'shutdownEarTrainerTone');
          }
          _fireAndLog(
            audioEngine?.getChannel('tuning_diapason').stop(),
            'shutdownDiapasonChannel',
          );
          _fireAndLog(
            audioEngine?.getChannel('instrument_note').stop(),
            'shutdownInstrumentNoteChannel',
          );
        case RackModuleType.spectrogram:
          _stopCaptureIfNoActiveAudioConsumers(
            excludingModuleId: module.moduleId,
          );
        case RackModuleType.djConsole:
        case RackModuleType.stemMixer:
          break;
      }
      _fireAndLog(
        audioEngine?.getChannel(module.moduleId).stop(),
        'shutdownModuleChannel_${module.moduleId}',
      );
      if (vm != null) {
        _syncSnapshotFromTuner(vm);
      }
    });
  }

  void _stopCaptureIfNoActiveAudioConsumers({
    required String excludingModuleId,
  }) {
    final input = audioInputEngine;
    if (input == null || !input.isCapturing) return;
    final hasOtherAudioConsumer = _activeModules.any(
      (m) =>
          m.moduleId != excludingModuleId &&
          m.isPoweredOn &&
          (m.moduleType == RackModuleType.strobeTuner ||
              m.moduleType == RackModuleType.practiceRecorder ||
              m.moduleType == RackModuleType.spectrogram ||
              m.moduleType == RackModuleType.chordAnalyzer ||
              m.moduleType == RackModuleType.vocalAutoTune),
    );
    if (!hasOtherAudioConsumer) {
      _fireAndLog(input.stopCapture(), 'stopCaptureOnModuleShutdown');
    }
  }

  /// Renombra una herramienta activa del rack en tiempo real.
  void renameModule(String moduleId, String newTitle) {
    final index = _activeModules.indexWhere((m) => m.moduleId == moduleId);
    if (index != -1 && newTitle.trim().isNotEmpty) {
      final mod = _activeModules[index];
      _activeModules[index] = mod.copyWith(title: newTitle.trim());
      notifyListeners();
    }
  }

  /// Conecta dos puertos en modo punto a punto o broadcast.
  void connectPorts(
    PortId source,
    PortId destination, {
    bool broadcast = false,
  }) {
    if (broadcast) {
      signalBus.addConnection(ModuleConnection.broadcast(source: source));
    } else {
      signalBus.addConnection(
        ModuleConnection.pointToPoint(source: source, destination: destination),
      );
    }
    notifyListeners();
  }

  /// Desconecta una conexion por su ID.
  void disconnect(String connectionId) {
    signalBus.removeConnection(connectionId);
    notifyListeners();
  }

  /// Auto-conecta las rutas recomendadas entre modulos activos del rack,
  /// priorizando las Hiper-Sinergias validadas por [SynergyPolicyEngine]
  /// sin duplicar cables ni crear ciclos en el grafo DAG del [SignalBus].
  int autoConnectRecommended() {
    final allOutputs = <PortId>[];
    final allInputs = <PortId>[];
    for (final module in _activeModules) {
      allOutputs.addAll(module.outputPorts);
      allInputs.addAll(module.inputPorts);
    }

    int addedCount = 0;

    bool hasLink(PortId src, PortId dst) {
      return signalBus.activeConnections.any(
        (c) => c.sourcePort == src && c.destinationPort == dst,
      );
    }

    bool wouldCreateCycle(String sourceModuleId, String destinationModuleId) {
      if (sourceModuleId == destinationModuleId) return true;
      final adjacency = <String, Set<String>>{};
      for (final conn in signalBus.activeConnections) {
        final dest = conn.destinationPort;
        if (dest == null) continue;
        adjacency
            .putIfAbsent(conn.sourcePort.ownerModuleId, () => <String>{})
            .add(dest.ownerModuleId);
      }
      final visited = <String>{destinationModuleId};
      final queue = <String>[destinationModuleId];
      while (queue.isNotEmpty) {
        final current = queue.removeAt(0);
        final neighbors = adjacency[current];
        if (neighbors == null) continue;
        for (final next in neighbors) {
          if (next == sourceModuleId) return true;
          if (visited.add(next)) {
            queue.add(next);
          }
        }
      }
      return false;
    }

    void connectPass({required bool hyperSynergyOnly}) {
      for (final outPort in allOutputs) {
        for (final inPort in allInputs) {
          if (outPort.ownerModuleId == inPort.ownerModuleId) continue;
          if (outPort.signalType != inPort.signalType) continue;
          if (hasLink(outPort, inPort)) continue;
          if (wouldCreateCycle(outPort.ownerModuleId, inPort.ownerModuleId)) {
            continue;
          }

          final validation = SynergyPolicyEngine.validateConnection(
            sourcePort: outPort,
            destinationPort: inPort,
          );
          if (!validation.isApproved) continue;
          if (hyperSynergyOnly && !validation.isHyperSynergy) continue;

          signalBus.addConnection(
            ModuleConnection.pointToPoint(source: outPort, destination: inPort),
          );
          addedCount++;
        }
      }
    }

    connectPass(hyperSynergyOnly: true);
    if (addedCount == 0 && signalBus.activeConnections.isEmpty) {
      connectPass(hyperSynergyOnly: false);
    }

    if (addedCount > 0) {
      notifyListeners();
    }
    return addedCount;
  }
}
