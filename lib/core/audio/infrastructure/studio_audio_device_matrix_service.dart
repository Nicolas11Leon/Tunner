import 'dart:async';
import 'dart:math' as math;
import '../../domain/i_studio_listenable.dart';
import '../../logging/domain/i_studio_logger.dart';
import '../domain/audio_device_entity.dart';
import '../domain/audio_device_matrix_entity.dart';
import '../domain/i_studio_audio_device_matrix_service.dart';
import '../domain/i_studio_audio_engine.dart';
import '../domain/i_studio_audio_hardware_persistence_service.dart';
import '../domain/i_studio_audio_input_engine.dart';
import '../domain/i_studio_master_capture_service.dart';
import '../domain/studio_master_audio_mixer.dart';
import '../domain/studio_master_biquad_filter.dart';
import '../domain/studio_master_dynamics_processor.dart';
import 'studio_master_capture_service.dart';

/// Servicio de infraestructura que gestiona la matriz de enrutamiento de dispositivos,
/// la cadena de masterización DSP y la captura de audio en vivo de Tunner Studio.
class StudioAudioDeviceMatrixService
    with StudioPureNotifierMixin
    implements IStudioAudioDeviceMatrixService {
  final IStudioAudioEngine _outputEngine;
  final IStudioAudioInputEngine _inputEngine;
  final IStudioAudioHardwarePersistenceService? _persistenceService;
  final IStudioMasterCaptureService _captureService;
  final IStudioLogger _logger;
  final bool _headless;

  AudioDeviceMatrixEntity _matrix;
  StudioStereoLevelMeterData _masterMeterData = StudioStereoLevelMeterData.zero;

  // Cadena DSP de Masterización
  late StudioMasterBiquadFilter _filterLow;
  late StudioMasterBiquadFilter _filterMid;
  late StudioMasterBiquadFilter _filterHigh;
  late StudioMasterDynamicsProcessor _dynamicsProcessor;

  Timer? _vuMeterSimulationTimer;
  bool _isDisposed = false;
  final StreamController<StudioStereoLevelMeterData> _meterController =
      StreamController<StudioStereoLevelMeterData>.broadcast();

  StudioAudioDeviceMatrixService({
    required IStudioAudioEngine outputEngine,
    required IStudioAudioInputEngine inputEngine,
    IStudioAudioHardwarePersistenceService? persistenceService,
    IStudioMasterCaptureService? captureService,
    AudioDeviceMatrixEntity? initialMatrix,
    IStudioLogger logger = const NoOpStudioLogger(),
    bool headless = false,
  }) : _outputEngine = outputEngine,
       _inputEngine = inputEngine,
       _persistenceService = persistenceService,
       _captureService =
           captureService ?? StudioMasterCaptureService(logger: logger),
       _logger = logger,
       _headless = headless,
       _matrix =
           initialMatrix ?? AudioDeviceMatrixEntity.defaultConfiguration() {
    _initDspChain();
    unawaited(_initHardwareEndpoints());
  }

  /// Indica si el servicio opera en modo headless sin bucles visuales de vúmetro.
  bool get isHeadless => _headless;

  /// Indica si el temporizador del vúmetro está activo procesando balística.
  bool get isVuMeterActive =>
      _vuMeterSimulationTimer != null && _vuMeterSimulationTimer!.isActive;

  @override
  AudioDeviceMatrixEntity get matrix => _matrix;
  @override
  StudioStereoLevelMeterData get masterMeterData => _masterMeterData;
  @override
  Stream<StudioStereoLevelMeterData> get masterMeterStream =>
      _meterController.stream;

  @override
  IStudioAudioEngine get outputEngine => _outputEngine;
  @override
  IStudioAudioInputEngine get inputEngine => _inputEngine;
  @override
  IStudioAudioHardwarePersistenceService? get persistenceService =>
      _persistenceService;
  @override
  IStudioMasterCaptureService get captureService => _captureService;

  @override
  StudioMasterBiquadFilter get filterLow => _filterLow;
  @override
  StudioMasterBiquadFilter get filterMid => _filterMid;
  @override
  StudioMasterBiquadFilter get filterHigh => _filterHigh;
  @override
  StudioMasterDynamicsProcessor get dynamicsProcessor => _dynamicsProcessor;

  void _initDspChain() {
    _filterLow = StudioMasterBiquadFilter.lowShelf(
      frequency: 100.0,
      gainDb: _matrix.eqLowDb,
      sampleRate: _matrix.sampleRate,
    );
    _filterMid = StudioMasterBiquadFilter.peaking(
      frequency: 1000.0,
      gainDb: _matrix.eqMidDb,
      q: 1.0,
      sampleRate: _matrix.sampleRate,
    );
    _filterHigh = StudioMasterBiquadFilter.highShelf(
      frequency: 8000.0,
      gainDb: _matrix.eqHighDb,
      sampleRate: _matrix.sampleRate,
    );
    _dynamicsProcessor = StudioMasterDynamicsProcessor(
      thresholdDb: _matrix.compThresholdDb,
      ratio: _matrix.compRatio,
      sampleRate: _matrix.sampleRate,
    );
  }

  Future<void> _initHardwareEndpoints() async {
    try {
      final persistence = _persistenceService;
      if (persistence != null) {
        final saved = await persistence.loadMatrix();
        _matrix = _matrix.copyWith(
          bufferSize: saved.bufferSize,
          sampleRate: saved.sampleRate,
          masterGain: saved.masterGain,
          isMuted: saved.isMuted,
          isDimmed: saved.isDimmed,
          isMono: saved.isMono,
          channelRoutings: saved.channelRoutings,
          activeInputDevice: saved.activeInputDevice,
          activeOutputDevice: saved.activeOutputDevice,
          cueOutputDevice: saved.cueOutputDevice,
          eqLowDb: saved.eqLowDb,
          eqMidDb: saved.eqMidDb,
          eqHighDb: saved.eqHighDb,
          isEqBypassed: saved.isEqBypassed,
          compThresholdDb: saved.compThresholdDb,
          compRatio: saved.compRatio,
          isCompBypassed: saved.isCompBypassed,
        );
        _initDspChain();
        _applyMasterGainToOutputs();
      }

      final inputDevices = await _inputEngine.listInputDevices();
      final outputDevices = _getAvailableOutputs();

      AudioDeviceEntity activeIn = _matrix.activeInputDevice;
      if (inputDevices.isNotEmpty) {
        activeIn = inputDevices.firstWhere(
          (d) => d.id == _matrix.activeInputDevice.id,
          orElse: () => inputDevices.first,
        );
      }

      AudioDeviceEntity activeOut = _matrix.activeOutputDevice;
      if (outputDevices.isNotEmpty) {
        activeOut = outputDevices.firstWhere(
          (d) => d.id == _matrix.activeOutputDevice.id,
          orElse: () => outputDevices.first,
        );
      }

      _matrix = _matrix.copyWith(
        availableInputs: inputDevices.isNotEmpty
            ? inputDevices
            : [AudioDeviceEntity.systemDefault()],
        availableOutputs: outputDevices,
        activeInputDevice: activeIn,
        activeOutputDevice: activeOut,
      );
      notifyListeners();
    } catch (e) {
      _logger.warning(
        'StudioAudioDeviceMatrixService',
        'Error inicializando endpoints de audio de hardware: $e',
      );
    }
  }

  List<AudioDeviceEntity> _getAvailableOutputs() {
    return [
      AudioDeviceEntity.defaultOutput(),
      AudioDeviceEntity.cueHeadphones(),
      const AudioDeviceEntity(
        id: 'external_dac_usb',
        label: 'Interfaz USB / DAC Externo',
        direction: AudioDeviceDirection.output,
        channels: 2,
        supportedSampleRates: [44100, 48000, 96000],
      ),
    ];
  }

  void _persistState() {
    unawaited(_persistenceService?.saveMatrix(_matrix));
  }

  /// Conmuta el dispositivo físico de captura de audio (Micrófono / Entrada de línea).
  @override
  Future<void> selectInputDevice(String deviceId) async {
    final dev = _matrix.availableInputs.firstWhere(
      (d) => d.id == deviceId,
      orElse: () => AudioDeviceEntity(
        id: deviceId,
        label: 'Dispositivo $deviceId',
        direction: AudioDeviceDirection.input,
      ),
    );

    await _inputEngine.setInputDevice(deviceId);
    _matrix = _matrix.copyWith(activeInputDevice: dev);
    _persistState();
    notifyListeners();
  }

  /// Conmuta el dispositivo físico de salida de audio (Monitores / Auriculares / DAC).
  @override
  Future<void> selectOutputDevice(String deviceId) async {
    final dev = _matrix.availableOutputs.firstWhere(
      (d) => d.id == deviceId,
      orElse: () => AudioDeviceEntity(
        id: deviceId,
        label: 'Dispositivo $deviceId',
        direction: AudioDeviceDirection.output,
      ),
    );

    _matrix = _matrix.copyWith(activeOutputDevice: dev);
    _persistState();
    notifyListeners();
  }

  /// Ajusta la ganancia lineal del bus maestro (0.0 a 1.5).
  @override
  void setMasterGain(double gain) {
    final clamped = gain.clamp(0.0, 1.5);
    _matrix = _matrix.copyWith(masterGain: clamped);
    _applyMasterGainToOutputs();
    _persistState();
    notifyListeners();
  }

  /// Ajusta la ganancia maestra en decibelios (dB).
  @override
  void setMasterGainDb(double db) {
    final linear = StudioMasterAudioMixer.linearGainFromDb(db);
    setMasterGain(linear);
  }

  /// Conmuta el estado de silenciado instantáneo (Mute).
  @override
  void toggleMute() {
    _matrix = _matrix.copyWith(isMuted: !_matrix.isMuted);
    _applyMasterGainToOutputs();
    _persistState();
    notifyListeners();
  }

  /// Conmuta la atenuación de escucha de referencia de -20 dB (DIM).
  @override
  void toggleDim() {
    _matrix = _matrix.copyWith(isDimmed: !_matrix.isDimmed);
    _applyMasterGainToOutputs();
    _persistState();
    notifyListeners();
  }

  /// Conmuta el colapso de fase monoaural (MONO).
  @override
  void toggleMono() {
    _matrix = _matrix.copyWith(isMono: !_matrix.isMono);
    _persistState();
    notifyListeners();
  }

  /// Configura el tamaño del búfer de audio (128, 256, 512, 1024 muestras).
  @override
  void setBufferSize(int bufferSize) {
    final validSize = [128, 256, 512, 1024].contains(bufferSize)
        ? bufferSize
        : 512;
    _matrix = _matrix.copyWith(bufferSize: validSize);
    _persistState();
    notifyListeners();
  }

  /// Restaura de forma atómica una configuración completa de matriz de audio.
  @override
  void restoreMatrix(AudioDeviceMatrixEntity newMatrix) {
    _matrix = newMatrix;
    _initDspChain();
    _applyMasterGainToOutputs();
    _persistState();
    notifyListeners();
  }

  /// Asigna un canal virtual a un bus de destino ('master', 'cue' o 'mute').
  @override
  void setChannelRouting(String channelId, String destinationBus) {
    final currentRoutings = Map<String, String>.from(_matrix.channelRoutings);
    currentRoutings[channelId] = destinationBus;
    _matrix = _matrix.copyWith(channelRoutings: currentRoutings);
    _applyMasterGainToOutputs();
    _persistState();
    notifyListeners();
  }

  /// Ajusta la ganancia de graves del ecualizador maestro en dB (Low Shelf a 100 Hz, -12 a +12 dB).
  @override
  void setEqLow(double db) {
    final clamped = db.clamp(-12.0, 12.0);
    _matrix = _matrix.copyWith(eqLowDb: clamped);
    _filterLow.updateParameters(
      frequency: 100.0,
      gainDb: clamped,
      sampleRate: _matrix.sampleRate,
    );
    _persistState();
    notifyListeners();
  }

  /// Ajusta la ganancia de medios del ecualizador maestro en dB (Peaking Bell a 1 kHz, -12 a +12 dB).
  @override
  void setEqMid(double db) {
    final clamped = db.clamp(-12.0, 12.0);
    _matrix = _matrix.copyWith(eqMidDb: clamped);
    _filterMid.updateParameters(
      frequency: 1000.0,
      gainDb: clamped,
      q: 1.0,
      sampleRate: _matrix.sampleRate,
    );
    _persistState();
    notifyListeners();
  }

  /// Ajusta la ganancia de agudos del ecualizador maestro en dB (High Shelf a 8 kHz, -12 a +12 dB).
  @override
  void setEqHigh(double db) {
    final clamped = db.clamp(-12.0, 12.0);
    _matrix = _matrix.copyWith(eqHighDb: clamped);
    _filterHigh.updateParameters(
      frequency: 8000.0,
      gainDb: clamped,
      sampleRate: _matrix.sampleRate,
    );
    _persistState();
    notifyListeners();
  }

  /// Alterna el bypass del ecualizador maestro.
  @override
  void toggleEqBypass() {
    _matrix = _matrix.copyWith(isEqBypassed: !_matrix.isEqBypassed);
    _persistState();
    notifyListeners();
  }

  /// Ajusta el umbral del compresor de masterización en dB (-30 a 0 dB).
  @override
  void setCompThreshold(double db) {
    final clamped = db.clamp(-30.0, 0.0);
    _matrix = _matrix.copyWith(compThresholdDb: clamped);
    _dynamicsProcessor = StudioMasterDynamicsProcessor(
      thresholdDb: clamped,
      ratio: _matrix.compRatio,
      sampleRate: _matrix.sampleRate,
    );
    _persistState();
    notifyListeners();
  }

  /// Ajusta la relación de compresión (Ratio 1:1 a 20:1).
  @override
  void setCompRatio(double ratio) {
    final clamped = ratio.clamp(1.0, 20.0);
    _matrix = _matrix.copyWith(compRatio: clamped);
    _dynamicsProcessor = StudioMasterDynamicsProcessor(
      thresholdDb: _matrix.compThresholdDb,
      ratio: clamped,
      sampleRate: _matrix.sampleRate,
    );
    _persistState();
    notifyListeners();
  }

  /// Alterna el bypass del compresor maestro.
  @override
  void toggleCompBypass() {
    _matrix = _matrix.copyWith(isCompBypassed: !_matrix.isCompBypassed);
    _persistState();
    notifyListeners();
  }

  /// Inicia la captura maestra en vivo a un archivo WAV PCM.
  @override
  Future<void> startMasterRecording(String destinationPath) async {
    await _captureService.startCapture(
      destinationPath: destinationPath,
      sampleRate: _matrix.sampleRate,
      channels: 2,
    );
    _matrix = _matrix.copyWith(isMasterRecording: true);
    if (!isVuMeterActive) {
      _startMeterLoop();
    }
    notifyListeners();
  }

  /// Detiene la captura maestra en vivo y finaliza el archivo WAV.
  @override
  Future<String?> stopMasterRecording() async {
    final path = await _captureService.stopCapture();
    _matrix = _matrix.copyWith(isMasterRecording: false);
    _stopMeterLoopIfIdle();
    notifyListeners();
    return path;
  }

  /// Libera el temporizador del vúmetro al detener la grabación si no hay señal.
  /// Sin esta comprobación el bucle de 33 ms sobrevive a la parada hasta su
  /// siguiente tick, dejando un temporizador huérfano sin propósito.
  void _stopMeterLoopIfIdle() {
    if (_matrix.isMasterRecording) return;
    if (_masterMeterData.leftRms > 0.0001 ||
        _masterMeterData.rightRms > 0.0001) {
      return;
    }
    if (_masterMeterData != StudioStereoLevelMeterData.zero) {
      _masterMeterData = StudioStereoLevelMeterData.zero;
      if (!_meterController.isClosed) {
        _meterController.add(_masterMeterData);
      }
    }
    _vuMeterSimulationTimer?.cancel();
    _vuMeterSimulationTimer = null;
  }

  void _applyMasterGainToOutputs() {
    final effGain = _matrix.effectiveMasterGain;
    for (final channelId in _matrix.channelRoutings.keys) {
      final routing = _matrix.channelRoutings[channelId] ?? 'master';
      final ch = _outputEngine.getChannel(channelId);
      if (routing == 'mute') {
        unawaited(ch.setVolume(0.0));
      } else if (routing == 'cue') {
        unawaited(ch.setVolume(0.85));
      } else {
        unawaited(ch.setVolume((1.0 * effGain).clamp(0.0, 1.0)));
      }
    }
  }

  @override
  void processMasterStereoSamples(List<double> left, List<double> right) {
    if (left.isEmpty && right.isEmpty) return;

    final length = left.length > right.length ? left.length : right.length;
    final processedLeft = List<double>.filled(length, 0.0);
    final processedRight = List<double>.filled(length, 0.0);

    final isMuted = _matrix.isMuted;
    final isMono = _matrix.isMono;
    final effectiveGain = _matrix.effectiveMasterGain;

    if (!isMuted && effectiveGain > 0.0001) {
      for (int i = 0; i < length; i++) {
        var l = i < left.length ? left[i] : 0.0;
        var r = i < right.length ? right[i] : 0.0;

        // 1. Colapso monoaural si corresponde
        if (isMono) {
          final mono = 0.5 * (l + r);
          l = mono;
          r = mono;
        }

        // 2. Ecualización maestra si no está en bypass
        if (!_matrix.isEqBypassed) {
          final eq1 = _filterLow.processStereoSample(l, r);
          final eq2 = _filterMid.processStereoSample(eq1.$1, eq1.$2);
          final eq3 = _filterHigh.processStereoSample(eq2.$1, eq2.$2);
          l = eq3.$1;
          r = eq3.$2;
        }

        // 3. Dinámica maestra (Compresor/Limitador)
        if (!_matrix.isCompBypassed) {
          final comp = _dynamicsProcessor.processStereoSample(l, r);
          l = comp.$1;
          r = comp.$2;
        }

        // 4. Ganancia efectiva
        l *= effectiveGain;
        r *= effectiveGain;

        processedLeft[i] = l;
        processedRight[i] = r;
      }
    }

    // 5. Medición acústica real de RMS y Peak
    double sumSqL = 0.0;
    double sumSqR = 0.0;
    double peakL = 0.0;
    double peakR = 0.0;

    for (int i = 0; i < length; i++) {
      final absL = processedLeft[i].abs();
      final absR = processedRight[i].abs();
      sumSqL += absL * absL;
      sumSqR += absR * absR;
      if (absL > peakL) peakL = absL;
      if (absR > peakR) peakR = absR;
    }

    final rmsL = length > 0 ? math.sqrt(sumSqL / length) : 0.0;
    final rmsR = length > 0 ? math.sqrt(sumSqR / length) : 0.0;

    final peakDbL = StudioMasterAudioMixer.dbFromLinearGain(peakL);
    final peakDbR = StudioMasterAudioMixer.dbFromLinearGain(peakR);
    final grDb = _matrix.isCompBypassed
        ? 0.0
        : _dynamicsProcessor.currentGainReductionDb;

    _masterMeterData = StudioStereoLevelMeterData(
      leftRms: rmsL,
      rightRms: rmsR,
      leftPeakDb: peakDbL,
      rightPeakDb: peakDbR,
      isClipping:
          peakDbL >= StudioMasterAudioMixer.clippingThresholdDb ||
          peakDbR >= StudioMasterAudioMixer.clippingThresholdDb,
      gainReductionDb: grDb,
    );

    if (!_meterController.isClosed) {
      _meterController.add(_masterMeterData);
    }

    if ((rmsL > 0.0001 || rmsR > 0.0001 || _matrix.isMasterRecording) &&
        !isVuMeterActive) {
      _startMeterLoop();
    }

    // 6. Volcado hacia grabación maestra activa
    if (_matrix.isMasterRecording) {
      _captureService.appendStereoSamples(processedLeft, processedRight);
    }
  }

  void _startMeterLoop() {
    if (isVuMeterActive || _isDisposed) return;
    // Bucle de balística a ~30 FPS (33 ms) para atenuación exponencial natural en reposo (Release Decay)
    _vuMeterSimulationTimer = Timer.periodic(const Duration(milliseconds: 33), (
      _,
    ) {
      if (_meterController.isClosed || _isDisposed) {
        _vuMeterSimulationTimer?.cancel();
        _vuMeterSimulationTimer = null;
        return;
      }

      if (_masterMeterData.leftRms <= 0.0001 &&
          _masterMeterData.rightRms <= 0.0001 &&
          !_matrix.isMasterRecording) {
        if (_masterMeterData != StudioStereoLevelMeterData.zero) {
          _masterMeterData = StudioStereoLevelMeterData.zero;
          _meterController.add(_masterMeterData);
        }
        _vuMeterSimulationTimer?.cancel();
        _vuMeterSimulationTimer = null;
        return;
      }

      // Caída exponencial suave (factor 0.85 por ciclo ~20 dB/s)
      const decay = 0.85;
      final decayedRmsL = _masterMeterData.leftRms * decay;
      final decayedRmsR = _masterMeterData.rightRms * decay;
      final decayedPeakDbL = _masterMeterData.leftPeakDb <= -90.0
          ? -96.0
          : _masterMeterData.leftPeakDb - 1.5;
      final decayedPeakDbR = _masterMeterData.rightPeakDb <= -90.0
          ? -96.0
          : _masterMeterData.rightPeakDb - 1.5;

      _masterMeterData = StudioStereoLevelMeterData(
        leftRms: decayedRmsL < 0.0001 ? 0.0 : decayedRmsL,
        rightRms: decayedRmsR < 0.0001 ? 0.0 : decayedRmsR,
        leftPeakDb: decayedPeakDbL < -96.0 ? -96.0 : decayedPeakDbL,
        rightPeakDb: decayedPeakDbR < -96.0 ? -96.0 : decayedPeakDbR,
        isClipping: false,
        gainReductionDb: _matrix.isCompBypassed
            ? 0.0
            : _dynamicsProcessor.currentGainReductionDb,
      );
      _meterController.add(_masterMeterData);
    });
  }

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
    _vuMeterSimulationTimer?.cancel();
    _vuMeterSimulationTimer = null;
    unawaited(_meterController.close());
    _captureService.dispose();
    super.dispose();
  }
}
