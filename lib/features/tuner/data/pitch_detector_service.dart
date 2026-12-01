import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:record/record.dart';
import '../../../core/audio/domain/audio_pcm_frame.dart';
import '../../../core/logging/infrastructure/studio_debug_logger.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import '../../../core/audio/infrastructure/studio_audio_input_engine.dart';
import '../domain/i_pitch_detector_service.dart';
import '../domain/instrument_acoustic_filter.dart';
import '../domain/microphone_calibration_models.dart';
import '../domain/pitch_analysis_pipeline.dart';

/// Implementación de infraestructura para la captura de micrófono y procesamiento DSP en Isolate.
/// Conecta la ingesta física al motor canónico [IStudioAudioInputEngine] en el núcleo de la aplicación,
/// ejecutando el algoritmo McLeod Pitch Method (MPM) con NSDF e interpolación parabólica en segundo plano.
class PitchDetectorService implements IPitchDetectorService {
  final IStudioAudioInputEngine _inputEngine;
  final bool _ownsInputEngine;
  StreamSubscription<AudioPcmFrame>? _audioSubscription;
  bool _isRecording = false;

  Isolate? _dspIsolate;
  ReceivePort? _fromWorkerPort;
  SendPort? _toWorkerPort;
  Completer<void>? _workerReadyCompleter;
  ReceivePort? _errorPort;
  ReceivePort? _exitPort;
  StreamSubscription<dynamic>? _errorSubscription;
  StreamSubscription<dynamic>? _exitSubscription;

  Object? _lastCaptureError;
  int _isolateRestartCount = 0;
  int _startGeneration = 0;
  int _activeSampleRate = 44100;
  bool _isStarting = false;
  bool _isStopping = false;
  bool _isRestartingWorker = false;
  final Duration _handshakeTimeout;
  final void Function(SendPort)? _workerEntryPointOverride;
  static const int _maxIsolateRestarts = 3;

  @override
  Object? get lastCaptureError => _lastCaptureError;

  /// Frecuencia de muestreo efectiva (Hz) con la que se alimenta al worker DSP.
  /// Es la entregada por la plataforma, no necesariamente la solicitada.
  int get effectiveSampleRate => _activeSampleRate;

  @override
  void Function(Object error, StackTrace? stackTrace)? onCaptureError;

  MicrophoneCalibrationProfile _activeProfile =
      const MicrophoneCalibrationProfile();
  InstrumentAcousticFilterConfig _activeInstrumentFilter =
      InstrumentAcousticFilterConfig.universal();
  String _selectedDeviceId = '';

  PitchDetectorService({
    AudioRecorder? audioRecorder,
    AudioRecorder Function()? recorderFactory,
    IStudioAudioInputEngine? inputEngine,
    bool disablePlatformPlugin = false,
    Duration handshakeTimeout = const Duration(seconds: 3),
    void Function(SendPort)? workerEntryPointOverride,
  }) : _ownsInputEngine = inputEngine == null,
       _handshakeTimeout = handshakeTimeout,
       _workerEntryPointOverride = workerEntryPointOverride,
       _inputEngine =
           inputEngine ??
           (disablePlatformPlugin
               ? MemoryStudioAudioInputEngine()
               : StudioAudioInputEngine(
                   injectedRecorder: audioRecorder,
                   recorderFactory: recorderFactory,
                   disablePlatformPlugin: disablePlatformPlugin,
                 ));

  @override
  void Function(double)? onPitchDetected;

  @override
  void Function(double)? onClarityDetected;

  @override
  void Function(List<double>)? onAudioWindowCaptured;

  @override
  void Function(double)? onRmsLevelChanged;

  MicrophoneCalibrationProfile get activeProfile => _activeProfile;
  InstrumentAcousticFilterConfig get activeInstrumentFilter =>
      _activeInstrumentFilter;
  String get selectedDeviceId => _selectedDeviceId;

