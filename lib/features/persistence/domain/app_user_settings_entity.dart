import 'dart:convert';
import '../../../core/theme/domain/theme_palette_data.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import '../../practice_evaluator/domain/practice_report_entity.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../practice_recorder/domain/practice_recording_entity.dart';
import '../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../workspaces/domain/workspace_type.dart';
import '../../tuner/domain/microphone_calibration_models.dart';
import '../../tuner/domain/acoustic_rigor_profile.dart';
import '../../tuner/domain/tuning_preset_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_crossfader_entity.dart';

/// Modo de experiencia de interfaz de usuario.
enum AppDisplayMode {
  /// Modo Esencial: limpio, minimalista, enfocado en la nota gigante, tolerancia visual y estroboscopio.
  essential,

  /// Modo Conservatorio Pro: atril de partitura SMuFL, stems, espectrograma, editor y analítica completa.
  conservatoryPro,
}

/// Entidad inmutable de dominio que agrupa todas las preferencias, calibraciones,
/// temas personalizados e historial persistible del usuario de Tunner.
class AppUserSettingsEntity {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final double referencePitch;
  final String selectedThemeId;
  final String activeStudioThemeId;
  final String selectedInstrumentId;
  final int bpm;
  final bool isSmartWaitEnabled;
  final AppDisplayMode displayMode;
  final String selectedTemperamentId;
  final int temperamentRootKey;
  final List<ThemePaletteData> customPalettes;
  final List<PracticeReportEntity> sessionHistory;
  final List<PracticeRecordingEntity> recordingHistory;
  final MultiTrackSessionEntity? multiTrackSession;
  final List<TuningPresetEntity> tuningPresets;
  final List<SongPackage> workspaceScores;
  final LearnerProfileEntity learnerProfile;
  final WorkspaceType activeWorkspace;
  final MicrophoneCalibrationProfile micCalibrationProfile;
  final AcousticRigorProfile acousticRigorProfile;
  final String dspEngineName;
  final int targetRenderFps;
  final double centsPrecision;
  final WorkspaceConfigurationEntity? workspaceConfiguration;
  final Map<String, Map<String, dynamic>> earTrainingItemsJson;
  final Map<String, String> taskStatuses;
  final List<String> completedLessonIds;
  final MixerConsoleEntity? mixerConsole;
  final String? activeScoreId;
  final CrossfaderCurve crossfaderCurve;
  final double pitchRangePercent;
  final bool defaultKeyLock;
  final double jogSensitivity;
  final String? activeSoundFontPath;
  final String metronomeTimbre;
  final double metronomeVolume;

  const AppUserSettingsEntity({
    this.schemaVersion = currentSchemaVersion,
    this.referencePitch = 440.0,
    this.selectedThemeId = 'obsidian_studio',
    this.activeStudioThemeId = 'studio_oled_monochrome',
    this.selectedInstrumentId = 'flute',
    this.bpm = 68,
    this.isSmartWaitEnabled = false,
    this.displayMode = AppDisplayMode.conservatoryPro,
    this.selectedTemperamentId = 'equal',
    this.temperamentRootKey = 0,
    this.customPalettes = const [],
    this.sessionHistory = const [],
    this.recordingHistory = const [],
    this.multiTrackSession,
    this.tuningPresets = const [],
    this.workspaceScores = const [],
    this.activeWorkspace = WorkspaceType.learning,
    this.micCalibrationProfile = const MicrophoneCalibrationProfile(),
    this.acousticRigorProfile = const AcousticRigorProfile(),
    this.dspEngineName = 'Tartini DSP 2.1',
    this.targetRenderFps = 60,
    this.centsPrecision = 0.1,
    this.workspaceConfiguration,
    this.earTrainingItemsJson = const {},
    this.taskStatuses = const {},
    this.completedLessonIds = const [],
    this.mixerConsole,
    this.activeScoreId,
    this.crossfaderCurve = CrossfaderCurve.equalPower,
    this.pitchRangePercent = 8.0,
    this.defaultKeyLock = true,
    this.jogSensitivity = 1.0,
    this.activeSoundFontPath,
    this.metronomeTimbre = 'woodblock',
    this.metronomeVolume = 1.0,
    this.learnerProfile = const LearnerProfileEntity(
      type: LearnerProfileType.adultDeliberate,
      title: 'Modo Adulto (Práctica Deliberada)',
      description: 'Diseño andragógico centrado en la resolución de problemas.',
      centsTolerance: 10.0,
      feedbackStyle: FeedbackStyle.constructiveBiomechanical,
      visualDensity: VisualDensityLevel.focusedAndragogic,
      enableSmartWait: true,
      enableScaffoldingFadeOut: false,
    ),
  });

