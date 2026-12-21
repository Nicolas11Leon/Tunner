import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import '../../logging/domain/i_studio_logger.dart';
import '../domain/audio_device_entity.dart';
import '../domain/audio_pcm_frame.dart';
import '../domain/i_studio_audio_input_engine.dart';
import '../domain/sample_rate_estimator.dart';

/// Implementación de infraestructura para el motor de captura e ingesta de audio de Tunner Studio.
/// Conecta el hardware físico del host (micrófono o interfaz USB) con el
/// pipeline DSP y emite cuadros [AudioPcmFrame] para procesamiento en tiempo
/// real. No retiene copias del PCM: la única copia obligatoria por bloque es
/// la transferencia al worker (ADR 0218).
class StudioAudioInputEngine implements IStudioAudioInputEngine {
  AudioRecorder? _recorderInstance;
  final AudioRecorder? _injectedRecorder;
  final AudioRecorder Function()? _recorderFactory;
  final bool _disablePlatformPlugin;
  final IStudioLogger _logger;
  bool _pluginUnavailable = false;

  bool _isUnavailablePluginError(Object error) {
    if (error is MissingPluginException || error is UnimplementedError) {
      return true;
    }
    if (error is FlutterError ||
        error is AssertionError ||
        error is StateError) {
      final msg = error.toString();
      return msg.contains('Binding') ||
          msg.contains('MissingPluginException') ||
          msg.contains('defaultBinaryMessenger');
    }
    return false;
  }

  void _markPluginUnavailable(Object error, [StackTrace? stackTrace]) {
    if (_pluginUnavailable) return;
    _pluginUnavailable = true;
    _recorderInstance = null;
    _logger.warning(
      'StudioAudioInputEngine',
      'Canal nativo de record no disponible; operando sin plugin: $error',
      error: error,
      stackTrace: stackTrace,
    );
  }

