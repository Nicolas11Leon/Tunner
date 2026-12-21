import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/audio/domain/audio_pcm_frame.dart';
import '../../../core/audio/domain/i_studio_audio_engine.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/channels/domain/i_studio_patchbay_routing_service.dart';
import '../../../core/channels/domain/studio_modular_plug.dart';
import '../../../core/channels/domain/studio_plug_type.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../../drone/domain/harmonic_drone_config.dart';
import '../../vocal_autotune/domain/autotune_config_entity.dart';
import '../../instrument/domain/instrument_customization_profile.dart';
import '../../instrument/domain/universal_instrument_definition.dart';
import '../../project_format/domain/patchbay_routing_connection.dart';
import '../../project_format/domain/project_storage_repository.dart';
import '../../project_format/domain/tunner_project_package.dart';
import '../../project_format/domain/tunner_tool_preset.dart';
import '../../../core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import '../../tuner/presentation/tuner_viewmodel.dart';
import '../../vocal_autotune/domain/i_vocal_autotune_worker.dart';
import '../domain/atomic_signal_event.dart';
import '../domain/interoperable_module_node.dart';
import '../domain/module_connection.dart';
import '../domain/port_id.dart';
import '../domain/rack_module_entity.dart';
import '../domain/signal_bus.dart';
import '../domain/signal_type.dart';
import '../domain/synergy_policy_engine.dart';

part 'modular_rack_viewmodel_signals.dart';
part 'modular_rack_viewmodel_modules.dart';
part 'modular_rack_viewmodel_projects.dart';

/// Implementacion atomica de un nodo del rack conectable al bus de senales.
class StandardRackNode implements InteroperableModuleNode {
  @override
  final String nodeId;

  @override
  final RackModuleType moduleType;

  final ModularRackViewModel _parentVm;

  final Set<SignalType> _acceptedTypes;

  /// Ultimo evento de senal recibido por este nodo.
  AtomicSignalEvent? lastReceivedEvent;

  /// Telemetria verificable del procesamiento activo por tipo de evento.
  int processedEventsCount = 0;
  TransportCommand? lastTransportCommand;
  double? lastCalibratedA4Hz;
  String? lastTemperamentName;
  double? lastClockBpm;
  int? lastClockTickIndex;
  double? lastPitchHz;
  String? lastPitchNoteName;
  double? lastPitchAmplitude;
  double? lastPcmRms;
  List<double>? lastPcmSamples;
  List<double>? lastAutoTunedPcmSamples;
  Future<void>? pendingAutoTune;
  List<double>? lastSpectralMagnitudes;

  StandardRackNode({
    required this.nodeId,
    required this.moduleType,
    required ModularRackViewModel parentVm,
    required Set<SignalType> acceptedTypes,
  }) : _parentVm = parentVm,
       _acceptedTypes = acceptedTypes;

  @override
  bool get isProcessingActive {
    for (final module in _parentVm._activeModules) {
      if (module.moduleId == nodeId) return module.isPoweredOn;
    }
    return false;
  }

  @override
  List<PortId> get declaredInputPorts {
    final mod = _parentVm.activeModules.firstWhere(
      (m) => m.moduleId == nodeId,
      orElse: () => RackModuleEntity.standard(moduleType, -1, customId: nodeId),
    );
    return mod.inputPorts;
  }

  @override
  List<PortId> get declaredOutputPorts {
    final mod = _parentVm.activeModules.firstWhere(
      (m) => m.moduleId == nodeId,
      orElse: () => RackModuleEntity.standard(moduleType, -1, customId: nodeId),
    );
    return mod.outputPorts;
  }

  @override
  Set<SignalType> get acceptedSignalTypes => _acceptedTypes;

  @override
  void onReceiveAtomicSignal(AtomicSignalEvent event) {
    if (!isProcessingActive) return;
    lastReceivedEvent = event;
    processedEventsCount++;
    _parentVm._dispatchSignalToNode(this, event);
  }
}

