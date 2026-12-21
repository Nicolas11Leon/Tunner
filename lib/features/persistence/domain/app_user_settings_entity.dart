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
import 'app_user_settings_parse_helpers.dart';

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
    this.displayMode = AppDisplayMode.essential,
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

  factory AppUserSettingsEntity.fromMap(
    Map<String, dynamic> map, {
    void Function(String message)? onCorruptEntry,
  }) {
    final schemaVersion = AppUserSettingsParseHelpers.parseIntField(
      map,
      'schemaVersion',
      currentSchemaVersion,
      min: 1,
      max: 1000,
      onCorruptEntry: onCorruptEntry,
    );

    final rawDisplayMode = map['displayMode'];
    AppDisplayMode displayMode = AppDisplayMode.essential;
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

    return AppUserSettingsEntity(
      schemaVersion: schemaVersion,
      referencePitch: AppUserSettingsParseHelpers.parseDoubleField(
        map,
        'referencePitch',
        440.0,
        min: 415.0,
        max: 466.0,
        fallbackKey: 'referencePitchHz',
        onCorruptEntry: onCorruptEntry,
      ),
      selectedThemeId: AppUserSettingsParseHelpers.parseStringField(
        map,
        'selectedThemeId',
        'obsidian_studio',
        onCorruptEntry: onCorruptEntry,
      ),
      activeStudioThemeId: AppUserSettingsParseHelpers.parseStringField(
        map,
        'activeStudioThemeId',
        'studio_oled_monochrome',
        onCorruptEntry: onCorruptEntry,
      ),
      selectedInstrumentId: AppUserSettingsParseHelpers.parseStringField(
        map,
        'selectedInstrumentId',
        'flute',
        onCorruptEntry: onCorruptEntry,
      ),
      bpm: AppUserSettingsParseHelpers.parseIntField(
        map,
        'bpm',
        68,
        min: 20,
        max: 300,
        onCorruptEntry: onCorruptEntry,
      ),
      isSmartWaitEnabled: AppUserSettingsParseHelpers.parseBoolField(
        map,
        'isSmartWaitEnabled',
        false,
        onCorruptEntry: onCorruptEntry,
      ),
      displayMode: displayMode,
      selectedTemperamentId: AppUserSettingsParseHelpers.parseStringField(
        map,
        'selectedTemperamentId',
        'equal',
        onCorruptEntry: onCorruptEntry,
      ),
      temperamentRootKey: AppUserSettingsParseHelpers.parseIntField(
        map,
        'temperamentRootKey',
        0,
        min: 0,
        max: 11,
        onCorruptEntry: onCorruptEntry,
      ),
      customPalettes: AppUserSettingsParseHelpers.parseCustomPalettes(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      sessionHistory: AppUserSettingsParseHelpers.parseSessionHistory(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      recordingHistory: AppUserSettingsParseHelpers.parseRecordingHistory(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      multiTrackSession: AppUserSettingsParseHelpers.parseMultiTrackSession(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      tuningPresets: AppUserSettingsParseHelpers.parseTuningPresets(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      workspaceScores: AppUserSettingsParseHelpers.parseWorkspaceScores(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      learnerProfile: AppUserSettingsParseHelpers.parseLearnerProfile(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      activeWorkspace: AppUserSettingsParseHelpers.parseActiveWorkspace(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      micCalibrationProfile:
          AppUserSettingsParseHelpers.parseMicCalibrationProfile(
            map,
            onCorruptEntry: onCorruptEntry,
          ),
      acousticRigorProfile:
          AppUserSettingsParseHelpers.parseAcousticRigorProfile(
            map,
            onCorruptEntry: onCorruptEntry,
          ),
      dspEngineName: AppUserSettingsParseHelpers.parseStringField(
        map,
        'dspEngineName',
        'Tartini DSP 2.1',
        onCorruptEntry: onCorruptEntry,
      ),
      targetRenderFps: AppUserSettingsParseHelpers.parseIntField(
        map,
        'targetRenderFps',
        60,
        min: 15,
        max: 240,
        onCorruptEntry: onCorruptEntry,
      ),
      centsPrecision: AppUserSettingsParseHelpers.parseDoubleField(
        map,
        'centsPrecision',
        0.1,
        min: 0.01,
        max: 10.0,
        onCorruptEntry: onCorruptEntry,
      ),
      workspaceConfiguration:
          AppUserSettingsParseHelpers.parseWorkspaceConfiguration(
            map,
            onCorruptEntry: onCorruptEntry,
          ),
      earTrainingItemsJson:
          AppUserSettingsParseHelpers.parseEarTrainingItemsJson(
            map,
            onCorruptEntry: onCorruptEntry,
          ),
      taskStatuses: AppUserSettingsParseHelpers.parseTaskStatuses(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      completedLessonIds: AppUserSettingsParseHelpers.parseCompletedLessonIds(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      mixerConsole: AppUserSettingsParseHelpers.parseMixerConsole(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      activeScoreId: AppUserSettingsParseHelpers.parseNullableStringField(
        map,
        'activeScoreId',
        onCorruptEntry: onCorruptEntry,
      ),
      crossfaderCurve: AppUserSettingsParseHelpers.parseCrossfaderCurve(
        map,
        onCorruptEntry: onCorruptEntry,
      ),
      pitchRangePercent: AppUserSettingsParseHelpers.parseDoubleField(
        map,
        'pitchRangePercent',
        8.0,
        min: 1.0,
        max: 100.0,
        onCorruptEntry: onCorruptEntry,
      ),
      defaultKeyLock: AppUserSettingsParseHelpers.parseBoolField(
        map,
        'defaultKeyLock',
        true,
        onCorruptEntry: onCorruptEntry,
      ),
      jogSensitivity: AppUserSettingsParseHelpers.parseDoubleField(
        map,
        'jogSensitivity',
        1.0,
        min: 0.1,
        max: 10.0,
        onCorruptEntry: onCorruptEntry,
      ),
      activeSoundFontPath: AppUserSettingsParseHelpers.parseNullableStringField(
        map,
        'activeSoundFontPath',
        onCorruptEntry: onCorruptEntry,
      ),
      metronomeTimbre: AppUserSettingsParseHelpers.parseStringField(
        map,
        'metronomeTimbre',
        'woodblock',
        onCorruptEntry: onCorruptEntry,
      ),
      metronomeVolume: AppUserSettingsParseHelpers.parseDoubleField(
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
    final map = AppUserSettingsParseHelpers.asStringKeyedMap(decoded);
    if (map == null) {
      throw const FormatException(
        'La raiz del JSON de configuracion debe ser un objeto',
      );
    }
    return AppUserSettingsEntity.fromMap(map, onCorruptEntry: onCorruptEntry);
  }
}
