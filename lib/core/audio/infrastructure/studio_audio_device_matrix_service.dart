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

  /// Periodo del bucle de balística del vúmetro: 33 ms, es decir
  /// $f_{tick} = 1 / 0.033 \approx 30.3$ Hz. Cubre medio periodo de refresco de
  /// una pantalla de 60 Hz sin competir con el ciclo de pintado.
  static const Duration _meterTickPeriod = Duration(milliseconds: 33);

  /// Factor de caída de la amplitud RMS por tick (release exponencial):
  /// $\text{RMS}_{n+1} = 0.85\,\text{RMS}_n$. Equivale a
  /// $20\log_{10}(0.85) \approx -1.41$ dB por tick y, con 30.3 ticks por
  /// segundo, $0.85^{30.3} \approx 7.3\times10^{-3}$, es decir
  /// $\approx -42.8$ dB/s (constante de tiempo $\tau = -T / \ln 0.85 \approx
  /// 0.203$ s). Ver `docs/spikes/004_master_vu_meter_ballistics_and_loop_lifecycle.md`.
  static const double _meterRmsDecayPerTick = 0.85;

  /// Caída del pico en dB por tick, derivada del mismo factor para que RMS y
  /// pico desciendan con la misma ley: $-20\log_{10}(0.85) \approx 1.411$ dB.
  static final double _meterPeakDecayDbPerTick =
      -20.0 * (math.log(_meterRmsDecayPerTick) / math.ln10);

  /// Umbral de silencio del vúmetro: $10^{-4}$ lineal, es decir
  /// $20\log_{10}(10^{-4}) = -80$ dBFS. Por debajo de este valor el nivel es
  /// inaudible frente al ruido de cuantización de 16 bits y el bucle se detiene.
  static const double _meterSilenceThreshold = 1e-4;

  /// Suelo del pico en dBFS: $-6.02 \cdot 16 \approx -96.3$, rango dinámico
  /// teórico de 16 bits, redondeado a $-96$ como en
  /// [StudioMasterAudioMixer.dbFromLinearGain].
  static const double _meterPeakFloorDb = -96.0;

  /// Frontera bajo la cual el pico se considera ya en el suelo y se fija en
  /// [_meterPeakFloorDb] sin seguir restando decaimiento.
  static const double _meterPeakSettledDb = -90.0;

  Timer? _vuMeterSimulationTimer;
  bool _isDisposed = false;
  bool _endpointsInitialized = false;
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
      _endpointsInitialized = true;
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
    if (!_endpointsInitialized) {
      await _initHardwareEndpoints();
    }
    final idx = _matrix.availableInputs.indexWhere((d) => d.id == deviceId);
    if (idx == -1) {
      throw ArgumentError.value(
        deviceId,
        'deviceId',
        'Audio input device "$deviceId" does not exist in availableInputs.',
      );
    }
    final dev = _matrix.availableInputs[idx];

    await _inputEngine.setInputDevice(deviceId);
    _matrix = _matrix.copyWith(activeInputDevice: dev);
    _persistState();
    notifyListeners();
  }

  /// Conmuta el dispositivo físico de salida de audio (Monitores / Auriculares / DAC).
  @override
  Future<void> selectOutputDevice(String deviceId) async {
    if (!_endpointsInitialized) {
      await _initHardwareEndpoints();
    }
    final idx = _matrix.availableOutputs.indexWhere((d) => d.id == deviceId);
    if (idx == -1) {
      throw ArgumentError.value(
        deviceId,
        'deviceId',
        'Audio output device "$deviceId" does not exist in availableOutputs.',
      );
    }
    final dev = _matrix.availableOutputs[idx];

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
    // La grabación no mantiene vivo el bucle del vúmetro: éste arranca solo
    // cuando hay señal por encima de [_meterSilenceThreshold].
    _matrix = _matrix.copyWith(isMasterRecording: true);
    notifyListeners();
  }

  /// Detiene la captura maestra en vivo y finaliza el archivo WAV.
  @override
  Future<String?> stopMasterRecording() async {
    // La bandera se baja ANTES del `await`: de lo contrario
    // `processMasterStereoSamples` seguiría llamando a `appendStereoSamples`
    // mientras el servicio de captura finaliza el archivo.
    _matrix = _matrix.copyWith(isMasterRecording: false);
    notifyListeners();
    return _captureService.stopCapture();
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

    if ((rmsL > _meterSilenceThreshold || rmsR > _meterSilenceThreshold) &&
        !isVuMeterActive) {
      _startMeterLoop();
    }

    // 6. Volcado hacia grabación maestra activa
    if (_matrix.isMasterRecording) {
      _captureService.appendStereoSamples(processedLeft, processedRight);
    }
  }

  void _startMeterLoop() {
    if (_headless || isVuMeterActive || _isDisposed) return;
    // Bucle de balística a ~30 FPS para el release exponencial en reposo.
    _vuMeterSimulationTimer = Timer.periodic(_meterTickPeriod, (_) {
      if (_meterController.isClosed || _isDisposed) {
        _vuMeterSimulationTimer?.cancel();
        _vuMeterSimulationTimer = null;
        return;
      }

      if (_masterMeterData.leftRms <= _meterSilenceThreshold &&
          _masterMeterData.rightRms <= _meterSilenceThreshold) {
        if (_masterMeterData != StudioStereoLevelMeterData.zero) {
          _masterMeterData = StudioStereoLevelMeterData.zero;
          _meterController.add(_masterMeterData);
        }
        _vuMeterSimulationTimer?.cancel();
        _vuMeterSimulationTimer = null;
        return;
      }

      final decayedRmsL = _masterMeterData.leftRms * _meterRmsDecayPerTick;
      final decayedRmsR = _masterMeterData.rightRms * _meterRmsDecayPerTick;
      final decayedPeakDbL = _decayPeakDb(_masterMeterData.leftPeakDb);
      final decayedPeakDbR = _decayPeakDb(_masterMeterData.rightPeakDb);

      final next = StudioStereoLevelMeterData(
        leftRms: decayedRmsL < _meterSilenceThreshold ? 0.0 : decayedRmsL,
        rightRms: decayedRmsR < _meterSilenceThreshold ? 0.0 : decayedRmsR,
        leftPeakDb: decayedPeakDbL,
        rightPeakDb: decayedPeakDbR,
        isClipping: false,
        gainReductionDb: _matrix.isCompBypassed
            ? 0.0
            : _dynamicsProcessor.currentGainReductionDb,
      );
      // Solo se emite si la lectura cambió: evita ~30 eventos/s idénticos.
      if (next != _masterMeterData) {
        _masterMeterData = next;
        _meterController.add(_masterMeterData);
      }
    });
  }

  double _decayPeakDb(double peakDb) {
    if (peakDb <= _meterPeakSettledDb) return _meterPeakFloorDb;
    final decayed = peakDb - _meterPeakDecayDbPerTick;
    return decayed < _meterPeakFloorDb ? _meterPeakFloorDb : decayed;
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
