import 'dart:math' as math;
import 'audio_device_entity.dart';
import 'gain_ramp_preferences.dart';

/// Entidad inmutable que representa el estado de enrutamiento y calibración
/// de la Matriz de Dispositivos de Audio y Consola Maestra de Tunner Studio.
class AudioDeviceMatrixEntity {
  final GainRampPreferences gainRamp;
  int get gainRampMs => gainRamp.milliseconds;

  final AudioDeviceEntity activeInputDevice;
  final AudioDeviceEntity activeOutputDevice;
  final AudioDeviceEntity? cueOutputDevice;
  final List<AudioDeviceEntity> availableInputs;
  final List<AudioDeviceEntity> availableOutputs;

  /// Tamaño de búfer en muestras de audio (128, 256, 512, 1024).
  final int bufferSize;

  /// Frecuencia de muestreo en Hz (ej. 44100, 48000).
  final int sampleRate;

  /// Ganancia lineal del bus maestro (0.0 a 1.5). 1.0 equivale a 0 dBFS.
  final double masterGain;

  /// Indica si la salida maestra está completamente silenciada (Mute).
  final bool isMuted;

  /// Indica si la salida maestra está atenuada en -20 dB (DIM).
  final bool isDimmed;

  /// Indica si la mezcla estéreo L/R se colapsa a una señal monoaural idéntica (MONO).
  final bool isMono;

  /// Mapeo de enrutamiento de canales de audio virtuales hacia destinos de bus.
  /// Ejemplo: {'dj_deck_a': 'master', 'dj_deck_b': 'cue', 'metronome_click': 'master'}
  final Map<String, String> channelRoutings;

  /// Ganancia de graves del ecualizador maestro en dB (Low Shelf a 100 Hz, -12 a +12 dB).
  final double eqLowDb;

  /// Ganancia de medios del ecualizador maestro en dB (Peaking Bell a 1 kHz, -12 a +12 dB).
  final double eqMidDb;

  /// Ganancia de agudos del ecualizador maestro en dB (High Shelf a 8 kHz, -12 a +12 dB).
  final double eqHighDb;

  /// Indica si la etapa de ecualización se encuentra en bypass.
  final bool isEqBypassed;

  /// Umbral del compresor/limitador de masterización en dB (-30 a 0 dB).
  final double compThresholdDb;

  /// Relación de compresión (Ratio 1:1 a 20:1).
  final double compRatio;

  /// Indica si la etapa de compresión dinámica se encuentra en bypass.
  final bool isCompBypassed;

  /// Indica si la captura de audio maestro a disco está activa.
  final bool isMasterRecording;

  /// Indica si el limitador maestro está habilitado.
  final bool masterLimiterEnabled;

  /// Umbral del limitador maestro en dBFS (-30 a 0 dB).
  final double masterLimiterThresholdDb;

  /// Tiempo de liberación del limitador maestro en milisegundos.
  final double masterLimiterReleaseMs;

  /// Habilita el modo multibanda opt-in (crossover LR4 de 3 vias) en el limitador maestro.
  final bool masterLimiterMultibandEnabled;

  /// Enables the analytic per-track panner for practice headphone output.
  final bool binauralPannerEnabled;

  /// Shared practice-track azimuth in degrees, bounded to [-180, 180].
  final double binauralPannerAzimuthDegrees;

  const AudioDeviceMatrixEntity({
    required this.activeInputDevice,
    required this.activeOutputDevice,
    this.cueOutputDevice,
    this.availableInputs = const [],
    this.availableOutputs = const [],
    this.bufferSize = 256,
    this.sampleRate = 48000,
    this.masterGain = 1.0,
    this.isMuted = false,
    this.isDimmed = false,
    this.isMono = false,
    this.channelRoutings = const {
      'dj_deck_a': 'master',
      'dj_deck_b': 'master',
      'metronome_click': 'master',
      'tuning_diapason': 'master',
      'instrument_note': 'master',
      'harmonic_drone': 'master',
      'practice_take': 'master',
      'score_synth': 'master',
    },
    this.eqLowDb = 0.0,
    this.eqMidDb = 0.0,
    this.eqHighDb = 0.0,
    this.isEqBypassed = false,
    this.compThresholdDb = 0.0,
    this.compRatio = 2.0,
    this.isCompBypassed = false,
    this.isMasterRecording = false,
    this.gainRamp = const GainRampPreferences(),
    this.masterLimiterEnabled = true,
    this.masterLimiterThresholdDb = -0.3,
    this.masterLimiterReleaseMs = 50.0,
    this.masterLimiterMultibandEnabled = false,
    this.binauralPannerEnabled = false,
    this.binauralPannerAzimuthDegrees = 0.0,
  }) : assert(
         binauralPannerAzimuthDegrees >= -180.0 &&
             binauralPannerAzimuthDegrees <= 180.0,
       );

