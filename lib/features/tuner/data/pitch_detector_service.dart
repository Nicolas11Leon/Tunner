import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:record/record.dart';
import '../../../core/audio/domain/audio_pcm_frame.dart';
import '../../../core/audio/infrastructure/ffi/native_dsp_ffi_bridge.dart';
import '../../../core/logging/infrastructure/studio_debug_logger.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import '../../../core/audio/infrastructure/studio_audio_input_engine.dart';
import '../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../chord_analyzer/domain/chord_entity.dart';
import '../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import '../domain/i_pitch_detector_service.dart';
import '../domain/instrument_acoustic_filter.dart';
import '../domain/microphone_calibration_models.dart';
import '../domain/pitch_analysis_pipeline.dart';
import '../domain/tuner_dsp_constants.dart';
import 'native_spectrum_worker.dart';

/// Mensaje tipado para configurar la deteccion de acordes en el Isolate DSP.
class _DspChordConfigMessage {
  final bool enabled;
  const _DspChordConfigMessage(this.enabled);
}

/// Mensaje tipado para sincronizar la frecuencia de referencia A4 en el Isolate DSP.
class _DspReferencePitchMessage {
  final double a4Ref;
  const _DspReferencePitchMessage(this.a4Ref);
}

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
  final String? _nativeLibraryPath;
  final bool _useNativeSpectrumWorker;
  final int _maxBacklogFrameAgeMicros;
  final int _maxInFlightBacklogFrames;
  static const int _maxIsolateRestarts = 3;
  static const String _shutdownCommand = '__tunner_dsp_shutdown__';

  int _inFlightFrames = 0;
  int _droppedBacklogFrames = 0;
  bool _workerUsingNativeDsp = false;
  bool _workerUsingNativeSpectrum = false;
  final Stopwatch _oldestInFlightWatch = Stopwatch();

  @override
  Object? get lastCaptureError => _lastCaptureError;

  /// Frecuencia de muestreo efectiva (Hz) con la que se alimenta al worker DSP.
  /// Es la entregada por la plataforma, no necesariamente la solicitada.
  @override
  int get effectiveSampleRate => _activeSampleRate;

  /// Total de bloques PCM descartados por politica de backlog en tiempo real.
  int get droppedBacklogFrames => _droppedBacklogFrames;

  /// Indica si el Isolate DSP activo cargo la libreria nativa C FFI.
  bool get workerUsingNativeDsp => _workerUsingNativeDsp;

  /// Whether the optional C11 background spectrum worker is active.
  bool get workerUsingNativeSpectrum => _workerUsingNativeSpectrum;

  @override
  void Function(Object error, StackTrace? stackTrace)? onCaptureError;

  MicrophoneCalibrationProfile _activeProfile =
      const MicrophoneCalibrationProfile();
  InstrumentAcousticFilterConfig _activeInstrumentFilter =
      InstrumentAcousticFilterConfig.universal();
  bool _chordRecognitionEnabled = false;
  double _referencePitch = 440.0;
  String _selectedDeviceId = '';

  PitchDetectorService({
    AudioRecorder? audioRecorder,
    AudioRecorder Function()? recorderFactory,
    IStudioAudioInputEngine? inputEngine,
    bool disablePlatformPlugin = false,
    Duration handshakeTimeout = const Duration(seconds: 3),
    void Function(SendPort)? workerEntryPointOverride,
    String? nativeLibraryPath,
    bool useNativeSpectrumWorker = false,
    Duration maxBacklogFrameAge = const Duration(
      microseconds: TunerDspConstants.maxBacklogFrameAgeMicros,
    ),
    int maxInFlightBacklogFrames = TunerDspConstants.maxInFlightBacklogFrames,
  }) : _ownsInputEngine = inputEngine == null,
       _handshakeTimeout = handshakeTimeout,
       _workerEntryPointOverride = workerEntryPointOverride,
       _nativeLibraryPath = nativeLibraryPath,
       _useNativeSpectrumWorker = useNativeSpectrumWorker,
       _maxBacklogFrameAgeMicros = maxBacklogFrameAge.inMicroseconds,
       _maxInFlightBacklogFrames = math.max(1, maxInFlightBacklogFrames),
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

  @override
  void Function(DspSpectralAnalysisFrame)? onSpectralAnalysis;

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
      final override = _workerEntryPointOverride;
      if (override != null) {
        _dspIsolate = await Isolate.spawn(
          override,
          fromWorkerPort.sendPort,
          onError: errorPort.sendPort,
          onExit: exitPort.sendPort,
        );
      } else {
        _dspIsolate = await Isolate.spawn(
          _dspWorkerEntryPointWithConfig,
          (
            toMainPort: fromWorkerPort.sendPort,
            nativeLibraryPath: _nativeLibraryPath,
            useNativeSpectrumWorker: _useNativeSpectrumWorker,
            maxBacklogFrameAgeMicros: _maxBacklogFrameAgeMicros,
          ),
          onError: errorPort.sendPort,
          onExit: exitPort.sendPort,
        );
      }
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
        _toWorkerPort!.send(_DspChordConfigMessage(_chordRecognitionEnabled));
        _toWorkerPort!.send(_DspReferencePitchMessage(_referencePitch));
        if (!readyCompleter.isCompleted) {
          readyCompleter.complete();
        }
      } else if (message is double) {
        onPitchDetected?.call(message);
      } else if (message is Map<String, dynamic>) {
        if (message.containsKey('nativeDsp')) {
          _workerUsingNativeDsp = message['nativeDsp'] == true;
          _workerUsingNativeSpectrum = message['nativeSpectrum'] == true;
          return;
        }
        if (message['frameComplete'] == true ||
            message['dropped'] == true ||
            message['ack'] == true) {
          if (_inFlightFrames > 0) {
            _inFlightFrames--;
            if (_inFlightFrames == 0) {
              _oldestInFlightWatch
                ..stop()
                ..reset();
            }
          }
        }
        if (message['dropped'] == true) {
          _droppedBacklogFrames++;
          return;
        }
        if (message.containsKey('rms') && onRmsLevelChanged != null) {
          onRmsLevelChanged!(message['rms'] as double);
        }
        if (message.containsKey('clarity') && onClarityDetected != null) {
          onClarityDetected!(message['clarity'] as double);
        }
        if (message.containsKey('window') && onAudioWindowCaptured != null) {
          onAudioWindowCaptured!(_decodeWindowPayload(message['window']));
        }
        if (onSpectralAnalysis != null &&
            (message.containsKey('chroma') ||
                message.containsKey('chord') ||
                message.containsKey('polyphonic') ||
                message.containsKey('timbre'))) {
          onSpectralAnalysis!(
            DspSpectralAnalysisFrame(
              sampleRate: (message['sampleRate'] as int?) ?? _activeSampleRate,
              rms: (message['rms'] as double?) ?? 0.0,
              chromaVector: message['chroma'] as List<double>?,
              recognizedChord: message['chord'] as ChordEntity?,
              polyphonicAnalysis:
                  message['polyphonic'] as PolyphonicMultiToneAnalysisResult?,
              timbreAnalysis: message['timbre'] as TimbreAnalysisResult?,
            ),
          );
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

  /// Punto de entrada del Isolate DSP con puente nativo C FFI y politica de
  /// descarte de backlog por antiguedad.
  ///
  /// Contrato de mensajes entrantes:
  /// - `({TransferableTypedData data, int enqueuedMicros})`: bloque PCM16 con
  ///   marca temporal monotona; si supera `maxBacklogFrameAgeMicros` se descarta.
  /// - [TransferableTypedData]: bloque PCM16 sin marca temporal.
  /// - `int`: frecuencia de muestreo efectiva en Hz.
  /// - [MicrophoneCalibrationProfile], [InstrumentAcousticFilterConfig].
  static void _dspWorkerEntryPointWithConfig(
    ({
      SendPort toMainPort,
      String? nativeLibraryPath,
      bool useNativeSpectrumWorker,
      int maxBacklogFrameAgeMicros,
    })
    init,
  ) {
    final toMainPort = init.toMainPort;
    final workerReceivePort = ReceivePort();
    final bridge = NativeDspFfiBridge(
      customLibraryPath: init.nativeLibraryPath,
    );
    final spectrumWorker = init.useNativeSpectrumWorker
        ? createNativeSpectrumWorker(libraryPath: init.nativeLibraryPath)
        : null;
    final pipeline = PitchAnalysisPipeline(
      bridge: bridge,
      spectrumWorker: spectrumWorker,
    );

    toMainPort.send(workerReceivePort.sendPort);
    toMainPort.send(<String, dynamic>{
      'nativeDsp': bridge.isNativeAvailable,
      'nativeSpectrum': spectrumWorker?.isAvailable ?? false,
    });

    void handlePcm(Uint8List bytes) {
      final out = pipeline.processPcm16(bytes);
      if (out == null) {
        toMainPort.send(const <String, dynamic>{
          'ack': true,
          'frameComplete': true,
        });
        return;
      }
      final pitch = out.confirmedPitchHz;
      final window = out.window;
      final payload = <String, dynamic>{
        'rms': out.rms,
        'clarity': pitch != null ? out.clarity : 0.0,
        'sampleRate': out.sampleRate,
        'frameComplete': true,
        if (out.chromaVector != null) 'chroma': out.chromaVector,
        if (out.recognizedChord != null) 'chord': out.recognizedChord,
        if (out.polyphonicAnalysis != null)
          'polyphonic': out.polyphonicAnalysis,
        if (out.timbreAnalysis != null) 'timbre': out.timbreAnalysis,
      };
      if (pitch != null && window != null) {
        // `fromList` copia la ventana (scratch del pipeline, reutilizable) a
        // memoria transferible: es la unica copia de la ruta de telemetria.
        payload['pitch'] = pitch;
        payload['window'] = TransferableTypedData.fromList(<TypedData>[window]);
      }
      toMainPort.send(payload);
    }

    workerReceivePort.listen((message) {
      if (message == _shutdownCommand ||
          (message is Map && message['shutdown'] == _shutdownCommand)) {
        pipeline.dispose();
        bridge.dispose();
        final reply = message is Map ? message['reply'] : null;
        if (reply is SendPort) reply.send(true);
        workerReceivePort.close();
        return;
      }
      if (message is ({TransferableTypedData data, int enqueuedMicros})) {
        final ageMicros =
            DateTime.now().microsecondsSinceEpoch - message.enqueuedMicros;
        if (init.maxBacklogFrameAgeMicros > 0 &&
            ageMicros > init.maxBacklogFrameAgeMicros) {
          toMainPort.send(const <String, dynamic>{'dropped': true});
          return;
        }
        handlePcm(message.data.materialize().asUint8List());
      } else if (message is TransferableTypedData) {
        handlePcm(message.materialize().asUint8List());
      } else if (message is int) {
        pipeline.setSampleRate(message);
      } else if (message is MicrophoneCalibrationProfile) {
        pipeline.applyCalibrationProfile(message);
      } else if (message is InstrumentAcousticFilterConfig) {
        pipeline.applyInstrumentFilter(message);
      } else if (message is _DspChordConfigMessage) {
        pipeline.setChordRecognitionEnabled(message.enabled);
      } else if (message is _DspReferencePitchMessage) {
        pipeline.setReferencePitch(message.a4Ref);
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

  @override
  void setChordRecognitionEnabled(bool enabled) {
    _chordRecognitionEnabled = enabled;
    _toWorkerPort?.send(_DspChordConfigMessage(enabled));
  }

  @override
  void setReferencePitch(double a4Ref) {
    if (!a4Ref.isFinite || a4Ref <= 20.0) return;
    _referencePitch = a4Ref.clamp(415.0, 466.0);
    _toWorkerPort?.send(_DspReferencePitchMessage(_referencePitch));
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
      _inFlightFrames = 0;
      _droppedBacklogFrames = 0;
      _workerUsingNativeDsp = false;
      _workerUsingNativeSpectrum = false;
      _oldestInFlightWatch
        ..stop()
        ..reset();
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
          if (_workerEntryPointOverride != null) {
            port.send(
              TransferableTypedData.fromList(<TypedData>[frame.rawBytes]),
            );
            return;
          }

          if (_maxBacklogFrameAgeMicros > 0 &&
              _inFlightFrames >= _maxInFlightBacklogFrames &&
              _oldestInFlightWatch.elapsedMicroseconds >
                  _maxBacklogFrameAgeMicros) {
            _droppedBacklogFrames++;
            return;
          }

          _inFlightFrames++;
          if (_inFlightFrames == 1) {
            _oldestInFlightWatch
              ..reset()
              ..start();
          }

          // `fromList` copia los bytes a memoria transferible (unica copia de
          // la ruta de entrada); el `Uint8List` del cuadro sigue siendo del
          // llamador. Cada TransferableTypedData es de un solo uso.
          port.send((
            data: TransferableTypedData.fromList(<TypedData>[frame.rawBytes]),
            enqueuedMicros: DateTime.now().microsecondsSinceEpoch,
          ));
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

    final shutdownAck = ReceivePort();
    final workerPort = _toWorkerPort;
    if (workerPort != null && _dspIsolate != null) {
      if (_useNativeSpectrumWorker) {
        workerPort.send(<String, Object>{
          'shutdown': _shutdownCommand,
          'reply': shutdownAck.sendPort,
        });
        try {
          await shutdownAck.first.timeout(const Duration(seconds: 3));
        } on TimeoutException catch (error, stackTrace) {
          StudioDebugLogger.instance.warning(
            'PitchDetectorService',
            'DSP worker shutdown acknowledgement timed out: $error',
            error: error,
            stackTrace: stackTrace,
          );
        }
      } else {
        workerPort.send(_shutdownCommand);
      }
    }
    shutdownAck.close();
    _cleanupWorkerPorts();
    _inFlightFrames = 0;
    _oldestInFlightWatch
      ..stop()
      ..reset();

    _dspIsolate?.kill(priority: Isolate.immediate);
    _dspIsolate = null;
    _workerUsingNativeSpectrum = false;
    _isStopping = false;
  }
}