  Future<void> _startDspWorker({required int generation}) async {
    final fromWorkerPort = ReceivePort();
    final readyCompleter = Completer<void>();
    final errorPort = ReceivePort();
    final exitPort = ReceivePort();

    _fromWorkerPort = fromWorkerPort;
    _workerReadyCompleter = readyCompleter;
    _errorPort = errorPort;
    _exitPort = exitPort;

    try {
      _dspIsolate = await Isolate.spawn(
        _workerEntryPointOverride ?? _dspWorkerEntryPoint,
        fromWorkerPort.sendPort,
        onError: errorPort.sendPort,
        onExit: exitPort.sendPort,
      );
    } catch (e) {
      _cleanupWorkerPorts();
      rethrow;
    }

    if (generation != _startGeneration) {
      _cleanupWorkerPorts();
      _dspIsolate?.kill(priority: Isolate.immediate);
      _dspIsolate = null;
      return;
    }

    _errorSubscription = errorPort.listen((dynamic errorData) {
      if (_isStopping || generation != _startGeneration) return;
      final Object err = errorData is List && errorData.isNotEmpty
          ? (errorData[0] as Object? ?? 'Unknown DSP Isolate error')
          : (errorData as Object? ?? 'Unknown DSP Isolate error');
      final StackTrace? st = errorData is List && errorData.length > 1
          ? StackTrace.fromString(errorData[1].toString())
          : null;
      _lastCaptureError = err;
      onCaptureError?.call(err, st);
      StudioDebugLogger.instance.warning(
        'PitchDetectorService',
        'DSP Isolate reported error: $err',
        error: err,
        stackTrace: st,
      );
      _handleIsolateCrash(generation: generation);
    });

    _exitSubscription = exitPort.listen((_) {
      if (_isStopping || generation != _startGeneration) return;
      StudioDebugLogger.instance.warning(
        'PitchDetectorService',
        'DSP Isolate exited unexpectedly.',
      );
      _handleIsolateCrash(generation: generation);
    });

    fromWorkerPort.listen((message) {
      if (generation != _startGeneration) return;
      if (message is SendPort) {
        _toWorkerPort = message;
        _toWorkerPort!.send(_activeProfile);
        _toWorkerPort!.send(_activeInstrumentFilter);
        // Tras un reinicio del worker por caida, `_activeSampleRate` ya contiene
        // la frecuencia efectiva vigente (no la solicitada originalmente).
        _toWorkerPort!.send(_activeSampleRate);
        if (!readyCompleter.isCompleted) {
          readyCompleter.complete();
        }
      } else if (message is double) {
        onPitchDetected?.call(message);
      } else if (message is Map<String, dynamic>) {
        if (message.containsKey('rms') && onRmsLevelChanged != null) {
          onRmsLevelChanged!(message['rms'] as double);
        }
        if (message.containsKey('clarity') && onClarityDetected != null) {
          onClarityDetected!(message['clarity'] as double);
        }
        if (message.containsKey('window') && onAudioWindowCaptured != null) {
          onAudioWindowCaptured!(_decodeWindowPayload(message['window']));
        }
        if (message.containsKey('pitch') && onPitchDetected != null) {
          onPitchDetected!(message['pitch'] as double);
        }
      }
    });

    await readyCompleter.future.timeout(
      _handshakeTimeout,
      onTimeout: () => throw TimeoutException(
        'DSP Isolate handshake timed out',
        _handshakeTimeout,
      ),
    );
  }

  void _cleanupWorkerPorts() {
    final pendingCompleter = _workerReadyCompleter;
    _workerReadyCompleter = null;
    if (pendingCompleter != null && !pendingCompleter.isCompleted) {
      pendingCompleter.complete();
    }
    unawaited(_errorSubscription?.cancel());
    _errorSubscription = null;
    unawaited(_exitSubscription?.cancel());
    _exitSubscription = null;
    _errorPort?.close();
    _errorPort = null;
    _exitPort?.close();
    _exitPort = null;
    _fromWorkerPort?.close();
    _fromWorkerPort = null;
    _toWorkerPort = null;
  }

