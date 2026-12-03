import 'package:flutter/material.dart';
import '../../../tuner_viewmodel.dart';
import '../../../song_library/domain/song_package_entity.dart';
import '../../../instrument/domain/instrument_profile_entity.dart';
import '../../../practice_recorder/domain/practice_recording_entity.dart';
import '../../../tuner/domain/tuning_preset_entity.dart';
import '../../../../core/design_system/studio_design_system.dart';

class GuardedShortcutAction<T extends Intent> extends Action<T> {
  final bool Function() isEnabledCheck;
  final Object? Function(T intent) onInvokeAction;

  GuardedShortcutAction({
    required this.isEnabledCheck,
    required this.onInvokeAction,
  });

  @override
  bool isEnabled(T intent) => isEnabledCheck();

  @override
  bool consumesKey(T intent) => isEnabledCheck();

  @override
  Object? invoke(T intent) => onInvokeAction(intent);
}

@immutable
class InstrumentSnapshot {
  final String id;
  final String name;
  final String clefSymbol;
  final String familyDisplayName;
  final String keyDisplayName;

  const InstrumentSnapshot({
    required this.id,
    required this.name,
    required this.clefSymbol,
    required this.familyDisplayName,
    required this.keyDisplayName,
  });

  factory InstrumentSnapshot.fromProfile(InstrumentProfileEntity profile) {
    return InstrumentSnapshot(
      id: profile.id,
      name: profile.name,
      clefSymbol: profile.clef.symbol,
      familyDisplayName: profile.family.displayName,
      keyDisplayName: profile.key.displayName,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is InstrumentSnapshot &&
        other.id == id &&
        other.name == name &&
        other.clefSymbol == clefSymbol &&
        other.familyDisplayName == familyDisplayName &&
        other.keyDisplayName == keyDisplayName;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, clefSymbol, familyDisplayName, keyDisplayName);
}

@immutable
class NavigationSectionListsSnapshot {
  final List<SongPackage> workspaceScores;
  final List<PracticeRecordingEntity> recordingHistory;
  final List<TuningPresetEntity> customTuningPresets;

  const NavigationSectionListsSnapshot({
    required this.workspaceScores,
    required this.recordingHistory,
    required this.customTuningPresets,
  });

  factory NavigationSectionListsSnapshot.fromViewModel(TunerViewModel vm) {
    return NavigationSectionListsSnapshot(
      workspaceScores: vm.workspaceScores,
      recordingHistory: vm.recordingHistory,
      customTuningPresets: vm.customTuningPresets,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! NavigationSectionListsSnapshot) return false;
    if (other.workspaceScores.length != workspaceScores.length ||
        other.recordingHistory.length != recordingHistory.length ||
        other.customTuningPresets.length != customTuningPresets.length) {
      return false;
    }
    for (int i = 0; i < workspaceScores.length; i++) {
      final SongPackage a = workspaceScores[i];
      final SongPackage b = other.workspaceScores[i];
      if (a.id != b.id || a.title != b.title || a.defaultBpm != b.defaultBpm) {
        return false;
      }
    }
    for (int i = 0; i < recordingHistory.length; i++) {
      final PracticeRecordingEntity a = recordingHistory[i];
      final PracticeRecordingEntity b = other.recordingHistory[i];
      if (a.id != b.id ||
          a.songTitle != b.songTitle ||
          a.duration != b.duration ||
          a.filePath != b.filePath ||
          a.bpm != b.bpm) {
        return false;
      }
    }
    for (int i = 0; i < customTuningPresets.length; i++) {
      final TuningPresetEntity a = customTuningPresets[i];
      final TuningPresetEntity b = other.customTuningPresets[i];
      if (a != b) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    workspaceScores.length,
    recordingHistory.length,
    customTuningPresets.length,
  );
}

@immutable
class RightInspectorSnapshot {
  final String packageTitle;
  final bool isDronePlaying;
  final String temperamentName;
  final int totalMeasures;
  final int bpm;

  const RightInspectorSnapshot({
    required this.packageTitle,
    required this.isDronePlaying,
    required this.temperamentName,
    required this.totalMeasures,
    required this.bpm,
  });

