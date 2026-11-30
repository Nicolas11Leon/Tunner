import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:record/record.dart';
import '../../../core/audio/domain/audio_pcm_frame.dart';
import '../../../core/logging/infrastructure/studio_debug_logger.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import '../../../core/audio/infrastructure/studio_audio_input_engine.dart';
import '../domain/i_pitch_detector_service.dart';
import '../domain/mcleod_pitch_method.dart';
import '../domain/instrument_acoustic_filter.dart';
import '../domain/microphone_calibration_models.dart';
import '../domain/signal_conditioning_filter.dart';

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
  static const int _maxIsolateRestarts = 3;

  @override
  Object? get lastCaptureError => _lastCaptureError;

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
  }) : _ownsInputEngine = inputEngine == null,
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

  Future<void> _startDspWorker() async {
    _fromWorkerPort = ReceivePort();
    _workerReadyCompleter = Completer<void>();
    _errorPort = ReceivePort();
    _exitPort = ReceivePort();

    try {
      _dspIsolate = await Isolate.spawn(
        _dspWorkerEntryPoint,
        _fromWorkerPort!.sendPort,
        onError: _errorPort!.sendPort,
        onExit: _exitPort!.sendPort,
      );
    } catch (e) {
      _cleanupWorkerPorts();
      rethrow;
    }

    _errorSubscription = _errorPort!.listen((dynamic errorData) {
      final err = errorData is List && errorData.isNotEmpty
          ? errorData[0] as Object
          : errorData as Object;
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
      _handleIsolateCrash();
    });

    _exitSubscription = _exitPort!.listen((_) {
      StudioDebugLogger.instance.warning(
        'PitchDetectorService',
        'DSP Isolate exited unexpectedly.',
      );
      _handleIsolateCrash();
    });

    _fromWorkerPort!.listen((message) {
      if (message is SendPort) {
        _toWorkerPort = message;
        _toWorkerPort!.send(_activeProfile);
        _toWorkerPort!.send(_activeInstrumentFilter);
        if (!_workerReadyCompleter!.isCompleted) {
          _workerReadyCompleter!.complete();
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
          onAudioWindowCaptured!(List<double>.from(message['window'] as List));
        }
        if (message.containsKey('pitch') && onPitchDetected != null) {
          onPitchDetected!(message['pitch'] as double);
        }
      }
    });

    unawaited(
      _workerReadyCompleter!.future
          .timeout(const Duration(seconds: 3))
          .catchError((Object e, StackTrace st) {
            _lastCaptureError = e;
            onCaptureError?.call(e, st);
            unawaited(stopRecording());
            throw TimeoutException(
              'DSP Isolate handshake timed out after 3 seconds',
            );
          }),
    );
  }

  void _cleanupWorkerPorts() {
    unawaited(_errorSubscription?.cancel());
    _errorSubscription = null;
    unawaited(_exitSubscription?.cancel());
    _exitSubscription = null;
    _fromWorkerPort?.close();
    _fromWorkerPort = null;
    _toWorkerPort = null;
  }

  void _handleIsolateCrash() {
    if (!_isRecording) return;
    if (_isolateRestartCount >= _maxIsolateRestarts) {
      _lastCaptureError = StateError(
        'Max DSP Isolate restart limit ($_maxIsolateRestarts) reached',
      );
      onCaptureError?.call(_lastCaptureError!, null);
      unawaited(stopRecording());
      return;
    }
    _isolateRestartCount++;
    StudioDebugLogger.instance.warning(
      'PitchDetectorService',
      'Restarting crashed DSP Isolate (attempt $_isolateRestartCount)...',
    );

    // Clean old isolate references
    _cleanupWorkerPorts();
    _dspIsolate?.kill(priority: Isolate.immediate);
    _dspIsolate = null;

    // Respawn worker asynchronously
    unawaited(
      _startDspWorker().catchError((Object e, StackTrace st) {
        _lastCaptureError = e;
        onCaptureError?.call(e, st);
        unawaited(stopRecording());
      }),
    );
  }

  static void _dspWorkerEntryPoint(SendPort toMainPort) {
    final workerReceivePort = ReceivePort();
    toMainPort.send(workerReceivePort.sendPort);

    final filter = SignalConditioningFilter();
    final toneLockTracker = ToneLockTracker();
    var filterConfig = InstrumentAcousticFilterConfig.universal();
    McleodPitchMethod mpm = const McleodPitchMethod(minClarity: 0.65);
    double currentGain = 1.0;
    bool enableDc = true;
    int activeSampleRate = 44100;

    // Ventana deslizante de análisis: 4096 muestras a 16 bits (92.8 ms a 44.1 kHz, 85.3 ms a 48 kHz)
    // Garantiza longitud de correlación NSDF para detectar el registro más grave hasta La0 = 27.5 Hz
    const windowSizeSamples = 4096;
    final slidingFloatBuffer = Float64List(windowSizeSamples);
    int bufferFilledSamples = 0;
    int rmsThrottleCounter = 0;
    Uint8List? leftoverBytes;

    workerReceivePort.listen((message) {
      if (message is int) {
        activeSampleRate = message;
      } else if (message is MicrophoneCalibrationProfile) {
        currentGain = message.digitalGain;
        enableDc = message.enableDcBlocker;
        filter.calibratedDcOffset = message.calibratedDcOffset;
        mpm = McleodPitchMethod(
          silenceThreshold: message.noiseGateThreshold,
          minClarity: filterConfig.enabled ? filterConfig.minClarity : 0.65,
        );
        filter.reset();
        toneLockTracker.reset();
      } else if (message is InstrumentAcousticFilterConfig) {
        filterConfig = message;
        mpm = McleodPitchMethod(
          silenceThreshold: mpm.silenceThreshold,
          minClarity: filterConfig.enabled ? filterConfig.minClarity : 0.65,
        );
        toneLockTracker.reset();
      } else if (message is Uint8List || message is List<int>) {
        var incoming = message is Uint8List
            ? message
            : Uint8List.fromList(message as List<int>);
        if (incoming.isEmpty) return;

        // Protección contra bytes impares (alineación a 16 bits Little-Endian)
        if (leftoverBytes != null) {
          final merged = Uint8List(leftoverBytes!.length + incoming.length);
          merged.setRange(0, leftoverBytes!.length, leftoverBytes!);
          merged.setRange(leftoverBytes!.length, merged.length, incoming);
          incoming = merged;
          leftoverBytes = null;
        }
        if (incoming.length.isOdd) {
          leftoverBytes = Uint8List.fromList([incoming.last]);
          incoming = Uint8List.sublistView(incoming, 0, incoming.length - 1);
        }
        if (incoming.isEmpty) return;

        // Convertir y acondicionar continuamente (DC-Blocker causal y ganancia) solo las nuevas muestras
        final rawIncomingFloats = McleodPitchMethod.convertPcm16BytesToFloats(
          incoming,
        );
        final conditionedFloats = filter.conditionSamples(
          rawIncomingFloats,
          gain: currentGain,
          enableDcBlocker: enableDc,
        );

        // Procesar en saltos (hops) de 1024 muestras para que bloques grandes de SO (parecord / PipeWire)
        // alimenten múltiples cuadros consecutivos al ToneLockTracker sin perder bloqueo tonal.
        const int hopSizeSamples = 1024;
        final int totalIncoming = conditionedFloats.length;
        int offset = 0;
        Map<String, dynamic>? latestConfirmedPayload;
        double latestRms = 0.0;

        while (offset < totalIncoming) {
          final int chunkLen = math.min(hopSizeSamples, totalIncoming - offset);
          final chunkSlice = Float64List.sublistView(
            conditionedFloats,
            offset,
            offset + chunkLen,
          );
          offset += chunkLen;

          if (chunkLen >= windowSizeSamples) {
            slidingFloatBuffer.setRange(
              0,
              windowSizeSamples,
              chunkSlice,
              chunkLen - windowSizeSamples,
            );
            bufferFilledSamples = windowSizeSamples;
          } else if (bufferFilledSamples + chunkLen > windowSizeSamples) {
            final keep = windowSizeSamples - chunkLen;
            slidingFloatBuffer.setRange(0, keep, slidingFloatBuffer, chunkLen);
            slidingFloatBuffer.setRange(keep, windowSizeSamples, chunkSlice);
            bufferFilledSamples = windowSizeSamples;
          } else {
            slidingFloatBuffer.setRange(
              bufferFilledSamples,
              bufferFilledSamples + chunkLen,
              chunkSlice,
            );
            bufferFilledSamples += chunkLen;
          }

          // Ejecutar estimación si se dispone de al menos 2048 muestras (46.4 ms)
          if (bufferFilledSamples >= 2048) {
            final activeFloats = Float64List.sublistView(
              slidingFloatBuffer,
              0,
              bufferFilledSamples,
            );
            final result = mpm.estimatePitch(
              activeFloats,
              sampleRate: activeSampleRate,
            );
            latestRms = result.rms;

            if (result.pitched) {
              final confirmedPitch = toneLockTracker.processFrame(
                rawPitchHz: result.pitchHz,
                clarity: result.clarity,
                config: filterConfig,
              );
              if (confirmedPitch != null) {
                final windowSize = math.min(1024, bufferFilledSamples);
                final windowSlice = List<double>.from(
                  Float64List.sublistView(
                    slidingFloatBuffer,
                    bufferFilledSamples - windowSize,
                    bufferFilledSamples,
                  ),
                );
                latestConfirmedPayload = <String, dynamic>{
                  'pitch': confirmedPitch,
                  'clarity': result.clarity,
                  'window': windowSlice,
                  'rms': result.rms,
                };
              }
            } else {
              toneLockTracker.reset();
            }
          }
        }

        rmsThrottleCounter++;
        final shouldSendRms = (rmsThrottleCounter % 2 == 0);

        if (latestConfirmedPayload != null) {
          toMainPort.send(latestConfirmedPayload);
        } else if (shouldSendRms && bufferFilledSamples >= 2048) {
          toMainPort.send({'rms': latestRms, 'clarity': 0.0});
        }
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
    if (_isRecording) return;
    try {
      _isolateRestartCount = 0;
      _lastCaptureError = null;
      await _startDspWorker();
      _toWorkerPort?.send(sampleRate);
      await _inputEngine.startCapture(sampleRate: sampleRate, bufferSize: 1024);
      _isRecording = true;

      _audioSubscription = _inputEngine.pcmFrameStream.listen(
        (frame) {
          _toWorkerPort?.send(frame.rawBytes);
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
    }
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
    await _audioSubscription?.cancel();
    _audioSubscription = null;

    if (_isRecording) {
      _isRecording = false;
      await _inputEngine.stopCapture();
    }

    _cleanupWorkerPorts();

    _dspIsolate?.kill(priority: Isolate.immediate);
    _dspIsolate = null;
  }
}