  void _handleIsolateCrash({required int generation}) {
    if (_isStopping ||
        _isRestartingWorker ||
        !_isRecording ||
        generation != _startGeneration) {
      return;
    }
    if (_isolateRestartCount >= _maxIsolateRestarts) {
      final err = StateError(
        'Max DSP Isolate restart limit ($_maxIsolateRestarts) reached',
      );
      _lastCaptureError = err;
      onCaptureError?.call(err, null);
      unawaited(stopRecording());
      return;
    }
    _isRestartingWorker = true;
    _isolateRestartCount++;
    StudioDebugLogger.instance.warning(
      'PitchDetectorService',
      'Restarting crashed DSP Isolate (attempt $_isolateRestartCount)...',
    );

    _cleanupWorkerPorts();
    _dspIsolate?.kill(priority: Isolate.immediate);
    _dspIsolate = null;

    unawaited(
      _startDspWorker(generation: generation)
          .then((_) {
            _isRestartingWorker = false;
          })
          .catchError((Object e, StackTrace st) {
            _isRestartingWorker = false;
            if (generation != _startGeneration) return;
            _lastCaptureError = e;
            onCaptureError?.call(e, st);
            unawaited(stopRecording());
          }),
    );
  }

  /// Convierte la ventana de telemetria recibida del worker en una lista de
  /// `double`. El camino normal es [TransferableTypedData] (una sola copia, en
  /// el worker; aqui se materializa sin copiar). Una lista simple se acepta
  /// por compatibilidad con workers de prueba.
  static List<double> _decodeWindowPayload(Object? payload) {
    if (payload is TransferableTypedData) {
      return payload.materialize().asFloat64List();
    }
    return List<double>.from(payload as List);
  }

  /// Punto de entrada del Isolate DSP: carcasa fina que traduce mensajes a
  /// llamadas de [PitchAnalysisPipeline] (toda la matematica y los buffers
  /// preasignados viven alli).
  ///
  /// Contrato de mensajes entrantes:
  /// - [TransferableTypedData]: bloque PCM16 (se materializa una sola vez; el
  ///   objeto transferido es de un solo uso y no se reutiliza).
  /// - `int`: frecuencia de muestreo efectiva en Hz.
  /// - [MicrophoneCalibrationProfile], [InstrumentAcousticFilterConfig].
  static void _dspWorkerEntryPoint(SendPort toMainPort) {
    final workerReceivePort = ReceivePort();
    toMainPort.send(workerReceivePort.sendPort);

    final pipeline = PitchAnalysisPipeline();

    void handlePcm(Uint8List bytes) {
      final out = pipeline.processPcm16(bytes);
      if (out == null) return;
      final pitch = out.confirmedPitchHz;
      final window = out.window;
      if (pitch != null && window != null) {
        // `fromList` copia la ventana (scratch del pipeline, reutilizable) a
        // memoria transferible: es la unica copia de la ruta de telemetria.
        toMainPort.send(<String, dynamic>{
          'pitch': pitch,
          'clarity': out.clarity,
          'window': TransferableTypedData.fromList(<TypedData>[window]),
          'rms': out.rms,
        });
      } else {
        toMainPort.send(<String, dynamic>{'rms': out.rms, 'clarity': 0.0});
      }
    }

    workerReceivePort.listen((message) {
      if (message is TransferableTypedData) {
        handlePcm(message.materialize().asUint8List());
      } else if (message is int) {
        pipeline.setSampleRate(message);
      } else if (message is MicrophoneCalibrationProfile) {
        pipeline.applyCalibrationProfile(message);
      } else if (message is InstrumentAcousticFilterConfig) {
        pipeline.applyInstrumentFilter(message);
      } else if (message is Uint8List) {
        handlePcm(message);
      } else if (message is List<int>) {
        handlePcm(Uint8List.fromList(message));
      }
    });
  }

  @override
  void updateCalibrationProfile(MicrophoneCalibrationProfile profile) {
    _activeProfile = profile;
    _toWorkerPort?.send(profile);
  }

  @override
  void setInstrumentAcousticFilter(
    InstrumentAcousticFilterConfig filterConfig,
  ) {
    _activeInstrumentFilter = filterConfig;
    _toWorkerPort?.send(filterConfig);
  }

  final Map<String, String> _deviceLabelToId = {};