  factory RightInspectorSnapshot.fromViewModel(TunerViewModel vm) {
    return RightInspectorSnapshot(
      packageTitle: vm.activePackage.title,
      isDronePlaying: vm.isDronePlaying,
      temperamentName: vm.selectedTemperament.name,
      totalMeasures: vm.totalMeasures,
      bpm: vm.bpm,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RightInspectorSnapshot &&
        other.packageTitle == packageTitle &&
        other.isDronePlaying == isDronePlaying &&
        other.temperamentName == temperamentName &&
        other.totalMeasures == totalMeasures &&
        other.bpm == bpm;
  }

  @override
  int get hashCode => Object.hash(
    packageTitle,
    isDronePlaying,
    temperamentName,
    totalMeasures,
    bpm,
  );
}

@immutable
class LearningTabSnapshot {
  final TunnerThemePalette palette;
  final bool isRecording;
  final bool isMetronomeActive;
  final int bpm;
  final bool isPracticeMode;
  final int practiceEvaluationsCount;
  final bool isSmartWaitEnabled;
  final bool hasActiveGuidedLesson;
  final String? activeLessonTitle;
  final bool isAutoTuneActive;
  final bool isDronePlaying;
  final String droneRootDisplayName;
  final String activeInstrumentId;
  final String learnerProfileId;
  final double centsTolerance;
  final bool showStrobeTuner;
  final bool showMetronome;

  const LearningTabSnapshot({
    required this.palette,
    required this.isRecording,
    required this.isMetronomeActive,
    required this.bpm,
    required this.isPracticeMode,
    required this.practiceEvaluationsCount,
    required this.isSmartWaitEnabled,
    required this.hasActiveGuidedLesson,
    required this.activeLessonTitle,
    required this.isAutoTuneActive,
    required this.isDronePlaying,
    required this.droneRootDisplayName,
    required this.activeInstrumentId,
    required this.learnerProfileId,
    required this.centsTolerance,
    required this.showStrobeTuner,
    required this.showMetronome,
  });

  factory LearningTabSnapshot.fromViewModel(TunerViewModel vm) {
    return LearningTabSnapshot(
      palette: vm.currentPalette,
      isRecording: vm.isRecording,
      isMetronomeActive: vm.isMetronomeActive,
      bpm: vm.bpm,
      isPracticeMode: vm.isPracticeMode,
      practiceEvaluationsCount: vm.practiceEvaluationsCount,
      isSmartWaitEnabled: vm.isSmartWaitEnabled,
      hasActiveGuidedLesson: vm.hasActiveGuidedLesson,
      activeLessonTitle: vm.activeLessonProgress?.lesson.title,
      isAutoTuneActive: vm.isAutoTuneActive,
      isDronePlaying: vm.isDronePlaying,
      droneRootDisplayName: vm.droneConfig.rootDisplayName,
      activeInstrumentId: vm.activeInstrument.id,
      learnerProfileId:
          '${vm.learnerProfile.type.name}:${vm.learnerProfile.title}',
      centsTolerance: vm.centsTolerance,
      showStrobeTuner: vm.workspaceConfiguration.showStrobeTuner,
      showMetronome: vm.workspaceConfiguration.showMetronome,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LearningTabSnapshot &&
        other.palette == palette &&
        other.isRecording == isRecording &&
        other.isMetronomeActive == isMetronomeActive &&
        other.bpm == bpm &&
        other.isPracticeMode == isPracticeMode &&
        other.practiceEvaluationsCount == practiceEvaluationsCount &&
        other.isSmartWaitEnabled == isSmartWaitEnabled &&
        other.hasActiveGuidedLesson == hasActiveGuidedLesson &&
        other.activeLessonTitle == activeLessonTitle &&
        other.isAutoTuneActive == isAutoTuneActive &&
        other.isDronePlaying == isDronePlaying &&
        other.droneRootDisplayName == droneRootDisplayName &&
        other.activeInstrumentId == activeInstrumentId &&
        other.learnerProfileId == learnerProfileId &&
        other.centsTolerance == centsTolerance &&
        other.showStrobeTuner == showStrobeTuner &&
        other.showMetronome == showMetronome;
  }

  @override
  int get hashCode => Object.hash(
    palette,
    isRecording,
    isMetronomeActive,
    bpm,
    isPracticeMode,
    practiceEvaluationsCount,
    isSmartWaitEnabled,
    hasActiveGuidedLesson,
    activeLessonTitle,
    isAutoTuneActive,
    isDronePlaying,
    droneRootDisplayName,
    activeInstrumentId,
    learnerProfileId,
    centsTolerance,
    showStrobeTuner,
    showMetronome,
  );
}
