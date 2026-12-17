/// Calibración específica por canal virtual (trim, pan, ancho estéreo y offset de latencia).
class ChannelCalibrationEntity {
  /// Ganancia de ajuste (Trim) en dB (-24.0 a +24.0 dB).
  final double trimDb;

  /// Posición panorámica estéreo (-1.0 = Izquierda total, 0.0 = Centro, +1.0 = Derecha total).
  final double pan;

  /// Ancho estéreo (0.0 = Mono, 1.0 = Estéreo normal, 2.0 = Super estéreo).
  final double stereoWidth;

  /// Offset de compensación de latencia en milisegundos.
  final double latencyOffsetMs;

  const ChannelCalibrationEntity({
    this.trimDb = 0.0,
    this.pan = 0.0,
    this.stereoWidth = 1.0,
    this.latencyOffsetMs = 0.0,
  });

  Map<String, dynamic> toJson() => {
    'trimDb': trimDb,
    'pan': pan,
    'stereoWidth': stereoWidth,
    'latencyOffsetMs': latencyOffsetMs,
  };

  factory ChannelCalibrationEntity.fromJson(Map<String, dynamic> json) {
    return ChannelCalibrationEntity(
      trimDb: (json['trimDb'] as num?)?.toDouble() ?? 0.0,
      pan: (json['pan'] as num?)?.toDouble() ?? 0.0,
      stereoWidth: (json['stereoWidth'] as num?)?.toDouble() ?? 1.0,
      latencyOffsetMs: (json['latencyOffsetMs'] as num?)?.toDouble() ?? 0.0,
    );
  }

  ChannelCalibrationEntity copyWith({
    double? trimDb,
    double? pan,
    double? stereoWidth,
    double? latencyOffsetMs,
  }) {
    return ChannelCalibrationEntity(
      trimDb: trimDb ?? this.trimDb,
      pan: pan ?? this.pan,
      stereoWidth: stereoWidth ?? this.stereoWidth,
      latencyOffsetMs: latencyOffsetMs ?? this.latencyOffsetMs,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ChannelCalibrationEntity &&
        other.trimDb == trimDb &&
        other.pan == pan &&
        other.stereoWidth == stereoWidth &&
        other.latencyOffsetMs == latencyOffsetMs;
  }

  @override
  int get hashCode => Object.hash(trimDb, pan, stereoWidth, latencyOffsetMs);
}

/// Entidad inmutable que representa un perfil / preset de audio profesional
/// con 5 presets incorporados, calibración por canal y serialización JSON.
class AudioProfilePresetEntity {
  final String id;
  final String name;
  final String description;
  final int sampleRate;
  final int bufferSize;
  final double masterGain;
  final bool isMuted;
  final bool isDimmed;
  final bool isMono;
  final Map<String, String> channelRoutings;
  final Map<String, ChannelCalibrationEntity> channelCalibrations;
  final double eqLowDb;
  final double eqMidDb;
  final double eqHighDb;
  final bool isEqBypassed;
  final double compThresholdDb;
  final double compRatio;
  final bool isCompBypassed;
  final bool masterLimiterEnabled;
  final double masterLimiterThresholdDb;
  final double masterLimiterReleaseMs;
  final bool masterLimiterMultibandEnabled;
  final bool binauralPannerEnabled;
  final double binauralPannerAzimuthDegrees;

