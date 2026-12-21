import '../../../core/theme/domain/theme_palette_data.dart';
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_crossfader_entity.dart';
import '../../pedagogy_profiles/domain/learner_profile_entity.dart';
import '../../practice_evaluator/domain/practice_report_entity.dart';
import '../../practice_recorder/domain/multitrack_session_entity.dart';
import '../../practice_recorder/domain/practice_recording_entity.dart';
import '../../tuner/domain/acoustic_rigor_profile.dart';
import '../../tuner/domain/microphone_calibration_models.dart';
import '../../tuner/domain/tuning_preset_entity.dart';
import '../../workspaces/domain/workspace_type.dart';

/// Pure Dart defensive deserialization helpers for [AppUserSettingsEntity].
///
/// Kept in a dedicated leaf file to preserve `<= 700 LOC` modularity and
/// strictly acyclic imports (`Tarjan SCC = 0`).
class AppUserSettingsParseHelpers {
  const AppUserSettingsParseHelpers._();

  static int parseIntField(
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

  static double parseDoubleField(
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

  static bool parseBoolField(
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

  static String parseStringField(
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

  static String? parseNullableStringField(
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

  static Map<String, dynamic>? asStringKeyedMap(dynamic raw) {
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

  static List<T> _parseObjectList<T>(
    dynamic rawList, {
    required String fieldName,
    required T Function(Map<String, dynamic>) fromMap,
    required String invalidItemMessage,
    required String Function(Object error) itemErrorMessage,
    void Function(String message)? onCorruptEntry,
  }) {
    final result = <T>[];
    if (rawList is List<dynamic>) {
      for (final item in rawList) {
        final itemMap = asStringKeyedMap(item);
        if (itemMap != null) {
          try {
            result.add(fromMap(itemMap));
          } catch (e) {
            onCorruptEntry?.call(itemErrorMessage(e));
          }
        } else {
          onCorruptEntry?.call(invalidItemMessage);
        }
      }
    } else if (rawList != null) {
      onCorruptEntry?.call('Campo "$fieldName" con formato invalido omitido.');
    }
    return result;
  }

  static List<ThemePaletteData> parseCustomPalettes(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) => _parseObjectList(
    map['customPalettes'],
    fieldName: 'customPalettes',
    fromMap: ThemePaletteData.fromJson,
    invalidItemMessage:
        'Elemento de customPalettes con formato invalido omitido.',
    itemErrorMessage: (e) => 'Paleta corrupta omitida: $e',
    onCorruptEntry: onCorruptEntry,
  );

  static List<PracticeReportEntity> parseSessionHistory(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) => _parseObjectList(
    map['sessionHistory'],
    fieldName: 'sessionHistory',
    fromMap: PracticeReportEntity.fromMap,
    invalidItemMessage:
        'Elemento de sessionHistory con formato invalido omitido.',
    itemErrorMessage: (e) => 'Sesion de practica corrupta omitida: $e',
    onCorruptEntry: onCorruptEntry,
  );

  static List<PracticeRecordingEntity> parseRecordingHistory(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) => _parseObjectList(
    map['recordingHistory'],
    fieldName: 'recordingHistory',
    fromMap: PracticeRecordingEntity.fromMap,
    invalidItemMessage:
        'Elemento de recordingHistory con formato invalido omitido.',
    itemErrorMessage: (e) => 'Grabacion corrupta omitida: $e',
    onCorruptEntry: onCorruptEntry,
  );

  static MultiTrackSessionEntity? parseMultiTrackSession(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['multiTrackSession'];
    final itemMap = asStringKeyedMap(raw);
    if (itemMap != null) {
      try {
        return MultiTrackSessionEntity.fromMap(itemMap);
      } catch (e) {
        onCorruptEntry?.call('Sesion multipista corrupta omitida: $e');
      }
    } else if (raw != null) {
      onCorruptEntry?.call('Sesion multipista con formato invalido omitida.');
    }
    return null;
  }

  static List<TuningPresetEntity> parseTuningPresets(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) => _parseObjectList(
    map['tuningPresets'],
    fieldName: 'tuningPresets',
    fromMap: TuningPresetEntity.fromMap,
    invalidItemMessage:
        'Elemento de tuningPresets con formato invalido omitido.',
    itemErrorMessage: (e) => 'Preset de afinacion corrupto omitido: $e',
    onCorruptEntry: onCorruptEntry,
  );

  static List<SongPackage> parseWorkspaceScores(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) => _parseObjectList(
    map['workspaceScores'],
    fieldName: 'workspaceScores',
    fromMap: SongPackage.fromMap,
    invalidItemMessage:
        'Elemento de workspaceScores con formato invalido omitido.',
    itemErrorMessage: (e) => 'Partitura corrupta omitida: $e',
    onCorruptEntry: onCorruptEntry,
  );

  static LearnerProfileEntity parseLearnerProfile(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['learnerProfile'];
    final itemMap = asStringKeyedMap(raw);
    if (itemMap != null) {
      try {
        return LearnerProfileEntity.fromJson(itemMap);
      } catch (e) {
        onCorruptEntry?.call(
          'Perfil de aprendizaje corrupto restaurado a default: $e',
        );
      }
    } else if (raw != null) {
      onCorruptEntry?.call(
        'Campo "learnerProfile" con formato invalido restaurado a default.',
      );
    }
    return LearnerProfileEntity.adult();
  }

  static WorkspaceType parseActiveWorkspace(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['activeWorkspace'];
    String? workspaceKey;
    if (raw is String) {
      workspaceKey = raw;
    } else if (raw != null) {
      onCorruptEntry?.call(
        'Campo "activeWorkspace" invalido ($raw); restaurado a default.',
      );
    }
    return WorkspaceType.fromSerializedKey(workspaceKey);
  }

  static MicrophoneCalibrationProfile parseMicCalibrationProfile(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['micCalibrationProfile'];
    final itemMap = asStringKeyedMap(raw);
    if (itemMap != null) {
      try {
        return MicrophoneCalibrationProfile.fromJson(itemMap);
      } catch (e) {
        onCorruptEntry?.call(
          'Calibracion de microfono corrupta restaurada a default: $e',
        );
      }
    } else if (raw != null) {
      onCorruptEntry?.call(
        'Campo "micCalibrationProfile" invalido restaurado a default.',
      );
    }
    return const MicrophoneCalibrationProfile();
  }

  static AcousticRigorProfile parseAcousticRigorProfile(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['acousticRigorProfile'];
    final itemMap = asStringKeyedMap(raw);
    if (itemMap != null) {
      try {
        return AcousticRigorProfile.fromJson(itemMap);
      } catch (e) {
        onCorruptEntry?.call(
          'Perfil de rigor acustico corrupto restaurado a default: $e',
        );
      }
    } else if (raw != null) {
      onCorruptEntry?.call(
        'Campo "acousticRigorProfile" invalido restaurado a default.',
      );
    }
    return const AcousticRigorProfile();
  }

  static WorkspaceConfigurationEntity? parseWorkspaceConfiguration(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['workspaceConfiguration'];
    final itemMap = asStringKeyedMap(raw);
    if (itemMap != null) {
      try {
        return WorkspaceConfigurationEntity.fromMap(itemMap);
      } catch (e) {
        onCorruptEntry?.call('Configuracion de workspace corrupta omitida: $e');
      }
    } else if (raw != null) {
      onCorruptEntry?.call('Campo "workspaceConfiguration" invalido omitido.');
    }
    return null;
  }

  static MixerConsoleEntity? parseMixerConsole(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['mixerConsole'];
    final itemMap = asStringKeyedMap(raw);
    if (itemMap != null) {
      try {
        return MixerConsoleEntity.fromMap(itemMap);
      } catch (e) {
        onCorruptEntry?.call('Configuracion de mezclador corrupta omitida: $e');
      }
    } else if (raw != null) {
      onCorruptEntry?.call('Campo "mixerConsole" invalido omitido.');
    }
    return null;
  }

  static Map<String, Map<String, dynamic>> parseEarTrainingItemsJson(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final result = <String, Map<String, dynamic>>{};
    final raw = map['earTrainingItemsJson'];
    if (raw is Map) {
      for (final entry in raw.entries) {
        final key = entry.key;
        final valMap = asStringKeyedMap(entry.value);
        if (key is String && valMap != null) {
          result[key] = valMap;
        } else {
          onCorruptEntry?.call(
            'Entrada invalida en earTrainingItemsJson omitida.',
          );
        }
      }
    } else if (raw != null) {
      onCorruptEntry?.call('Campo "earTrainingItemsJson" invalido omitido.');
    }
    return result;
  }

  static Map<String, String> parseTaskStatuses(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final result = <String, String>{};
    final raw = map['taskStatuses'];
    if (raw is Map) {
      for (final entry in raw.entries) {
        if (entry.key is String && entry.value is String) {
          result[entry.key as String] = entry.value as String;
        } else {
          onCorruptEntry?.call('Entrada invalida en taskStatuses omitida.');
        }
      }
    } else if (raw != null) {
      onCorruptEntry?.call('Campo "taskStatuses" invalido omitido.');
    }
    return result;
  }

  static List<String> parseCompletedLessonIds(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final result = <String>[];
    final raw = map['completedLessonIds'];
    if (raw is List<dynamic>) {
      for (final item in raw) {
        if (item is String) {
          result.add(item);
        } else {
          onCorruptEntry?.call(
            'Elemento invalido en completedLessonIds omitido.',
          );
        }
      }
    } else if (raw != null) {
      onCorruptEntry?.call('Campo "completedLessonIds" invalido omitido.');
    }
    return result;
  }

  static CrossfaderCurve parseCrossfaderCurve(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final raw = map['crossfaderCurve'];
    if (raw is String) {
      final idx = CrossfaderCurve.values.indexWhere((c) => c.name == raw);
      if (idx >= 0) {
        return CrossfaderCurve.values[idx];
      }
      onCorruptEntry?.call(
        'Campo "crossfaderCurve" invalido ($raw); restaurado a default.',
      );
    } else if (raw != null) {
      onCorruptEntry?.call(
        'Campo "crossfaderCurve" con formato invalido restaurado a default.',
      );
    }
    return CrossfaderCurve.equalPower;
  }
}