  /// Crea una configuración por defecto con dispositivos estándar del sistema.
  factory AudioDeviceMatrixEntity.defaultConfiguration() {
    final defInput = AudioDeviceEntity.systemDefault();
    final defOutput = AudioDeviceEntity.defaultOutput();
    final cueOut = AudioDeviceEntity.cueHeadphones();

    return AudioDeviceMatrixEntity(
      activeInputDevice: defInput,
      activeOutputDevice: defOutput,
      cueOutputDevice: cueOut,
      availableInputs: [defInput],
      availableOutputs: [defOutput, cueOut],
      bufferSize: 256,
      sampleRate: 48000,
      masterGain: 1.0,
      isMuted: false,
      isDimmed: false,
      isMono: false,
      masterLimiterEnabled: true,
      masterLimiterThresholdDb: -0.3,
      masterLimiterReleaseMs: 50.0,
    );
  }

  /// Latencia acústica de búfer teórica estimada en milisegundos:
  /// $$\text{Latencia (ms)} = \frac{\text{bufferSize}}{\text{sampleRate}} \times 1000$$
  double get estimatedBufferLatencyMs => (bufferSize / sampleRate) * 1000.0;

  /// Nivel de ganancia efectiva considerando los modificadores MUTE y DIM (-20 dB).
  ///
  /// $$-20\text{ dB} \implies 10^{-\frac{20}{20}} = 0.1$$
  double get effectiveMasterGain {
    if (isMuted) return 0.0;
    if (isDimmed) return masterGain * 0.1;
    return masterGain;
  }

  /// Nivel de ganancia maestro expresado en decibelios (dB).
  ///
  /// $$\text{dB} = 20 \log_{10}(\text{gain})$$
  double get masterGainDb {
    if (masterGain <= 0.00001) return -96.0;
    return 20.0 * (math.log(masterGain) / math.ln10);
  }