  @override
  Future<List<String>> listInputDevices() async {
    try {
      final devices = await _inputEngine.listInputDevices();
      _deviceLabelToId.clear();
      return devices.map((d) {
        final display = d.label.isNotEmpty ? d.label : d.id;
        _deviceLabelToId[display] = d.id;
        return display;
      }).toList();
    } catch (e, st) {
      StudioDebugLogger.instance.warning(
        'PitchDetectorService',
        'Error enumerando dispositivos de entrada',
        error: e,
        stackTrace: st,
      );
      return [];
    }
  }

  @override
  Future<void> setInputDevice(String deviceId) async {
    final resolvedId = _deviceLabelToId[deviceId] ?? deviceId;
    _selectedDeviceId = resolvedId;
    _activeProfile = _activeProfile.copyWith(deviceId: resolvedId);
    await _inputEngine.setInputDevice(resolvedId);
  }

  @override
  Future<void> startRecording({int sampleRate = 44100}) async {
    if (_isRecording || _isStarting) return;
    _isStarting = true;
    _isStopping = false;
    _activeSampleRate = sampleRate;
    final generation = ++_startGeneration;

    try {
      _isolateRestartCount = 0;
      _lastCaptureError = null;
      await _startDspWorker(generation: generation);
      if (generation != _startGeneration) {
        return;
      }

      await _inputEngine.startCapture(sampleRate: sampleRate, bufferSize: 1024);
      if (generation != _startGeneration) {
        await _inputEngine.stopCapture();
        return;
      }

      // La plataforma pudo negociar una frecuencia distinta de la solicitada:
      // el worker debe conocerla antes del primer bloque.
      _syncWorkerSampleRate(_inputEngine.effectiveSampleRate);

      _isRecording = true;

      _audioSubscription = _inputEngine.pcmFrameStream.listen(
        (frame) {
          final port = _toWorkerPort;
          if (port == null) return;
          _syncWorkerSampleRate(frame.sampleRate);
          // `fromList` copia los bytes a memoria transferible (unica copia de
          // la ruta de entrada); el `Uint8List` del cuadro sigue siendo del
          // llamador. Cada TransferableTypedData es de un solo uso.
          port.send(
            TransferableTypedData.fromList(<TypedData>[frame.rawBytes]),
          );
        },
        onError: (Object error, StackTrace st) {
          _lastCaptureError = error;
          onCaptureError?.call(error, st);
          StudioDebugLogger.instance.warning(
            'PitchDetectorService',
            'Error en el flujo de audio de entrada',
            error: error,
            stackTrace: st,
          );
        },
      );
    } catch (e, st) {
      _lastCaptureError = e;
      onCaptureError?.call(e, st);
      StudioDebugLogger.instance.error(
        'PitchDetectorService',
        'Error al inicializar microfono y DSP Isolate',
        error: e,
        stackTrace: st,
      );
      _isRecording = false;
      await stopRecording();
      rethrow;
    } finally {
      if (generation == _startGeneration) {
        _isStarting = false;
      }
    }
  }

  /// Registra la frecuencia efectiva [rate] y, si cambio, la reenvia al worker
  /// (el orden de mensajes por SendPort garantiza que llegue antes del bloque
  /// siguiente).
  void _syncWorkerSampleRate(int rate) {
    if (rate <= 0 || rate == _activeSampleRate) return;
    _activeSampleRate = rate;
    _toWorkerPort?.send(rate);
  }

  /// Libera los recursos de captura y finaliza el Isolate DSP.
  Future<void> dispose() async {
    await stopRecording();
    if (_ownsInputEngine) {
      _inputEngine.dispose();
    }
  }

  @override
  Future<void> stopRecording() async {
    _isStopping = true;
    _isStarting = false;
    _isRestartingWorker = false;
    _startGeneration++;

    await _audioSubscription?.cancel();
    _audioSubscription = null;

    if (_isRecording || _inputEngine.isCapturing) {
      _isRecording = false;
      await _inputEngine.stopCapture();
    }

    _cleanupWorkerPorts();

    _dspIsolate?.kill(priority: Isolate.immediate);
    _dspIsolate = null;
    _isStopping = false;
  }
}
