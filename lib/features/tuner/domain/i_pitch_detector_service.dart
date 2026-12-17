import 'dart:typed_data';

import '../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../chord_analyzer/domain/chord_entity.dart';
import '../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import 'instrument_acoustic_filter.dart';
import 'microphone_calibration_models.dart';

/// Resultado inmutable de analisis espectral, cromagrama, acorde y serie armonica
/// calculado dentro del Isolate DSP con la frecuencia de muestreo efectiva real.
class DspSpectralAnalysisFrame {
  final int sampleRate;
  final double rms;
  final List<double>? chromaVector;
  final ChordEntity? recognizedChord;
  final PolyphonicMultiToneAnalysisResult? polyphonicAnalysis;
  final TimbreAnalysisResult? timbreAnalysis;

  const DspSpectralAnalysisFrame({
    required this.sampleRate,
    required this.rms,
    this.chromaVector,
    this.recognizedChord,
    this.polyphonicAnalysis,
    this.timbreAnalysis,
  });
}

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

  /// Callback invocado cuando el Isolate DSP entrega resultados precalculados de FFT,
  /// cromagrama, acorde polifonico y serie armonica H1-H8.
  void Function(DspSpectralAnalysisFrame frame)? onSpectralAnalysis;

  /// Callback opcional invocado cuando ocurre un error de captura o permisos.
  void Function(Object error, StackTrace? stackTrace)? onCaptureError;

  /// Último error de captura o DSP registrado.
  Object? get lastCaptureError => null;

  /// Frecuencia de muestreo efectiva vigente (Hz).
  int get effectiveSampleRate => 44100;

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

  /// Habilita o deshabilita el analisis polifonico de acordes y voces dentro del Isolate DSP.
  void setChordRecognitionEnabled(bool enabled) {}

  /// Habilita o deshabilita la cancelacion adaptativa de eco acustico (AEC NLMS).
  void setAecEnabled(bool enabled) {}

  /// Encola muestras de referencia del metronomo / backing track para AEC.
  void pushAecReferenceSamples(Float32List samples) {}

  /// Actualiza la frecuencia de referencia de camara A4 (Hz) usada por el Isolate DSP.
  void setReferencePitch(double a4Ref) {}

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