  /// Configuración por defecto estándar de conservatorio.
  static const AppUserSettingsEntity defaultSettings = AppUserSettingsEntity();

  AppUserSettingsEntity copyWith({
    int? schemaVersion,
    double? referencePitch,
    String? selectedThemeId,
    String? activeStudioThemeId,
    String? selectedInstrumentId,
    int? bpm,
    bool? isSmartWaitEnabled,
    AppDisplayMode? displayMode,
    String? selectedTemperamentId,
    int? temperamentRootKey,
    List<ThemePaletteData>? customPalettes,
    List<PracticeReportEntity>? sessionHistory,
    List<PracticeRecordingEntity>? recordingHistory,
    MultiTrackSessionEntity? multiTrackSession,
    bool clearMultiTrackSession = false,
    List<TuningPresetEntity>? tuningPresets,
    List<SongPackage>? workspaceScores,
    LearnerProfileEntity? learnerProfile,
    WorkspaceType? activeWorkspace,
    MicrophoneCalibrationProfile? micCalibrationProfile,
    AcousticRigorProfile? acousticRigorProfile,
    String? dspEngineName,
    int? targetRenderFps,
    double? centsPrecision,
    WorkspaceConfigurationEntity? workspaceConfiguration,
    Map<String, Map<String, dynamic>>? earTrainingItemsJson,
    Map<String, String>? taskStatuses,
    List<String>? completedLessonIds,
    MixerConsoleEntity? mixerConsole,
    String? activeScoreId,
    CrossfaderCurve? crossfaderCurve,
    double? pitchRangePercent,
    bool? defaultKeyLock,
    double? jogSensitivity,
    String? activeSoundFontPath,
    bool clearActiveSoundFontPath = false,
    String? metronomeTimbre,
    double? metronomeVolume,
  }) {
    return AppUserSettingsEntity(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      referencePitch: referencePitch ?? this.referencePitch,
      selectedThemeId: selectedThemeId ?? this.selectedThemeId,
      activeStudioThemeId: activeStudioThemeId ?? this.activeStudioThemeId,
      selectedInstrumentId: selectedInstrumentId ?? this.selectedInstrumentId,
      bpm: bpm ?? this.bpm,
      isSmartWaitEnabled: isSmartWaitEnabled ?? this.isSmartWaitEnabled,
      displayMode: displayMode ?? this.displayMode,
      selectedTemperamentId:
          selectedTemperamentId ?? this.selectedTemperamentId,
      temperamentRootKey: temperamentRootKey ?? this.temperamentRootKey,
      customPalettes: customPalettes ?? this.customPalettes,
      sessionHistory: sessionHistory ?? this.sessionHistory,
      recordingHistory: recordingHistory ?? this.recordingHistory,
      multiTrackSession: clearMultiTrackSession
          ? null
          : (multiTrackSession ?? this.multiTrackSession),
      tuningPresets: tuningPresets ?? this.tuningPresets,
      workspaceScores: workspaceScores ?? this.workspaceScores,
      learnerProfile: learnerProfile ?? this.learnerProfile,
      activeWorkspace: activeWorkspace ?? this.activeWorkspace,
      micCalibrationProfile:
          micCalibrationProfile ?? this.micCalibrationProfile,
      acousticRigorProfile: acousticRigorProfile ?? this.acousticRigorProfile,
      dspEngineName: dspEngineName ?? this.dspEngineName,
      targetRenderFps: targetRenderFps ?? this.targetRenderFps,
      centsPrecision: centsPrecision ?? this.centsPrecision,
      workspaceConfiguration:
          workspaceConfiguration ?? this.workspaceConfiguration,
      earTrainingItemsJson: earTrainingItemsJson ?? this.earTrainingItemsJson,
      taskStatuses: taskStatuses ?? this.taskStatuses,
      completedLessonIds: completedLessonIds ?? this.completedLessonIds,
      mixerConsole: mixerConsole ?? this.mixerConsole,
      activeScoreId: activeScoreId ?? this.activeScoreId,
      crossfaderCurve: crossfaderCurve ?? this.crossfaderCurve,
      pitchRangePercent: pitchRangePercent ?? this.pitchRangePercent,
      defaultKeyLock: defaultKeyLock ?? this.defaultKeyLock,
      jogSensitivity: jogSensitivity ?? this.jogSensitivity,
      activeSoundFontPath: clearActiveSoundFontPath
          ? null
          : (activeSoundFontPath ?? this.activeSoundFontPath),
      metronomeTimbre: metronomeTimbre ?? this.metronomeTimbre,
      metronomeVolume: metronomeVolume ?? this.metronomeVolume,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': schemaVersion,
      'referencePitch': referencePitch,
      'selectedThemeId': selectedThemeId,
      'activeStudioThemeId': activeStudioThemeId,
      'selectedInstrumentId': selectedInstrumentId,
      'bpm': bpm,
      'isSmartWaitEnabled': isSmartWaitEnabled,
      'displayMode': displayMode.name,
      'selectedTemperamentId': selectedTemperamentId,
      'temperamentRootKey': temperamentRootKey,
      'customPalettes': customPalettes.map((p) => p.toJson()).toList(),
      // Conservar las 50 sesiones mas recientes
      'sessionHistory':
          (sessionHistory.length > 50
                  ? sessionHistory.sublist(sessionHistory.length - 50)
                  : sessionHistory)
              .map((s) => s.toMap())
              .toList(),
      // Conservar las 50 grabaciones mas recientes (insertadas en indice 0)
      'recordingHistory': recordingHistory
          .take(50)
          .map((r) => r.toMap())
          .toList(),
      if (multiTrackSession != null)
        'multiTrackSession': multiTrackSession!.toMap(),
      'tuningPresets': tuningPresets.map((t) => t.toMap()).toList(),
      'workspaceScores': workspaceScores.map((s) => s.toMap()).toList(),
      'learnerProfile': learnerProfile.toJson(),
      'activeWorkspace': activeWorkspace.serializedKey,
      'micCalibrationProfile': micCalibrationProfile.toJson(),
      'acousticRigorProfile': acousticRigorProfile.toJson(),
      'dspEngineName': dspEngineName,
      'targetRenderFps': targetRenderFps,
      'centsPrecision': centsPrecision,
      if (workspaceConfiguration != null)
        'workspaceConfiguration': workspaceConfiguration!.toMap(),
      'earTrainingItemsJson': earTrainingItemsJson,
      'taskStatuses': taskStatuses,
      'completedLessonIds': completedLessonIds,
      if (mixerConsole != null) 'mixerConsole': mixerConsole!.toMap(),
      if (activeScoreId != null) 'activeScoreId': activeScoreId,
      'crossfaderCurve': crossfaderCurve.name,
      'pitchRangePercent': pitchRangePercent,
      'defaultKeyLock': defaultKeyLock,
      'jogSensitivity': jogSensitivity,
      if (activeSoundFontPath != null)
        'activeSoundFontPath': activeSoundFontPath,
      'metronomeTimbre': metronomeTimbre,
      'metronomeVolume': metronomeVolume,
    };
  }