  AudioDeviceMatrixEntity copyWith({
    AudioDeviceEntity? activeInputDevice,
    AudioDeviceEntity? activeOutputDevice,
    AudioDeviceEntity? cueOutputDevice,
    List<AudioDeviceEntity>? availableInputs,
    List<AudioDeviceEntity>? availableOutputs,
    int? bufferSize,
    int? sampleRate,
    double? masterGain,
    bool? isMuted,
    bool? isDimmed,
    bool? isMono,
    Map<String, String>? channelRoutings,
    double? eqLowDb,
    double? eqMidDb,
    double? eqHighDb,
    bool? isEqBypassed,
    double? compThresholdDb,
    double? compRatio,
    bool? isCompBypassed,
    bool? isMasterRecording,
    GainRampPreferences? gainRamp,
    bool? masterLimiterEnabled,
    double? masterLimiterThresholdDb,
    double? masterLimiterReleaseMs,
    bool? masterLimiterMultibandEnabled,
    bool? binauralPannerEnabled,
    double? binauralPannerAzimuthDegrees,
  }) {
    return AudioDeviceMatrixEntity(
      activeInputDevice: activeInputDevice ?? this.activeInputDevice,
      activeOutputDevice: activeOutputDevice ?? this.activeOutputDevice,
      cueOutputDevice: cueOutputDevice ?? this.cueOutputDevice,
      availableInputs: availableInputs ?? this.availableInputs,
      availableOutputs: availableOutputs ?? this.availableOutputs,
      bufferSize: bufferSize ?? this.bufferSize,
      sampleRate: sampleRate ?? this.sampleRate,
      masterGain: masterGain ?? this.masterGain,
      isMuted: isMuted ?? this.isMuted,
      isDimmed: isDimmed ?? this.isDimmed,
      isMono: isMono ?? this.isMono,
      channelRoutings: channelRoutings ?? this.channelRoutings,
      eqLowDb: eqLowDb ?? this.eqLowDb,
      eqMidDb: eqMidDb ?? this.eqMidDb,
      eqHighDb: eqHighDb ?? this.eqHighDb,
      isEqBypassed: isEqBypassed ?? this.isEqBypassed,
      compThresholdDb: compThresholdDb ?? this.compThresholdDb,
      compRatio: compRatio ?? this.compRatio,
      isCompBypassed: isCompBypassed ?? this.isCompBypassed,
      isMasterRecording: isMasterRecording ?? this.isMasterRecording,
      gainRamp: gainRamp ?? this.gainRamp,
      masterLimiterEnabled: masterLimiterEnabled ?? this.masterLimiterEnabled,
      masterLimiterThresholdDb:
          masterLimiterThresholdDb ?? this.masterLimiterThresholdDb,
      masterLimiterReleaseMs:
          masterLimiterReleaseMs ?? this.masterLimiterReleaseMs,
      masterLimiterMultibandEnabled:
          masterLimiterMultibandEnabled ?? this.masterLimiterMultibandEnabled,
      binauralPannerEnabled:
          binauralPannerEnabled ?? this.binauralPannerEnabled,
      binauralPannerAzimuthDegrees: _validatedBinauralAzimuth(
        binauralPannerAzimuthDegrees ?? this.binauralPannerAzimuthDegrees,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'activeInputDevice': activeInputDevice.toJson(),
    'activeOutputDevice': activeOutputDevice.toJson(),
    'cueOutputDevice': cueOutputDevice?.toJson(),
    'bufferSize': bufferSize,
    'sampleRate': sampleRate,
    'masterGain': masterGain,
    'isMuted': isMuted,
    'isDimmed': isDimmed,
    'isMono': isMono,
    'channelRoutings': channelRoutings,
    'eqLowDb': eqLowDb,
    'eqMidDb': eqMidDb,
    'eqHighDb': eqHighDb,
    'isEqBypassed': isEqBypassed,
    'compThresholdDb': compThresholdDb,
    'compRatio': compRatio,
    'isCompBypassed': isCompBypassed,
    'isMasterRecording': isMasterRecording,
    'gainRamp': gainRamp.toJson(),
    'masterLimiterEnabled': masterLimiterEnabled,
    'masterLimiterThresholdDb': masterLimiterThresholdDb,
    'masterLimiterReleaseMs': masterLimiterReleaseMs,
    'masterLimiterMultibandEnabled': masterLimiterMultibandEnabled,
    'binauralPannerEnabled': binauralPannerEnabled,
    'binauralPannerAzimuthDegrees': binauralPannerAzimuthDegrees,
  };

  factory AudioDeviceMatrixEntity.fromJson(Map<String, dynamic> json) {
    T value<T>(String key, T fallback) {
      final raw = json[key];
      return raw is T ? raw : fallback;
    }

    double number(String key, double fallback) {
      final raw = json[key];
      return raw is num && raw.isFinite ? raw.toDouble() : fallback;
    }

    AudioDeviceEntity? device(String key, AudioDeviceEntity? fallback) {
      final raw = json[key];
      if (raw is! Map<String, dynamic>) return fallback;
      try {
        return AudioDeviceEntity.fromJson(raw);
      } on TypeError {
        return fallback;
      }
    }

    final defaults = AudioDeviceMatrixEntity(
      activeInputDevice: AudioDeviceEntity.systemDefault(),
      activeOutputDevice: AudioDeviceEntity.defaultOutput(),
    );
    final rawRoutes = json['channelRoutings'];
    final routes = rawRoutes is Map<String, dynamic>
        ? rawRoutes.map((key, value) => MapEntry(key, value.toString()))
        : defaults.channelRoutings;

    return AudioDeviceMatrixEntity(
      activeInputDevice: device(
        'activeInputDevice',
        defaults.activeInputDevice,
      )!,
      activeOutputDevice: device(
        'activeOutputDevice',
        defaults.activeOutputDevice,
      )!,
      cueOutputDevice: device('cueOutputDevice', null),
      bufferSize: value<int>('bufferSize', 256),
      sampleRate: value<int>('sampleRate', 48000),
      masterGain: number('masterGain', 1.0),
      isMuted: value<bool>('isMuted', false),
      isDimmed: value<bool>('isDimmed', false),
      isMono: value<bool>('isMono', false),
      channelRoutings: routes,
      eqLowDb: number('eqLowDb', 0.0),
      eqMidDb: number('eqMidDb', 0.0),
      eqHighDb: number('eqHighDb', 0.0),
      isEqBypassed: value<bool>('isEqBypassed', false),
      compThresholdDb: number('compThresholdDb', 0.0),
      compRatio: number('compRatio', 2.0),
      isCompBypassed: value<bool>('isCompBypassed', false),
      isMasterRecording: value<bool>('isMasterRecording', false),
      gainRamp: GainRampPreferences.fromJson(json['gainRamp']),
      masterLimiterEnabled: value<bool>('masterLimiterEnabled', true),
      masterLimiterThresholdDb: number('masterLimiterThresholdDb', -0.3),
      masterLimiterReleaseMs: number('masterLimiterReleaseMs', 50.0),
      masterLimiterMultibandEnabled: value<bool>(
        'masterLimiterMultibandEnabled',
        false,
      ),
      binauralPannerEnabled: value<bool>('binauralPannerEnabled', false),
      binauralPannerAzimuthDegrees: number(
        'binauralPannerAzimuthDegrees',
        0.0,
      ).clamp(-180.0, 180.0),
    );
  }
}

double _validatedBinauralAzimuth(double azimuthDegrees) {
  if (!azimuthDegrees.isFinite ||
      azimuthDegrees < -180.0 ||
      azimuthDegrees > 180.0) {
    throw ArgumentError.value(
      azimuthDegrees,
      'azimuthDegrees',
      'El azimut debe ser finito y estar entre -180° y 180°.',
    );
  }
  return azimuthDegrees;
}
