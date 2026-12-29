import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import '../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../core/logging/domain/i_studio_logger.dart';
import '../domain/i_practice_recorder_service.dart';

/// Implementación de infraestructura para la grabación de audio de práctica utilizando el plugin [AudioRecorder].
/// Inicializa el plugin de forma diferida (lazy) para evitar llamadas tempranas a canales de plataforma.
class PracticeRecorderService
    implements IPracticeRecorderService, IRecordedTakeAudioReader {
  AudioRecorder? _recorderInstance;
  final AudioRecorder? _injectedRecorder;
  final AudioRecorder Function()? _recorderFactory;
  final bool _disablePlatformPlugin;
  final bool _isUsingNativeEngine;

  /// Indica si el motor nativo de reproducción está activo en el grafo del estudio.
  /// El motor nativo opera en modo solo-reproducción (`startPlayback()`), dejando
  /// el micrófono libre para captura WAV mediante [AudioRecorder].
  bool get isUsingNativeEngine => _isUsingNativeEngine;

  AudioRecorder get _recorder {
    final injected = _injectedRecorder;
    if (injected != null) return injected;
    if (_disablePlatformPlugin) {
      throw StateError(
        'PracticeRecorderService: AudioRecorder (plugin record) cannot be instantiated or bound while disablePlatformPlugin == true.',
      );
    }
    final existing = _recorderInstance;
    if (existing != null) return existing;
    final factory = _recorderFactory;
    if (!_hasServicesBinding() && factory == null) {
      throw StateError('ServicesBinding has not yet been initialized');
    }
    return _recorderInstance = factory != null ? factory() : AudioRecorder();
  }

  bool _hasServicesBinding() {
    try {
      ServicesBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isRecording = false;
  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();
  Timer? _amplitudeTimer;
  final IStudioLogger _logger;

  PracticeRecorderService({
    AudioRecorder? recorder,
    AudioRecorder Function()? recorderFactory,
    bool disablePlatformPlugin = false,
    bool isUsingNativeEngine = false,
    IStudioLogger logger = const NoOpStudioLogger(),
  }) : _logger = logger,
       _injectedRecorder = recorder,
       _recorderFactory = recorderFactory,
       _disablePlatformPlugin = disablePlatformPlugin,
       _isUsingNativeEngine = isUsingNativeEngine,
       _recorderInstance = recorder;

  @override
  bool get isRecording => _isRecording;

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<void> startRecording({required String destinationPath}) async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      throw const MicrophonePermissionDeniedException(
        'Permiso de micrófono no concedido por el sistema.',
      );
    }

    final isWav = destinationPath.toLowerCase().endsWith('.wav');
    final config = RecordConfig(
      encoder: isWav ? AudioEncoder.wav : AudioEncoder.aacLc,
      bitRate: isWav ? 1411200 : 128000,
      sampleRate: 44100,
      numChannels: 1,
    );

    await _recorder.start(config, path: destinationPath);
    _isRecording = true;

    _amplitudeTimer?.cancel();
    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 100), (
      _,
    ) async {
      if (!_isRecording || !_amplitudeController.hasListener) return;
      try {
        final amp = await _recorder.getAmplitude();
        final currentDb = amp.current;
        // dBFS típico: -160 dB a 0 dB. Rango audible útil: -60 dB a 0 dB.
        double normalized = 0.0;
        if (currentDb > -60.0) {
          normalized = ((currentDb + 60.0) / 60.0).clamp(0.0, 1.0);
        }
        _amplitudeController.add(normalized);
      } catch (e, st) {
        _logger.warning(
          'PracticeRecorderService',
          'Amplitude polling failed while recording',
          error: e,
          stackTrace: st,
        );
      }
    });
  }

  @override
  Future<String?> stopRecording() async {
    if (!_isRecording) return null;
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
    _isRecording = false;
    final path = await _recorder.stop();
    return path;
  }

  @override
  Future<void> pauseRecording() async {
    if (_isRecording) {
      await _recorder.pause();
    }
  }

  @override
  Future<void> resumeRecording() async {
    if (_isRecording) {
      await _recorder.resume();
    }
  }

  @override
  Future<Uint8List?> readRecordedWavBytes(String filePath) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) return null;
    try {
      final file = File(trimmed);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (e, st) {
      _logger.warning(
        'PracticeRecorderService',
        'Error leyendo bytes WAV de toma grabada: $trimmed',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  @override
  void dispose() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
    unawaited(_amplitudeController.close());
    unawaited(_recorderInstance?.dispose());
  }
}