  bool _hasServicesBinding() {
    try {
      ServicesBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  AudioRecorder? get _recorder {
    if (_injectedRecorder != null) return _injectedRecorder;
    if (_disablePlatformPlugin || _pluginUnavailable) return null;
    final existing = _recorderInstance;
    if (existing != null) return existing;
    if (!_hasServicesBinding() && _recorderFactory == null) {
      _markPluginUnavailable(
        StateError('ServicesBinding has not yet been initialized'),
      );
      return null;
    }
    try {
      if (_recorderFactory != null) {
        return _recorderInstance = _recorderFactory();
      }
      final parentZone = Zone.current;
      final created = runZonedGuarded<AudioRecorder?>(() => AudioRecorder(), (
        Object error,
        StackTrace stackTrace,
      ) {
        if (_isUnavailablePluginError(error)) {
          _markPluginUnavailable(error, stackTrace);
        } else {
          parentZone.handleUncaughtError(error, stackTrace);
        }
      });
      if (_pluginUnavailable) return null;
      return _recorderInstance = created;
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
        return null;
      }
      rethrow;
    }
  }

  StreamSubscription<Uint8List>? _audioSubscription;
  bool _isCapturing = false;
  bool _isDisposed = false;
  int _activeSampleRate = 44100;
  int _effectiveSampleRate = 44100;
  int _activeBufferSize = 1024;
  SampleRateEstimator? _rateEstimator;
  final int? _platformMaxSampleRate;
  final int Function() _monotonicMicros;

  AudioDeviceEntity? _currentDevice;
  String _selectedDeviceId = '';

  final StreamController<AudioPcmFrame> _pcmFrameController =
      StreamController<AudioPcmFrame>.broadcast();
  final StreamController<double> _rmsDbController =
      StreamController<double>.broadcast();
  final StreamController<double> _peakDbController =
      StreamController<double>.broadcast();

  StudioAudioInputEngine({
    AudioRecorder? injectedRecorder,
    AudioRecorder Function()? recorderFactory,
    bool disablePlatformPlugin = false,
    IStudioLogger logger = const NoOpStudioLogger(),
    int? platformMaxSampleRate,
    int Function()? monotonicMicros,
  }) : _injectedRecorder = injectedRecorder,
       _recorderFactory = recorderFactory,
       _disablePlatformPlugin = disablePlatformPlugin,
       _logger = logger,
       _platformMaxSampleRate =
           platformMaxSampleRate ?? _defaultPlatformMaxSampleRate(),
       _monotonicMicros = monotonicMicros ?? _defaultMonotonicMicros();

  /// Limite superior de frecuencia que el plugin `record` acepta por plataforma.
  ///
  /// En iOS y macOS el plugin recorta la frecuencia solicitada a $48000\text{ Hz}$
  /// (`RecorderFormatExtension.swift`: `sampleRate < 48000 ? sampleRate : 48000`),
  /// por lo que solicitar mas no entrega mas. En el resto no hay limite conocido.
  static int? _defaultPlatformMaxSampleRate() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return 48000;
      case TargetPlatform.android:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
      case TargetPlatform.fuchsia:
        return null;
    }
  }

  static int Function() _defaultMonotonicMicros() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsedMicroseconds;
  }

  /// Frecuencia que la plataforma puede entregar para la solicitada [requested]:
  /// la solicitada, acotada por el limite de la plataforma si existe.
  int negotiateSampleRate(int requested) {
    final cap = _platformMaxSampleRate;
    return (cap != null && requested > cap) ? cap : requested;
  }

  @override
  int get effectiveSampleRate => _effectiveSampleRate;

  @override
  AudioDeviceEntity? get currentDevice => _currentDevice;

  @override
  bool get isCapturing => _isCapturing;

  /// Tamaño de bloque de muestras activo configurado para la captura PCM.
  int get activeBufferSize => _activeBufferSize;

  /// Frecuencia de muestreo activa configurada para la captura PCM.
  int get activeSampleRate => _activeSampleRate;

  /// Indica si el motor ha sido liberado definitivamente.
  bool get isDisposed => _isDisposed;

  @override
  Stream<AudioPcmFrame> get pcmFrameStream => _pcmFrameController.stream;

  @override
  Stream<double> get rmsDbStream => _rmsDbController.stream;

  @override
  Stream<double> get peakDbStream => _peakDbController.stream;

  /// Normaliza identificadores de dispositivo eliminando espacios y comillas
  /// envolventes (ej. `"alsa_input..."` devuelto por `record_linux`/PipeWire).
  static String normalizeDeviceId(String raw) {
    var normalized = raw.trim();
    if (normalized.length >= 2 &&
        normalized.startsWith('"') &&
        normalized.endsWith('"')) {
      normalized = normalized.substring(1, normalized.length - 1).trim();
    }
    return normalized;
  }

  @override
  Future<List<AudioDeviceEntity>> listInputDevices() async {
    final recorder = _recorder;
    if (recorder == null) {
      return [AudioDeviceEntity.systemDefault()];
    }

    try {
      final devices = await recorder.listInputDevices();
      if (devices.isEmpty) {
        return [AudioDeviceEntity.systemDefault()];
      }

      final normalizedSelected = normalizeDeviceId(_selectedDeviceId);
      return devices.map((d) {
        final cleanId = normalizeDeviceId(d.id);
        return AudioDeviceEntity(
          id: cleanId,
          label: d.label.isNotEmpty ? d.label : 'Dispositivo ($cleanId)',
          isDefault: cleanId == normalizedSelected || normalizedSelected.isEmpty,
          inputChannels: 1,
        );
      }).toList();
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning(
          'StudioAudioInputEngine',
          'Error listando dispositivos',
          error: e,
          stackTrace: st,
        );
      }
      return [AudioDeviceEntity.systemDefault()];
    }
  }

  @override
  Future<void> setInputDevice(String deviceId) async {
    _selectedDeviceId = normalizeDeviceId(deviceId);
    final devices = await listInputDevices();
    _currentDevice = devices.firstWhere(
      (d) => normalizeDeviceId(d.id) == _selectedDeviceId,
      orElse: () => AudioDeviceEntity(
        id: _selectedDeviceId,
        label: 'Dispositivo $_selectedDeviceId',
      ),
    );

    // Si se encuentra capturando activamente, reinicia la captura en caliente
    if (_isCapturing) {
      await stopCapture();
      await startCapture(
        sampleRate: _activeSampleRate,
        bufferSize: _activeBufferSize,
      );
    }
  }

  @override
  Future<void> startCapture({
    int sampleRate = 44100,
    int bufferSize = 1024,
  }) async {
    if (_isCapturing || _isDisposed) return;

    _activeSampleRate = negotiateSampleRate(sampleRate);
    _effectiveSampleRate = _activeSampleRate;
    _rateEstimator = SampleRateEstimator(nominalRate: _activeSampleRate);
    _activeBufferSize = bufferSize > 0 ? bufferSize : 1024;

    final recorder = _recorder;
    if (recorder == null) return;

    try {
      final hasPerm = await recorder.hasPermission();
      if (!hasPerm) {
        _logger.warning(
          'StudioAudioInputEngine',
          'Permiso de microfono denegado',
        );
        _isCapturing = false;
        throw const MicrophonePermissionDeniedException();
      }

      InputDevice? targetDevice;
      final normalizedSelected = normalizeDeviceId(_selectedDeviceId);
      if (normalizedSelected.isNotEmpty && normalizedSelected != 'default') {
        try {
          final devices = await recorder.listInputDevices();
          for (final d in devices) {
            if (normalizeDeviceId(d.id) == normalizedSelected) {
              targetDevice = d;
              break;
            }
          }
        } catch (e, st) {
          _logger.warning(
            'StudioAudioInputEngine',
            'Failed to enumerate audio input devices; falling back to default',
            error: e,
            stackTrace: st,
          );
        }
      }

      final config = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _activeSampleRate,
        numChannels: 1,
        device: targetDevice,
        streamBufferSize: _activeBufferSize * 2,
      );

      final stream = await recorder.startStream(config);
      _isCapturing = true;

      _audioSubscription = stream.listen(
        (Uint8List chunk) {
          if (chunk.isEmpty) return;

          final estimator = _rateEstimator;
          if (estimator != null &&
              estimator.addSamples(
                sampleCount: chunk.lengthInBytes ~/ 2,
                nowMicros: _monotonicMicros(),
              )) {
            _effectiveSampleRate = estimator.effectiveRate;
            _logger.warning(
              'StudioAudioInputEngine',
              'Frecuencia de muestreo efectiva medida: '
                  '${estimator.effectiveRate} Hz '
                  '(solicitada $sampleRate Hz, negociada $_activeSampleRate Hz)',
            );
          }

          final publishPcm = _pcmFrameController.hasListener;
          final publishRms = _rmsDbController.hasListener;
          final publishPeak = _peakDbController.hasListener;
          if (!publishPcm && !publishRms && !publishPeak) return;

          final frame = AudioPcmFrame.fromPcm16Bytes(
            bytes: chunk,
            sampleRate: _effectiveSampleRate,
          );
          if (publishPcm) _pcmFrameController.add(frame);
          if (publishRms) _rmsDbController.add(frame.rmsDb);
          if (publishPeak) _peakDbController.add(frame.peakDb);
        },
        onError: (Object e, StackTrace st) {
          _logger.warning(
            'StudioAudioInputEngine',
            'Error en stream de audio',
            error: e,
            stackTrace: st,
          );
        },
      );
    } on MicrophonePermissionDeniedException {
      _isCapturing = false;
      rethrow;
    } on AudioCaptureStartupException {
      _isCapturing = false;
      rethrow;
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
        _isCapturing = false;
        return;
      }
      _logger.error(
        'StudioAudioInputEngine',
        'Error iniciando captura',
        error: e,
        stackTrace: st,
      );
      _isCapturing = false;
      throw AudioCaptureStartupException(
        'Error iniciando captura de microfono.',
        e,
      );
    }
  }

  @override
  Future<void> stopCapture() async {
    if (!_isCapturing) return;

    try {
      await _audioSubscription?.cancel();
      _audioSubscription = null;
      final recorder = _injectedRecorder ?? _recorderInstance;
      if (recorder != null) {
        await recorder.stop();
      }
    } catch (e, st) {
      if (_isUnavailablePluginError(e)) {
        _markPluginUnavailable(e, st);
      } else {
        _logger.warning(
          'StudioAudioInputEngine',
          'Error deteniendo captura',
          error: e,
          stackTrace: st,
        );
      }
    } finally {
      _isCapturing = false;
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    final recorderToDispose = _recorderInstance;
    _recorderInstance = null;
    unawaited(
      stopCapture().whenComplete(() async {
        try {
          if (recorderToDispose != null) {
            await recorderToDispose.dispose();
          }
        } catch (e, st) {
          if (_isUnavailablePluginError(e)) {
            _markPluginUnavailable(e, st);
          } else {
            _logger.warning(
              'StudioAudioInputEngine',
              'Error al liberar AudioRecorder en dispose',
              error: e,
              stackTrace: st,
            );
          }
        } finally {
          if (!_pcmFrameController.isClosed) {
            await _pcmFrameController.close();
          }
          if (!_rmsDbController.isClosed) {
            await _rmsDbController.close();
          }
          if (!_peakDbController.isClosed) {
            await _peakDbController.close();
          }
        }
      }),
    );
  }
}