/// ViewModel principal del Rack de Estudio Modular y la Consola Multitarea.
/// Gobierna el ciclo de vida de los modulos, las conexiones en el SignalBus,
/// el transporte global sincronizado, el enlace con los motores de audio
/// y la emulacion del instrumento activo.
abstract class _ModularRackViewModelBase extends ChangeNotifier {
  final SignalBus signalBus = SignalBus();
  bool _isDisposed = false;
  bool _isDispatchingFromBus = false;
  final IVocalAutoTuneWorker Function()? _autoTuneWorkerFactory;
  final _autoTuneWorkers = <String, IVocalAutoTuneWorker>{};

  void _disposeAutoTuneWorker(String id) =>
      _autoTuneWorkers.remove(id)?.dispose();

  void _disposeAutoTuneWorkers() {
    for (final worker in _autoTuneWorkers.values) {
      worker.dispose();
    }
    _autoTuneWorkers.clear();
  }

  /// Modulos actualmente montados en el rack de trabajo.
  final List<RackModuleEntity> _activeModules = [];
  List<RackModuleEntity> get activeModules => List.unmodifiable(_activeModules);

  /// Instrumento musical actualmente seleccionado para la sesion.
  UniversalInstrumentDefinition _activeInstrument =
      UniversalInstrumentDefinition.classicalGuitar;
  UniversalInstrumentDefinition get activeInstrument => _activeInstrument;

  /// Perfil completo de personalizacion fisica, timbrica y microtonal.
  late InstrumentCustomizationProfile _activeCustomization =
      InstrumentCustomizationProfile.defaultFor(_activeInstrument);
  InstrumentCustomizationProfile get customization => _activeCustomization;

  /// Telemetria agregada de senales procesadas en el bus.
  double _lastProcessedBpm = 120.0;
  int _lastTickIndex = 0;
  double _lastReferenceA4Hz = 440.0;
  String _lastTemperamentName = 'equal';
  double _lastDetectedPitchHz = 0.0;
  String _lastDetectedNoteName = '--';
  double _lastPcmRms = 0.0;
  int _audioCaptureFrameCount = 0;

  double get lastProcessedBpm => _lastProcessedBpm;
  int get lastTickIndex => _lastTickIndex;
  double get lastReferenceA4Hz => _lastReferenceA4Hz;
  String get lastTemperamentName => _lastTemperamentName;
  double get lastDetectedPitchHz => _lastDetectedPitchHz;
  String get lastDetectedNoteName => _lastDetectedNoteName;
  double get lastPcmRms => _lastPcmRms;
  int get audioCaptureFrameCount => _audioCaptureFrameCount;

  /// Actualiza la personalizacion del instrumento y propaga calibracion atomica al bus.
  void updateCustomization(InstrumentCustomizationProfile profile) {
    _activeCustomization = profile;
    _activeInstrument = profile.instrument;

    signalBus.broadcastGlobalSignal(
      TuningCalibrationEvent(
        eventId: 'tune_calib_${DateTime.now().microsecondsSinceEpoch}',
        sourcePort: const PortId(
          id: 'tuning_out',
          displayName: 'Afinacion Maestra',
          ownerModuleId: 'master_console',
          signalType: SignalType.tuningCalibration,
          direction: PortDirection.output,
        ),
        timestampMicros: DateTime.now().microsecondsSinceEpoch,
        referenceA4Hz: profile.referencePitchA4,
        temperamentName: profile.temperament.name,
      ),
    );

    notifyListeners();
  }

  /// Estado de transporte global (Consola Multitarea).
  bool _isSessionRunning = false;
  bool get isSessionRunning => _isSessionRunning;

  bool _isRecording = false;
  bool get isRecording => _isRecording;

  final ProjectStorageRepository _storageRepo;
  final IPlatformFileGateway? _fileGateway;
  final IStudioAudioEngine? audioEngine;
  final IStudioAudioInputEngine? audioInputEngine;
  final IStudioPatchbayRoutingService? patchbayService;
  final IStudioLogger _logger;
  TunerViewModel? _tunerViewModel;
  StreamSubscription<AudioPcmFrame>? _audioInputSubscription;