  static int _parseIntField(
    Map<String, dynamic> map,
    String key,
    int defaultValue, {
    required int min,
    required int max,
    void Function(String message)? onCorruptEntry,
  }) {
    if (!map.containsKey(key) || map[key] == null) return defaultValue;
    final raw = map[key];
    if (raw is num && raw.isFinite && raw == raw.roundToDouble()) {
      final value = raw.toInt();
      if (value >= min && value <= max) {
        return value;
      }
    }
    onCorruptEntry?.call(
      'Campo "$key" invalido o fuera de rango ($raw); restaurado a $defaultValue.',
    );
    return defaultValue;
  }

  static double _parseDoubleField(
    Map<String, dynamic> map,
    String key,
    double defaultValue, {
    required double min,
    required double max,
    String? fallbackKey,
    void Function(String message)? onCorruptEntry,
  }) {
    String? resolvedKey;
    if (map.containsKey(key)) {
      resolvedKey = key;
    } else if (fallbackKey != null && map.containsKey(fallbackKey)) {
      resolvedKey = fallbackKey;
    }
    if (resolvedKey == null || map[resolvedKey] == null) return defaultValue;
    final raw = map[resolvedKey];
    if (raw is num && raw.isFinite) {
      final value = raw.toDouble();
      if (value >= min && value <= max) {
        return value;
      }
    }
    onCorruptEntry?.call(
      'Campo "$resolvedKey" invalido o fuera de rango ($raw); restaurado a $defaultValue.',
    );
    return defaultValue;
  }

