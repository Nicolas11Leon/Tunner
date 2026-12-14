part of 'modular_rack_viewmodel.dart';

mixin _ModularRackViewModelProjects on _ModularRackViewModelBase {
  // --- CONTROLES DE LA CONSOLA MULTITAREA ---

  /// Inicia o detiene la sesion multitarea sincronizada de todos los modulos.
  void toggleMasterSession() {
    _isSessionRunning = !_isSessionRunning;

    signalBus.broadcastGlobalSignal(
      TransportControlEvent(
        eventId: 'trans_${DateTime.now().microsecondsSinceEpoch}',
        sourcePort: const PortId(
          id: 'transport_out',
          displayName: 'Transporte Global',
          ownerModuleId: 'master_console',
          signalType: SignalType.transportControl,
          direction: PortDirection.output,
        ),
        timestampMicros: DateTime.now().microsecondsSinceEpoch,
        command: _isSessionRunning
            ? TransportCommand.play
            : TransportCommand.pause,
      ),
    );

    notifyListeners();
  }

  /// Inicia o detiene la grabacion de la sesion maestra.
  void toggleMasterRecording() {
    if (!_isSessionRunning && !_isRecording) {
      _isSessionRunning = true;
    }
    _isRecording = !_isRecording;

    signalBus.broadcastGlobalSignal(
      TransportControlEvent(
        eventId: 'trans_rec_${DateTime.now().microsecondsSinceEpoch}',
        sourcePort: const PortId(
          id: 'transport_out',
          displayName: 'Transporte Global',
          ownerModuleId: 'master_console',
          signalType: SignalType.transportControl,
          direction: PortDirection.output,
        ),
        timestampMicros: DateTime.now().microsecondsSinceEpoch,
        command: _isRecording ? TransportCommand.record : TransportCommand.stop,
      ),
    );

    notifyListeners();
  }

  /// Detiene todo el transporte global.
  void stopMasterSession() {
    _isSessionRunning = false;
    _isRecording = false;

    signalBus.broadcastGlobalSignal(
      TransportControlEvent(
        eventId: 'trans_stop_${DateTime.now().microsecondsSinceEpoch}',
        sourcePort: const PortId(
          id: 'transport_out',
          displayName: 'Transporte Global',
          ownerModuleId: 'master_console',
          signalType: SignalType.transportControl,
          direction: PortDirection.output,
        ),
        timestampMicros: DateTime.now().microsecondsSinceEpoch,
        command: TransportCommand.stop,
      ),
    );

    notifyListeners();
  }

  /// Carga un preset de sesion predeterminado.
  @override
  void loadPreset(String presetName) {
    _activeModules.clear();
    signalBus.clearRoutes();

    switch (presetName) {
      case 'calentamiento':
        addModule(RackModuleType.strobeTuner);
        addModule(RackModuleType.harmonicDrone);
        addModule(RackModuleType.metronome);
        break;

      case 'transcripcion_partitura':
        addModule(RackModuleType.strobeTuner);
        addModule(RackModuleType.scoreNotation);
        addModule(RackModuleType.metronome);
        final tuner = _activeModules[0];
        final score = _activeModules[1];
        signalBus.addConnection(
          ModuleConnection.pointToPoint(
            source: tuner.outputPorts.firstWhere(
              (p) => p.signalType == SignalType.pitchEvents,
            ),
            destination: score.inputPorts.firstWhere(
              (p) => p.signalType == SignalType.pitchEvents,
            ),
          ),
        );
        break;

      case 'produccion_vocal':
        addModule(RackModuleType.vocalAutoTune);
        addModule(RackModuleType.practiceRecorder);
        addModule(RackModuleType.spectrogram);
        final tune = _activeModules[0];
        final rec = _activeModules[1];
        signalBus.addConnection(
          ModuleConnection.pointToPoint(
            source: tune.outputPorts.firstWhere(
              (p) => p.signalType == SignalType.audioPcm,
            ),
            destination: rec.inputPorts.firstWhere(
              (p) => p.signalType == SignalType.audioPcm,
            ),
          ),
        );
        break;

      default:
        _initializeDefaultRack();
        break;
    }

    _reindexModules();
    notifyListeners();
  }

  // --- FORMATO DE PROYECTO PROPIETARIO HIPER-COMPRIMIDO (.tunner / .tnt) ---

  /// Empaqueta la sesion actual en un TunnerProjectPackage inmutable.
  TunnerProjectPackage createProjectPackage({
    String projectName = 'Mi Proyecto Tunner',
    String author = 'Tunner Artist',
    String notes = '',
  }) {
    final toolPresets = _activeModules
        .map((m) => TunnerToolPreset.fromModule(m))
        .toList();

    final connections = signalBus.activeConnections.map((c) {
      return PatchbayRoutingConnection(
        connectionId: c.connectionId,
        sourceModuleId: c.sourcePort.ownerModuleId,
        sourcePortId: c.sourcePort.id,
        destinationModuleId: c.destinationPort?.ownerModuleId,
        destinationPortId: c.destinationPort?.id,
        signalType: c.sourcePort.signalType,
        isBroadcast: c.scope == ConnectionScope.broadcast,
      );
    }).toList();

    final now = DateTime.now().microsecondsSinceEpoch;

    return TunnerProjectPackage(
      projectId: 'proj_$now',
      projectName: projectName,
      author: author,
      notes: notes,
      tools: toolPresets,
      patchConnections: connections,
      createdAtMicros: now,
      updatedAtMicros: now,
    );
  }

  /// Carga y restaura un proyecto completo, reconfigurando modulos y cableado en el SignalBus.
  @override
  void loadProjectPackage(TunnerProjectPackage package) {
    _activeModules.clear();
    signalBus.clearRoutes();

    for (int i = 0; i < package.tools.length; i++) {
      final preset = package.tools[i];
      final mod = preset.toModuleEntity(
        i,
        customId: 'mod_${preset.moduleTypeCode}_$i',
      );
      _activeModules.add(mod);
      _registerNodeForModule(mod, getAcceptedSignalsForType(mod.moduleType));
    }

    for (final conn in package.patchConnections) {
      final sourceMod = _activeModules.cast<RackModuleEntity?>().firstWhere(
        (m) => m?.moduleId == conn.sourceModuleId,
        orElse: () => null,
      );
      if (sourceMod == null) continue;

      final sourcePort = sourceMod.outputPorts.cast<PortId?>().firstWhere(
        (p) => p?.id == conn.sourcePortId,
        orElse: () => null,
      );
      if (sourcePort == null) continue;

      if (conn.isBroadcast) {
        signalBus.addConnection(ModuleConnection.broadcast(source: sourcePort));
      } else if (conn.destinationModuleId != null &&
          conn.destinationPortId != null) {
        final destMod = _activeModules.cast<RackModuleEntity?>().firstWhere(
          (m) => m?.moduleId == conn.destinationModuleId,
          orElse: () => null,
        );
        if (destMod != null) {
          final destPort = destMod.inputPorts.cast<PortId?>().firstWhere(
            (p) => p?.id == conn.destinationPortId,
            orElse: () => null,
          );
          if (destPort != null) {
            signalBus.addConnection(
              ModuleConnection.pointToPoint(
                source: sourcePort,
                destination: destPort,
              ),
            );
          }
        }
      }
    }

    _reindexModules();
    notifyListeners();
  }

  /// Exporta una herramienta especifica a un preset individual TunnerToolPreset (.tnt).
  TunnerToolPreset exportToolPreset(String moduleId) {
    final module = _activeModules.firstWhere(
      (m) => m.moduleId == moduleId,
      orElse: () => throw StateError('Modulo no encontrado: $moduleId'),
    );
    return TunnerToolPreset.fromModule(module);
  }

  /// Importa una herramienta desde un preset y la monta en el rack de trabajo.
  void importToolPreset(TunnerToolPreset preset) {
    final newOrder = _activeModules.length;
    final module = preset.toModuleEntity(
      newOrder,
      customId:
          'imported_${preset.moduleTypeCode}_${DateTime.now().microsecondsSinceEpoch}',
    );
    _activeModules.add(module);
    _registerNodeForModule(
      module,
      getAcceptedSignalsForType(module.moduleType),
    );
    notifyListeners();
  }

  /// Guarda el proyecto actual en disco con compresion binaria (.tunner).
  Future<String> saveProjectToFile({
    String? filePath,
    String? projectName,
  }) async {
    final package = createProjectPackage(
      projectName: projectName ?? 'Proyecto Tunner',
    );
    final safeName =
        projectName?.toLowerCase().replaceAll(
          RegExp(r'[^a-zA-Z0-9_\-]'),
          '_',
        ) ??
        'proyecto';
    String target;
    if (filePath != null && filePath.isNotEmpty) {
      target = filePath;
    } else {
      final docsDir = await _fileGateway?.getDocumentsDirectoryPath() ?? '';
      target = docsDir.isNotEmpty
          ? '$docsDir/$safeName.tunner'
          : '$safeName.tunner';
    }
    await _storageRepo.saveProject(target, package);
    return target;
  }

  /// Carga y descomprime un proyecto desde disco (.tunner).
  Future<void> loadProjectFromFile(String filePath) async {
    final package = await _storageRepo.loadProject(filePath);
    loadProjectPackage(package);
  }

  /// Abre el selector nativo para cargar un proyecto `.tunner`.
  Future<String?> pickAndLoadProject() async {
    final picked = await _fileGateway?.pickFile(
      allowedExtensions: const ['tunner'],
    );
    final path = picked?.path;
    if (path == null || path.isEmpty) return null;
    await loadProjectFromFile(path);
    return picked?.name ?? path;
  }

  /// Exporta una herramienta a un archivo binario comprimido (.tnt).
  Future<String> exportToolPresetToFile(
    String moduleId, [
    String? filePath,
  ]) async {
    final preset = exportToolPreset(moduleId);
    final target = filePath ?? '${moduleId}_preset.tnt';
    await _storageRepo.saveToolPreset(target, preset);
    return target;
  }

  /// Importa una herramienta desde un archivo (.tnt).
  Future<void> importToolPresetFromFile(String filePath) async {
    final preset = await _storageRepo.loadToolPreset(filePath);
    importToolPreset(preset);
  }

  /// Abre el selector nativo para importar un preset de herramienta `.tnt`.
  Future<String?> pickAndImportToolPreset() async {
    final picked = await _fileGateway?.pickFile(
      allowedExtensions: const ['tnt'],
    );
    final path = picked?.path;
    if (path == null || path.isEmpty) return null;
    await importToolPresetFromFile(path);
    return picked?.name ?? path;
  }

  @override
  void _reindexModules() {
    for (int i = 0; i < _activeModules.length; i++) {
      _activeModules[i] = _activeModules[i].copyWith(orderIndex: i);
    }
  }
}