  double _lastForwardedPitchHz = 0.0;
  String _lastForwardedNoteName = '--';
  int _lastForwardedSubTick = -1;
  double _lastForwardedRefPitch = 440.0;
  String _lastForwardedTemperament = 'equal';

  TunerViewModel? get tunerViewModel => _tunerViewModel;

  _ModularRackViewModelBase({
    ProjectStorageRepository? storageRepository,
    IPlatformFileGateway? fileGateway,
    this.audioEngine,
    this.audioInputEngine,
    this.patchbayService,
    TunerViewModel? tunerViewModel,
    IVocalAutoTuneWorker Function()? autoTuneWorkerFactory,
    IStudioLogger? logger,
  }) : _autoTuneWorkerFactory = autoTuneWorkerFactory,
       _storageRepo = storageRepository ?? const NoOpProjectStorageRepository(),
       _fileGateway = fileGateway,
       _logger = logger ?? const NoOpStudioLogger() {
    _initializeDefaultRack();
    _bindAudioInputEngine();
    if (tunerViewModel != null) {
      bindTunerViewModel(tunerViewModel);
    }
  }

  void _runWithoutBusFeedback(void Function() action) {
    if (_isDispatchingFromBus) {
      action();
      return;
    }
    _isDispatchingFromBus = true;
    try {
      action();
    } finally {
      _isDispatchingFromBus = false;
    }
  }

  void _fireAndLog(Future<void>? future, String actionName) {
    if (future == null) return;
    unawaited(
      future.catchError((Object error, StackTrace stackTrace) {
        _logger.warning(
          'ModularRackViewModel',
          'Fallo en accion asincrona $actionName: $error',
          error: error,
          stackTrace: stackTrace,
        );
      }),
    );
  }

  /// Enlaza un [TunerViewModel] con el [SignalBus] de forma bidireccional
  /// con proteccion anti-bucles de retroalimentacion.
  void bindTunerViewModel(TunerViewModel? vm) {
    if (identical(_tunerViewModel, vm)) {
      if (vm != null) {
        _syncSnapshotFromTuner(vm);
      }
      return;
    }
    _unbindTunerViewModel();
    _tunerViewModel = vm;
    if (vm != null) {
      _syncSnapshotFromTuner(vm);
      vm.addListener(_onTunerViewModelChanged);
    }
  }

  void _syncSnapshotFromTuner(TunerViewModel vm) {
    _lastForwardedPitchHz = vm.frequency;
    _lastForwardedNoteName = vm.noteName;
    _lastForwardedSubTick = vm.currentSubTick;
    _lastForwardedRefPitch = vm.referencePitch;
    _lastForwardedTemperament = vm.selectedTemperament.id;
  }

  void _unbindTunerViewModel() {
    _tunerViewModel?.removeListener(_onTunerViewModelChanged);
  }

  void _bindAudioInputEngine() {
    final input = audioInputEngine;
    if (input == null) return;
    signalBus.registerPort(ModularRackViewModel.masterAudioInputPort);
    unawaited(_audioInputSubscription?.cancel());
    _audioInputSubscription = input.pcmFrameStream.listen((frame) {
      if (_isDisposed) return;
      final samples = frame.samples.toList(growable: false);
      double sumSquares = 0.0;
      for (final s in samples) {
        sumSquares += s * s;
      }
      final rms = samples.isNotEmpty
          ? math.sqrt(sumSquares / samples.length).clamp(0.0, 1.0)
          : 0.0;

      final event = AudioPcmEvent(
        eventId: 'pcm_${frame.timestampMicros}',
        sourcePort: ModularRackViewModel.masterAudioInputPort,
        timestampMicros: frame.timestampMicros,
        samples: samples,
        sampleRate: frame.sampleRate,
        rmsLevel: rms,
      );

      final hasCustomWiring = signalBus.activeConnections.any(
        (c) => c.sourcePort == ModularRackViewModel.masterAudioInputPort,
      );
      if (hasCustomWiring) {
        signalBus.emitAtomicEvent(event);
      } else {
        signalBus.broadcastGlobalSignal(event);
      }
    });
  }

