import 'audio_device_entity.dart';
import 'audio_pcm_frame.dart';

/// Excepción lanzada cuando el permiso de micrófono es denegado por el usuario o el sistema operativo.
class MicrophonePermissionDeniedException implements Exception {
  final String message;
  const MicrophonePermissionDeniedException([
    this.message = 'Microphone permission was denied by the user.',
  ]);

  @override
  String toString() => 'MicrophonePermissionDeniedException: $message';
}

/// Excepción lanzada cuando ocurre un error crítico al iniciar la captura de audio.
class AudioCaptureStartupException implements Exception {
  final String message;
  final Object? cause;
  const AudioCaptureStartupException(this.message, [this.cause]);

  @override
  String toString() =>
      'AudioCaptureStartupException: $message${cause != null ? ' (Cause: $cause)' : ''}';
}

/// Contrato central para el motor de captura de audio e ingesta física de Tunner Studio.
/// Gobierna la detección de interfaces de audio externas, el streaming continuo y la telemetría acústica.
abstract class IStudioAudioInputEngine {
  /// Lista las interfaces de captura de audio física y virtual detectadas en el host.
  Future<List<AudioDeviceEntity>> listInputDevices();

  /// Selecciona la interfaz de audio activa por su identificador.
  Future<void> setInputDevice(String deviceId);

  /// Dispositivo de captura actualmente seleccionado.
  AudioDeviceEntity? get currentDevice;

  /// Inicia la captura continua de audio con la frecuencia de muestreo y tamaño de buffer indicados.
  Future<void> startCapture({int sampleRate = 44100, int bufferSize = 1024});

  /// Frecuencia de muestreo efectiva, en Hz, con la que la plataforma entrega
  /// el PCM en este momento.
  ///
  /// Puede diferir de la solicitada en [startCapture] (limites del sistema,
  /// renegociacion del servidor de audio). Cada [AudioPcmFrame] emitido lleva
  /// este mismo valor en `sampleRate`. Antes de iniciar la captura devuelve la
  /// frecuencia por defecto (44100 Hz).
  int get effectiveSampleRate;

  /// Detiene la captura física de audio.
  Future<void> stopCapture();

  /// Indica si el motor se encuentra capturando audio activamente.
  bool get isCapturing;

  /// Flujo continuo de cuadros de audio normalizados [AudioPcmFrame].
  Stream<AudioPcmFrame> get pcmFrameStream;

  /// Flujo de medición de nivel de energía RMS en decibelios Full Scale (dBFS).
  Stream<double> get rmsDbStream;

  /// Flujo de medición de pico máximo instantáneo en decibelios Full Scale (dBFS).
  Stream<double> get peakDbStream;

  /// Libera los recursos del motor y cierra los flujos reactivos.
  void dispose();
}
