import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import '../../logging/domain/i_studio_logger.dart';
import '../domain/canonical_wav_codec.dart';
import '../domain/i_studio_master_capture_service.dart';

/// Implementación en infraestructura de [IStudioMasterCaptureService]
/// que realiza codificación en tiempo real a formato WAV PCM estándar (16-bit little-endian).
class StudioMasterCaptureService implements IStudioMasterCaptureService {
  final IStudioLogger _logger;
  String? _currentFilePath;
  RandomAccessFile? _randomAccessFile;
  Future<void> _writeChain = Future<void>.value();

  int _sampleRate = 44100;
  int _channels = 2;
  int _totalAudioBytes = 0;
  bool _isCapturing = false;

  final Stopwatch _stopwatch = Stopwatch();
  Timer? _durationTicker;
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();

  StudioMasterCaptureService({IStudioLogger logger = const NoOpStudioLogger()})
    : _logger = logger;

  @override
  bool get isCapturing => _isCapturing;

  @override
  Duration get elapsedDuration => _stopwatch.elapsed;

  @override
  Stream<Duration> get durationStream => _durationController.stream;

  @override
  Future<void> startCapture({
    required String destinationPath,
    int sampleRate = 44100,
    int channels = 2,
  }) async {
    if (_isCapturing) {
      await stopCapture();
    }

    _sampleRate = sampleRate;
    _channels = channels;
    _currentFilePath = destinationPath;
    _totalAudioBytes = 0;
    _writeChain = Future<void>.value();

    final file = File(destinationPath);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }

    _randomAccessFile = await file.open(mode: FileMode.write);

    // Escribir cabecera WAV provisional de 44 bytes con tamaño 0
    final dummyHeader = CanonicalWavCodec.buildHeader(
      dataBytes: 0,
      sampleRate: _sampleRate,
      channels: _channels,
      format: WavSampleFormat.pcm16,
    );
    await _randomAccessFile!.writeFrom(dummyHeader);

    _isCapturing = true;
    _stopwatch.reset();
    _stopwatch.start();

    _durationTicker?.cancel();
    _durationTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_durationController.isClosed && _isCapturing) {
        _durationController.add(_stopwatch.elapsed);
      }
    });
  }

  @override
  void appendStereoSamples(List<double> left, List<double> right) {
    if (!_isCapturing || _randomAccessFile == null) return;

    final length = left.length < right.length ? left.length : right.length;
    if (length == 0) return;

    // Codificación PCM signed 16-bit little-endian: 2 bytes por muestra, 4 bytes por frame estéreo
    final byteData = ByteData(length * 4);
    int byteOffset = 0;

    for (int i = 0; i < length; i++) {
      final sL = (left[i].clamp(-1.0, 1.0) * 32767.0).round();
      final sR = (right[i].clamp(-1.0, 1.0) * 32767.0).round();

      byteData.setInt16(byteOffset, sL, Endian.little);
      byteOffset += 2;
      byteData.setInt16(byteOffset, sR, Endian.little);
      byteOffset += 2;
    }

    final bytes = Uint8List.fromList(byteData.buffer.asUint8List());
    _totalAudioBytes += bytes.length;
    final raf = _randomAccessFile;
    if (raf != null) {
      _writeChain = _writeChain.then((_) async {
        try {
          await raf.writeFrom(bytes);
        } catch (e, st) {
          _logger.warning(
            'StudioMasterCaptureService',
            'Error en escritura asincrona de bloque PCM WAV',
            error: e,
            stackTrace: st,
          );
        }
      });
    }
  }

  /// Finaliza la captura esperando la cola de escritura asíncrona antes de cerrar el archivo WAV.
  Future<String?> stopAndFinalizeCapture() => stopCapture();

  @override
  Future<String?> stopCapture() async {
    if (!_isCapturing) return _currentFilePath;

    _isCapturing = false;
    _stopwatch.stop();
    _durationTicker?.cancel();

    try {
      await _writeChain;
      if (_randomAccessFile != null) {
        // Regresar al inicio del archivo y sobreescribir la cabecera WAV con el tamaño exacto
        await _randomAccessFile!.setPosition(0);
        final finalHeader = CanonicalWavCodec.buildHeader(
          dataBytes: _totalAudioBytes,
          sampleRate: _sampleRate,
          channels: _channels,
          format: WavSampleFormat.pcm16,
        );
        await _randomAccessFile!.writeFrom(finalHeader);
        await _randomAccessFile!.flush();
        await _randomAccessFile!.close();
        _randomAccessFile = null;
      }
    } catch (e, st) {
      _logger.error(
        'StudioMasterCaptureService',
        'Error al finalizar el archivo WAV maestro',
        error: e,
        stackTrace: st,
      );
    }

    final path = _currentFilePath;
    _currentFilePath = null;
    return path;
  }

  @override
  void dispose() {
    _durationTicker?.cancel();
    unawaited(_durationController.close());
    if (_randomAccessFile != null) {
      try {
        _randomAccessFile?.closeSync();
      } catch (e, st) {
        _logger.warning(
          'StudioMasterCaptureService',
          'Failed to close RandomAccessFile during dispose',
          error: e,
          stackTrace: st,
        );
      }
      _randomAccessFile = null;
    }
  }
}