  // Library-local contracts implemented by the responsibility mixins.
  ModularRackViewModel get _rackViewModel;
  void _initializeDefaultRack();
  void _onTunerViewModelChanged();
  void _registerNodeForModule(
    RackModuleEntity module,
    Set<SignalType> acceptedTypes,
  );
  Set<SignalType> getAcceptedSignalsForType(RackModuleType type);
  void addModule(RackModuleType type);
  void _reindexModules();
  void loadProjectPackage(TunnerProjectPackage package);
  void loadPreset(String presetName);

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    unawaited(_audioInputSubscription?.cancel());
    _audioInputSubscription = null;
    _unbindTunerViewModel();
    _disposeAutoTuneWorkers();
    signalBus.dispose();
    super.dispose();
  }
}

class ModularRackViewModel extends _ModularRackViewModelBase
    with
        _ModularRackViewModelSignals,
        _ModularRackViewModelModules,
        _ModularRackViewModelProjects {
  static const PortId masterAudioInputPort = PortId(
    id: 'mic_pcm_out',
    displayName: 'Master Audio Input PCM',
    ownerModuleId: 'audio_input_engine',
    signalType: SignalType.audioPcm,
    direction: PortDirection.output,
  );

  static const PortId masterPitchOutputPort = PortId(
    id: 'tuner_pitch_out',
    displayName: 'Master Pitch Output',
    ownerModuleId: 'tuner_viewmodel',
    signalType: SignalType.pitchEvents,
    direction: PortDirection.output,
  );

  static const PortId masterClockOutputPort = PortId(
    id: 'master_clock_out',
    displayName: 'Master Clock Output',
    ownerModuleId: 'tuner_viewmodel',
    signalType: SignalType.temporalClock,
    direction: PortDirection.output,
  );

  @override
  ModularRackViewModel get _rackViewModel => this;

  ModularRackViewModel({
    super.storageRepository,
    super.fileGateway,
    super.audioEngine,
    super.audioInputEngine,
    super.patchbayService,
    super.tunerViewModel,
    super.autoTuneWorkerFactory,
    super.logger,
  });

  static RackModuleType resolveModuleType(String? rawToolId) {
    if (rawToolId == null || rawToolId.trim().isEmpty) {
      return RackModuleType.strobeTuner;
    }
    final normalized = rawToolId.trim().toLowerCase();
    for (final type in RackModuleType.values) {
      if (type.code.toLowerCase() == normalized ||
          type.name.toLowerCase() == normalized ||
          type.icon.toLowerCase() == normalized) {
        return type;
      }
    }
    if (normalized.contains('drone')) return RackModuleType.harmonicDrone;
    if (normalized.contains('metro') || normalized.contains('clock')) {
      return RackModuleType.metronome;
    }
    if (normalized.contains('chord')) return RackModuleType.chordAnalyzer;
    if (normalized.contains('spectro') || normalized.contains('acoustic')) {
      return RackModuleType.spectrogram;
    }
    if (normalized.contains('score') || normalized.contains('sheet')) {
      return RackModuleType.scoreNotation;
    }
    if (normalized.contains('auto') || normalized.contains('vocal')) {
      return RackModuleType.vocalAutoTune;
    }
    if (normalized.contains('dj')) return RackModuleType.djConsole;
    if (normalized.contains('mix') || normalized.contains('stem')) {
      return RackModuleType.stemMixer;
    }
    if (normalized.contains('rec') || normalized.contains('audio')) {
      return RackModuleType.practiceRecorder;
    }
    if (normalized.contains('lesson')) return RackModuleType.guidedLessons;
    if (normalized.contains('ear')) return RackModuleType.earTrainer;
    return RackModuleType.strobeTuner;
  }
}