  const AudioProfilePresetEntity({
    required this.id,
    required this.name,
    required this.description,
    this.sampleRate = 48000,
    this.bufferSize = 256,
    this.masterGain = 1.0,
    this.isMuted = false,
    this.isDimmed = false,
    this.isMono = false,
    this.channelRoutings = const {},
    this.channelCalibrations = const {},
    this.eqLowDb = 0.0,
    this.eqMidDb = 0.0,
    this.eqHighDb = 0.0,
    this.isEqBypassed = false,
    this.compThresholdDb = 0.0,
    this.compRatio = 2.0,
    this.isCompBypassed = true,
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

  // --- 5 Built-in Pro Presets ---

  static const AudioProfilePresetEntity
  lowLatencyLive = AudioProfilePresetEntity(
    id: 'low_latency_live',
    name: 'Low-Latency Live',
    description:
        'Ultra-low latency configuration optimized for live stage monitoring and real-time instrumental tracking.',
    sampleRate: 48000,
    bufferSize: 64,
    masterGain: 1.0,
    masterLimiterEnabled: true,
    masterLimiterThresholdDb: -0.3,
    masterLimiterReleaseMs: 20.0,
    isEqBypassed: true,
    isCompBypassed: true,
  );

  static const AudioProfilePresetEntity
  studioMastering48khz = AudioProfilePresetEntity(
    id: 'studio_mastering_48khz',
    name: 'Studio Mastering 48kHz',
    description:
        'High-fidelity mastering profile with precise EQ curves, optical compression, and transparent limiter.',
    sampleRate: 48000,
    bufferSize: 512,
    masterGain: 1.0,
    eqLowDb: 1.5,
    eqMidDb: -0.5,
    eqHighDb: 2.0,
    isEqBypassed: false,
    compThresholdDb: -6.0,
    compRatio: 3.0,
    isCompBypassed: false,
    masterLimiterEnabled: true,
    masterLimiterThresholdDb: -0.1,
    masterLimiterReleaseMs: 100.0,
  );

  static const AudioProfilePresetEntity
  clubDjDualOutput = AudioProfilePresetEntity(
    id: 'club_dj_dual_output',
    name: 'Club DJ Dual-Output',
    description:
        'Dual-bus routing split for DJ performance, routing Deck A to Master and Deck B to Cue headphones.',
    sampleRate: 48000,
    bufferSize: 256,
    masterGain: 1.0,
    channelRoutings: {
      'dj_deck_a': 'master',
      'dj_deck_b': 'cue',
      'metronome_click': 'master',
    },
    channelCalibrations: {
      'dj_deck_a': ChannelCalibrationEntity(
        trimDb: 0.0,
        pan: 0.0,
        stereoWidth: 1.0,
        latencyOffsetMs: 0.0,
      ),
      'dj_deck_b': ChannelCalibrationEntity(
        trimDb: -1.0,
        pan: 0.0,
        stereoWidth: 1.0,
        latencyOffsetMs: 0.0,
      ),
    },
    masterLimiterEnabled: true,
    masterLimiterThresholdDb: -0.5,
    masterLimiterReleaseMs: 50.0,
  );

  static const AudioProfilePresetEntity
  headphoneBinauralPractice = AudioProfilePresetEntity(
    id: 'headphone_binaural_practice',
    name: 'Headphone Binaural Practice',
    description:
        'Immersive binaural headphone configuration with wide spatial staging and high-frequency ear compensation.',
    sampleRate: 48000,
    bufferSize: 128,
    masterGain: 1.0,
    channelRoutings: {'instrument_note': 'master', 'practice_take': 'master'},
    binauralPannerEnabled: true,
    binauralPannerAzimuthDegrees: 0.0,
    eqHighDb: 1.5,
    isEqBypassed: false,
    channelCalibrations: {
      'instrument_note': ChannelCalibrationEntity(
        trimDb: 0.0,
        pan: 0.0,
        stereoWidth: 1.4,
        latencyOffsetMs: 0.0,
      ),
      'practice_take': ChannelCalibrationEntity(
        trimDb: 0.0,
        pan: 0.0,
        stereoWidth: 1.4,
        latencyOffsetMs: 0.0,
      ),
    },
    masterLimiterEnabled: true,
    masterLimiterThresholdDb: -0.3,
    masterLimiterReleaseMs: 40.0,
  );

  static const AudioProfilePresetEntity powerSaver = AudioProfilePresetEntity(
    id: 'power_saver',
    name: 'Power Saver',
    description:
        'Energy-efficient profile with larger buffer size (1024 frames) to reduce CPU load and battery consumption.',
    sampleRate: 44100,
    bufferSize: 1024,
    masterGain: 1.0,
    masterLimiterEnabled: true,
    masterLimiterThresholdDb: -0.3,
    masterLimiterReleaseMs: 80.0,
  );

  static List<AudioProfilePresetEntity> get builtInPresets => [
    lowLatencyLive,
    studioMastering48khz,
    clubDjDualOutput,
    headphoneBinauralPractice,
    powerSaver,
  ];

  // --- JSON Serialization ---

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'sampleRate': sampleRate,
    'bufferSize': bufferSize,
    'masterGain': masterGain,
    'isMuted': isMuted,
    'isDimmed': isDimmed,
    'isMono': isMono,
    'channelRoutings': channelRoutings,
    'channelCalibrations': channelCalibrations.map(
      (k, v) => MapEntry(k, v.toJson()),
    ),
    'eqLowDb': eqLowDb,
    'eqMidDb': eqMidDb,
    'eqHighDb': eqHighDb,
    'isEqBypassed': isEqBypassed,
    'compThresholdDb': compThresholdDb,
    'compRatio': compRatio,
    'isCompBypassed': isCompBypassed,
    'masterLimiterEnabled': masterLimiterEnabled,
    'masterLimiterThresholdDb': masterLimiterThresholdDb,
    'masterLimiterReleaseMs': masterLimiterReleaseMs,
    'masterLimiterMultibandEnabled': masterLimiterMultibandEnabled,
    'binauralPannerEnabled': binauralPannerEnabled,
    'binauralPannerAzimuthDegrees': binauralPannerAzimuthDegrees,
  };

  factory AudioProfilePresetEntity.fromJson(Map<String, dynamic> json) {
    final rawCalibs =
        json['channelCalibrations'] as Map<String, dynamic>? ?? {};
    final calibs = rawCalibs.map(
      (k, v) => MapEntry(
        k,
        ChannelCalibrationEntity.fromJson(v as Map<String, dynamic>),
      ),
    );
    final rawBinauralAzimuth = json['binauralPannerAzimuthDegrees'];
    final binauralAzimuth =
        rawBinauralAzimuth is num && rawBinauralAzimuth.isFinite
        ? rawBinauralAzimuth.toDouble().clamp(-180.0, 180.0)
        : 0.0;

    return AudioProfilePresetEntity(
      id: json['id'] as String? ?? 'custom',
      name: json['name'] as String? ?? 'Custom Preset',
      description: json['description'] as String? ?? '',
      sampleRate: json['sampleRate'] as int? ?? 48000,
      bufferSize: json['bufferSize'] as int? ?? 256,
      masterGain: (json['masterGain'] as num?)?.toDouble() ?? 1.0,
      isMuted: json['isMuted'] as bool? ?? false,
      isDimmed: json['isDimmed'] as bool? ?? false,
      isMono: json['isMono'] as bool? ?? false,
      channelRoutings:
          (json['channelRoutings'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, v.toString()),
          ) ??
          {},
      channelCalibrations: calibs,
      eqLowDb: (json['eqLowDb'] as num?)?.toDouble() ?? 0.0,
      eqMidDb: (json['eqMidDb'] as num?)?.toDouble() ?? 0.0,
      eqHighDb: (json['eqHighDb'] as num?)?.toDouble() ?? 0.0,
      isEqBypassed: json['isEqBypassed'] as bool? ?? false,
      compThresholdDb: (json['compThresholdDb'] as num?)?.toDouble() ?? 0.0,
      compRatio: (json['compRatio'] as num?)?.toDouble() ?? 2.0,
      isCompBypassed: json['isCompBypassed'] as bool? ?? true,
      masterLimiterEnabled: json['masterLimiterEnabled'] as bool? ?? true,
      masterLimiterThresholdDb:
          (json['masterLimiterThresholdDb'] as num?)?.toDouble() ?? -0.3,
      masterLimiterReleaseMs:
          (json['masterLimiterReleaseMs'] as num?)?.toDouble() ?? 50.0,
      masterLimiterMultibandEnabled:
          json['masterLimiterMultibandEnabled'] as bool? ?? false,
      binauralPannerEnabled: json['binauralPannerEnabled'] as bool? ?? false,
      binauralPannerAzimuthDegrees: binauralAzimuth,
    );
  }

  AudioProfilePresetEntity copyWith({
    String? id,
    String? name,
    String? description,
    int? sampleRate,
    int? bufferSize,
    double? masterGain,
    bool? isMuted,
    bool? isDimmed,
    bool? isMono,
    Map<String, String>? channelRoutings,
    Map<String, ChannelCalibrationEntity>? channelCalibrations,
    double? eqLowDb,
    double? eqMidDb,
    double? eqHighDb,
    bool? isEqBypassed,
    double? compThresholdDb,
    double? compRatio,
    bool? isCompBypassed,
    bool? masterLimiterEnabled,
    double? masterLimiterThresholdDb,
    double? masterLimiterReleaseMs,
    bool? masterLimiterMultibandEnabled,
    bool? binauralPannerEnabled,
    double? binauralPannerAzimuthDegrees,
  }) {
    return AudioProfilePresetEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      sampleRate: sampleRate ?? this.sampleRate,
      bufferSize: bufferSize ?? this.bufferSize,
      masterGain: masterGain ?? this.masterGain,
      isMuted: isMuted ?? this.isMuted,
      isDimmed: isDimmed ?? this.isDimmed,
      isMono: isMono ?? this.isMono,
      channelRoutings: channelRoutings ?? this.channelRoutings,
      channelCalibrations: channelCalibrations ?? this.channelCalibrations,
      eqLowDb: eqLowDb ?? this.eqLowDb,
      eqMidDb: eqMidDb ?? this.eqMidDb,
      eqHighDb: eqHighDb ?? this.eqHighDb,
      isEqBypassed: isEqBypassed ?? this.isEqBypassed,
      compThresholdDb: compThresholdDb ?? this.compThresholdDb,
      compRatio: compRatio ?? this.compRatio,
      isCompBypassed: isCompBypassed ?? this.isCompBypassed,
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