  static bool _parseBoolField(
    Map<String, dynamic> map,
    String key,
    bool defaultValue, {
    void Function(String message)? onCorruptEntry,
  }) {
    if (!map.containsKey(key) || map[key] == null) return defaultValue;
    final raw = map[key];
    if (raw is bool) return raw;
    onCorruptEntry?.call(
      'Campo "$key" invalido ($raw); restaurado a $defaultValue.',
    );
    return defaultValue;
  }

  static String _parseStringField(
    Map<String, dynamic> map,
    String key,
    String defaultValue, {
    void Function(String message)? onCorruptEntry,
  }) {
    if (!map.containsKey(key) || map[key] == null) return defaultValue;
    final raw = map[key];
    if (raw is String && raw.trim().isNotEmpty) return raw;
    onCorruptEntry?.call(
      'Campo "$key" invalido ($raw); restaurado a "$defaultValue".',
    );
    return defaultValue;
  }

  static String? _parseNullableStringField(
    Map<String, dynamic> map,
    String key, {
    void Function(String message)? onCorruptEntry,
  }) {
    if (!map.containsKey(key) || map[key] == null) return null;
    final raw = map[key];
    if (raw is String) return raw;
    onCorruptEntry?.call('Campo "$key" invalido ($raw); omitido.');
    return null;
  }

