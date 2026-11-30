import 'microphone_calibration_models.dart';
import 'instrument_acoustic_filter.dart';

/// Contrato de dominio abstracto para el servicio de captura y detección acústica de tono.
/// Permite desacoplar totalmente la lógica de negocio de los plugins nativos (Record, PitchDetector)
/// y facilita la migración futura hacia FFI (C/Rust) o simuladores de prueba.
abstract class IPitchDetectorService {
  /// Callback invocado cuando se detecta una frecuencia fundamental válida (en Hz).
  void Function(double pitchHz)? onPitchDetected;

  /// Callback invocado cuando se detecta el nivel de claridad armónica [0.0..1.0] (NSDF peak).
  void Function(double clarity)? onClarityDetected;

  /// Callback invocado periódicamente con la ventana de audio PCM normalizada [-1.0..1.0] capturada.
  void Function(List<double> audioWindow)? onAudioWindowCaptured;

  /// Callback invocado periódicamente con el nivel acústico RMS normalizado [0.0..1.0] para el medidor VU.
  void Function(double rmsLevel)? onRmsLevelChanged;

  /// Callback opcional invocado cuando ocurre un error de captura o permisos.
  void Function(Object error, StackTrace? stackTrace)? onCaptureError;

  /// Último error de captura o DSP registrado.
  Object? get lastCaptureError => null;

  /// Inicia la captura de audio por micrófono y el análisis en Isolate.
  Future<void> startRecording();

  /// Detiene la captura y libera los recursos de hardware y puertos de memoria.
  Future<void> stopRecording();

  /// Actualiza los parámetros de calibración de ganancia, filtro DC y umbral de silencio en tiempo real.
  void updateCalibrationProfile(MicrophoneCalibrationProfile profile) {}

  /// Configura el filtro de aislamiento acústico por instrumento y rechazo de voz hablada.
  void setInstrumentAcousticFilter(
    InstrumentAcousticFilterConfig filterConfig,
  ) {}

  /// Obtiene la lista de nombres/IDs de dispositivos de captura de audio disponibles.
  Future<List<String>> listInputDevices() async => const [];

  /// Selecciona el dispositivo de entrada activo.
  Future<void> setInputDevice(String deviceId) async {}
}

/// Implementación nula / no-op en dominio puro para pruebas y entornos aislados.
class NoOpPitchDetectorService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}