  static Map<String, dynamic>? _asStringKeyedMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      final result = <String, dynamic>{};
      for (final entry in raw.entries) {
        if (entry.key is! String) return null;
        result[entry.key as String] = entry.value;
      }
      return result;
    }
    return null;
  }

  factory AppUserSettingsEntity.fromMap(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final schemaVersion = _parseIntField(
      map,
      'schemaVersion',
      currentSchemaVersion,
      min: 1,
      max: 1000,
      onCorruptEntry: onCorruptEntry,
    );

    final customPalettes = <ThemePaletteData>[];
    final rawCustom = map['customPalettes'];
    if (rawCustom is List<dynamic>) {
      for (final item in rawCustom) {
        final itemMap = _asStringKeyedMap(item);
        if (itemMap != null) {
          try {
            customPalettes.add(ThemePaletteData.fromJson(itemMap));
          } catch (e) {
            onCorruptEntry?.call('Paleta corrupta omitida: $e');
          }
        } else {
          onCorruptEntry?.call(
            'Elemento de customPalettes con formato invalido omitido.',
          );
        }
      }
    } else if (rawCustom != null) {
      onCorruptEntry?.call(
        'Campo "customPalettes" con formato invalido omitido.',
      );
    }

    final sessionHistory = <PracticeReportEntity>[];
    final rawSessions = map['sessionHistory'];
    if (rawSessions is List<dynamic>) {
      for (final item in rawSessions) {
        final itemMap = _asStringKeyedMap(item);
        if (itemMap != null) {
          try {
            sessionHistory.add(PracticeReportEntity.fromMap(itemMap));
          } catch (e) {
            onCorruptEntry?.call('Sesion de practica corrupta omitida: $e');
          }
        } else {
          onCorruptEntry?.call(
            'Elemento de sessionHistory con formato invalido omitido.',
          );
        }
      }
    } else if (rawSessions != null) {
      onCorruptEntry?.call(
        'Campo "sessionHistory" con formato invalido omitido.',
      );
    }

    final recordingHistory = <PracticeRecordingEntity>[];
    final rawRecordings = map['recordingHistory'];
    if (rawRecordings is List<dynamic>) {
      for (final item in rawRecordings) {
        final itemMap = _asStringKeyedMap(item);
        if (itemMap != null) {
          try {
            recordingHistory.add(PracticeRecordingEntity.fromMap(itemMap));
          } catch (e) {
            onCorruptEntry?.call('Grabacion corrupta omitida: $e');
          }
        } else {
          onCorruptEntry?.call(
            'Elemento de recordingHistory con formato invalido omitido.',
          );
        }
      }
    } else if (rawRecordings != null) {
      onCorruptEntry?.call(
        'Campo "recordingHistory" con formato invalido omitido.',
      );
    }

    MultiTrackSessionEntity? multiTrackSession;
    final rawMultiTrack = map['multiTrackSession'];
    final multiTrackMap = _asStringKeyedMap(rawMultiTrack);
    if (multiTrackMap != null) {
      try {
        multiTrackSession = MultiTrackSessionEntity.fromMap(multiTrackMap);
      } catch (e) {
        onCorruptEntry?.call('Sesion multipista corrupta omitida: $e');
      }
    } else if (rawMultiTrack != null) {
      onCorruptEntry?.call('Sesion multipista con formato invalido omitida.');
    }

    final tuningPresets = <TuningPresetEntity>[];
    final rawPresets = map['tuningPresets'];
    if (rawPresets is List<dynamic>) {
      for (final item in rawPresets) {
        final itemMap = _asStringKeyedMap(item);
        if (itemMap != null) {
          try {
            tuningPresets.add(TuningPresetEntity.fromMap(itemMap));
          } catch (e) {
            onCorruptEntry?.call('Preset de afinacion corrupto omitido: $e');
          }
        } else {
          onCorruptEntry?.call(
            'Elemento de tuningPresets con formato invalido omitido.',
          );
        }
      }
    } else if (rawPresets != null) {
      onCorruptEntry?.call(
        'Campo "tuningPresets" con formato invalido omitido.',
      );
    }

    final workspaceScores = <SongPackage>[];
    final rawScores = map['workspaceScores'];
    if (rawScores is List<dynamic>) {
      for (final item in rawScores) {
        final itemMap = _asStringKeyedMap(item);
        if (itemMap != null) {
          try {
            workspaceScores.add(SongPackage.fromMap(itemMap));
          } catch (e) {
            onCorruptEntry?.call('Partitura corrupta omitida: $e');
          }
        } else {
          onCorruptEntry?.call(
            'Elemento de workspaceScores con formato invalido omitido.',
          );
        }
      }
    } else if (rawScores != null) {
      onCorruptEntry?.call(
        'Campo "workspaceScores" con formato invalido omitido.',
      );
    }

    LearnerProfileEntity learnerProfile = LearnerProfileEntity.adult();
    final rawProfile = map['learnerProfile'];
    final profileMap = _asStringKeyedMap(rawProfile);
    if (profileMap != null) {
      try {
        learnerProfile = LearnerProfileEntity.fromJson(profileMap);
      } catch (e) {
        onCorruptEntry?.call(
          'Perfil de aprendizaje corrupto restaurado a default: $e',
        );
      }
    } else if (rawProfile != null) {
      onCorruptEntry?.call(
        'Campo "learnerProfile" con formato invalido restaurado a default.',
      );
    }

    final rawWorkspace = map['activeWorkspace'];
    String? workspaceKey;
    if (rawWorkspace is String) {
      workspaceKey = rawWorkspace;
    } else if (rawWorkspace != null) {
      onCorruptEntry?.call(
        'Campo "activeWorkspace" invalido ($rawWorkspace); restaurado a default.',
      );
    }
    final activeWorkspace = WorkspaceType.fromSerializedKey(workspaceKey);

    MicrophoneCalibrationProfile micCalibrationProfile =
        const MicrophoneCalibrationProfile();
    final rawMicProfile = map['micCalibrationProfile'];
    final micMap = _asStringKeyedMap(rawMicProfile);
    if (micMap != null) {
      try {
        micCalibrationProfile = MicrophoneCalibrationProfile.fromJson(micMap);
      } catch (e) {
        onCorruptEntry?.call(
          'Calibracion de microfono corrupta restaurada a default: $e',
        );
      }
    } else if (rawMicProfile != null) {
      onCorruptEntry?.call(
        'Campo "micCalibrationProfile" invalido restaurado a default.',
      );
    }

    AcousticRigorProfile acousticRigorProfile = const AcousticRigorProfile();
    final rawRigorProfile = map['acousticRigorProfile'];
    final rigorMap = _asStringKeyedMap(rawRigorProfile);
    if (rigorMap != null) {
      try {
        acousticRigorProfile = AcousticRigorProfile.fromJson(rigorMap);
      } catch (e) {
        onCorruptEntry?.call(
          'Perfil de rigor acustico corrupto restaurado a default: $e',
        );
      }
    } else if (rawRigorProfile != null) {
      onCorruptEntry?.call(
        'Campo "acousticRigorProfile" invalido restaurado a default.',
      );
    }

    WorkspaceConfigurationEntity? workspaceConfiguration;
    final rawWorkspaceConfig = map['workspaceConfiguration'];
    final wsConfigMap = _asStringKeyedMap(rawWorkspaceConfig);
    if (wsConfigMap != null) {
      try {
        workspaceConfiguration = WorkspaceConfigurationEntity.fromMap(
          wsConfigMap,
        );
      } catch (e) {
        onCorruptEntry?.call('Configuracion de workspace corrupta omitida: $e');
      }
    } else if (rawWorkspaceConfig != null) {
      onCorruptEntry?.call('Campo "workspaceConfiguration" invalido omitido.');
    }

    MixerConsoleEntity? mixerConsole;
    final rawMixer = map['mixerConsole'];
    final mixerMap = _asStringKeyedMap(rawMixer);
    if (mixerMap != null) {
      try {
        mixerConsole = MixerConsoleEntity.fromMap(mixerMap);
      } catch (e) {
        onCorruptEntry?.call('Configuracion de mezclador corrupta omitida: $e');
      }
    } else if (rawMixer != null) {
      onCorruptEntry?.call('Campo "mixerConsole" invalido omitido.');
    }

    final earTrainingItemsJson = <String, Map<String, dynamic>>{};
    final rawEarItems = map['earTrainingItemsJson'];
    if (rawEarItems is Map) {
      for (final entry in rawEarItems.entries) {
        final key = entry.key;
        final valMap = _asStringKeyedMap(entry.value);
        if (key is String && valMap != null) {
          earTrainingItemsJson[key] = valMap;
        } else {
          onCorruptEntry?.call(
            'Entrada invalida en earTrainingItemsJson omitida.',
          );
        }
      }
    } else if (rawEarItems != null) {
      onCorruptEntry?.call('Campo "earTrainingItemsJson" invalido omitido.');
    }

    final taskStatuses = <String, String>{};
    final rawTaskStatuses = map['taskStatuses'];
    if (rawTaskStatuses is Map) {
      for (final entry in rawTaskStatuses.entries) {
        if (entry.key is String && entry.value is String) {
          taskStatuses[entry.key as String] = entry.value as String;
        } else {
          onCorruptEntry?.call('Entrada invalida en taskStatuses omitida.');
        }
      }
    } else if (rawTaskStatuses != null) {
      onCorruptEntry?.call('Campo "taskStatuses" invalido omitido.');
    }

    final completedLessonIds = <String>[];
    final rawLessons = map['completedLessonIds'];
    if (rawLessons is List<dynamic>) {
      for (final item in rawLessons) {
        if (item is String) {
          completedLessonIds.add(item);
        } else {
          onCorruptEntry?.call(
            'Elemento invalido en completedLessonIds omitido.',
          );
        }
      }
    } else if (rawLessons != null) {
      onCorruptEntry?.call('Campo "completedLessonIds" invalido omitido.');
    }

    final rawDisplayMode = map['displayMode'];
    AppDisplayMode displayMode = AppDisplayMode.conservatoryPro;
    if (rawDisplayMode != null) {
      final idx = AppDisplayMode.values.indexWhere(
        (d) => d.name == rawDisplayMode,
      );
      if (idx >= 0) {
        displayMode = AppDisplayMode.values[idx];
      } else {
        onCorruptEntry?.call(
          'Campo "displayMode" invalido ($rawDisplayMode); restaurado a default.',
        );
      }
    }

    CrossfaderCurve crossfaderCurve = CrossfaderCurve.equalPower;
    final rawCurve = map['crossfaderCurve'];
    if (rawCurve is String) {
      final idx = CrossfaderCurve.values.indexWhere((c) => c.name == rawCurve);
      if (idx >= 0) {
        crossfaderCurve = CrossfaderCurve.values[idx];
      } else {
        onCorruptEntry?.call(
          'Campo "crossfaderCurve" invalido ($rawCurve); restaurado a default.',
        );
      }
    } else if (rawCurve != null) {
      onCorruptEntry?.call(
        'Campo "crossfaderCurve" con formato invalido restaurado a default.',
      );
    }

    return AppUserSettingsEntity(
      schemaVersion: schemaVersion,
      referencePitch: _parseDoubleField(
        map,
        'referencePitch',
        440.0,
        min: 415.0,
        max: 466.0,
        fallbackKey: 'referencePitchHz',
        onCorruptEntry: onCorruptEntry,
      ),
      selectedThemeId: _parseStringField(
        map,
        'selectedThemeId',
        'obsidian_studio',
        onCorruptEntry: onCorruptEntry,
      ),
      activeStudioThemeId: _parseStringField(
        map,
        'activeStudioThemeId',
        'studio_oled_monochrome',
        onCorruptEntry: onCorruptEntry,
      ),
      selectedInstrumentId: _parseStringField(
        map,
        'selectedInstrumentId',
        'flute',
        onCorruptEntry: onCorruptEntry,
      ),
      bpm: _parseIntField(
        map,
        'bpm',
        68,
        min: 20,
        max: 300,
        onCorruptEntry: onCorruptEntry,
      ),
      isSmartWaitEnabled: _parseBoolField(
        map,
        'isSmartWaitEnabled',
        false,
        onCorruptEntry: onCorruptEntry,
      ),
      displayMode: displayMode,
      selectedTemperamentId: _parseStringField(
        map,
        'selectedTemperamentId',
        'equal',
        onCorruptEntry: onCorruptEntry,
      ),
      temperamentRootKey: _parseIntField(
        map,
        'temperamentRootKey',
        0,
        min: 0,
        max: 11,
        onCorruptEntry: onCorruptEntry,
      ),
      customPalettes: customPalettes,
      sessionHistory: sessionHistory,
      recordingHistory: recordingHistory,
      multiTrackSession: multiTrackSession,
      tuningPresets: tuningPresets,
      workspaceScores: workspaceScores,
      learnerProfile: learnerProfile,
      activeWorkspace: activeWorkspace,
      micCalibrationProfile: micCalibrationProfile,
      acousticRigorProfile: acousticRigorProfile,
      dspEngineName: _parseStringField(
        map,
        'dspEngineName',
        'Tartini DSP 2.1',
        onCorruptEntry: onCorruptEntry,
      ),
      targetRenderFps: _parseIntField(
        map,
        'targetRenderFps',
        60,
        min: 15,
        max: 240,
        onCorruptEntry: onCorruptEntry,
      ),
      centsPrecision: _parseDoubleField(
        map,
        'centsPrecision',
        0.1,
        min: 0.01,
        max: 10.0,
        onCorruptEntry: onCorruptEntry,
      ),
      workspaceConfiguration: workspaceConfiguration,
      earTrainingItemsJson: earTrainingItemsJson,
      taskStatuses: taskStatuses,
      completedLessonIds: completedLessonIds,
      mixerConsole: mixerConsole,
      activeScoreId: _parseNullableStringField(
        map,
        'activeScoreId',
        onCorruptEntry: onCorruptEntry,
      ),
      crossfaderCurve: crossfaderCurve,
      pitchRangePercent: _parseDoubleField(
        map,
        'pitchRangePercent',
        8.0,
        min: 1.0,
        max: 100.0,
        onCorruptEntry: onCorruptEntry,
      ),
      defaultKeyLock: _parseBoolField(
        map,
        'defaultKeyLock',
        true,
        onCorruptEntry: onCorruptEntry,
      ),
      jogSensitivity: _parseDoubleField(
        map,
        'jogSensitivity',
        1.0,
        min: 0.1,
        max: 10.0,
        onCorruptEntry: onCorruptEntry,
      ),
      activeSoundFontPath: _parseNullableStringField(
        map,
        'activeSoundFontPath',
        onCorruptEntry: onCorruptEntry,
      ),
      metronomeTimbre: _parseStringField(
        map,
        'metronomeTimbre',
        'woodblock',
        onCorruptEntry: onCorruptEntry,
      ),
      metronomeVolume: _parseDoubleField(
        map,
        'metronomeVolume',
        1.0,
        min: 0.0,
        max: 2.0,
        onCorruptEntry: onCorruptEntry,
      ),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory AppUserSettingsEntity.fromJson(
    String source, {
    void Function(String message)? onCorruptEntry,
  }) {
    final decoded = jsonDecode(source);
    final map = _asStringKeyedMap(decoded);
    if (map == null) {
      throw const FormatException(
        'La raiz del JSON de configuracion debe ser un objeto',
      );
    }
    return AppUserSettingsEntity.fromMap(map, onCorruptEntry: onCorruptEntry);
  }
}
