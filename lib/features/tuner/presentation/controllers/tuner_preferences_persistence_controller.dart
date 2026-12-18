import 'dart:async';
import 'dart:convert';

import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/core/music_domain/temperament_engine.dart';
import '../../../../core/theme/tunner_theme.dart';
import '../../../instrument/domain/instrument_profile_entity.dart';
import '../../../persistence/domain/app_user_settings_entity.dart';
import '../../../workspaces/domain/workspace_type.dart';
import '../../domain/tuning_preset_entity.dart';
import 'tuner_vm_context.dart';

/// Controlador cohesivo responsable de la configuración de espacios de trabajo,
/// temas y paletas visuales, modo de visualización y persistencia local offline.
class TunerPreferencesPersistenceController {
  final TunerVmContext _ctx;

  TunerPreferencesPersistenceController(this._ctx);

  List<TunnerThemePalette> get availablePalettes => [
    ...TunnerThemePalette.allPresets,
    ..._ctx.customPalettes,
  ];

  void setActiveStudioThemeId(String id) {
    if (_ctx.isDisposed) return;
    final normalized = id.trim();
    if (normalized.isEmpty) return;

    final lower = normalized.toLowerCase();
    final isLightSkin =
        lower.contains('light') ||
        lower.contains('ivory') ||
        lower.contains('daylight');
    final targetMode = isLightSkin
        ? TunnerThemeMode.nordicFrost
        : TunnerThemeMode.obsidianStudio;
    final targetPalette = TunnerThemePalette.fromMode(targetMode);

    if (_ctx.activeStudioThemeId == normalized &&
        _ctx.themeMode == targetMode &&
        _ctx.currentPalette.id == targetPalette.id) {
      return;
    }

    _ctx.activeStudioThemeId = normalized;
    _ctx.themeMode = targetMode;
    _ctx.currentPalette = targetPalette;
    _ctx.onStudioThemeIdChanged?.call(normalized);
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  void setDisplayMode(AppDisplayMode mode) {
    if (_ctx.displayMode != mode) {
      _ctx.displayMode = mode;
      _ctx.notifyListeners();
      unawaited(triggerAutoSave());
    }
  }

  void toggleDisplayMode() {
    _ctx.displayMode = _ctx.displayMode == AppDisplayMode.essential
        ? AppDisplayMode.conservatoryPro
        : AppDisplayMode.essential;
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  void setWorkspace(WorkspaceType workspace) {
    if (_ctx.activeWorkspace != workspace) {
      _ctx.activeWorkspace = workspace;
      if (_ctx.workspaceConfiguration.type != workspace) {
        _ctx.workspaceConfiguration = WorkspaceConfigurationEntity.defaultFor(
          workspace,
        );
      }
      _ctx.notifyListeners();
      unawaited(triggerAutoSave());
    }
  }

  void updateWorkspaceConfiguration(WorkspaceConfigurationEntity config) {
    _ctx.workspaceConfiguration = config;
    _ctx.activeWorkspace = config.type;
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  void updateStudioCustomizations({
    required String dspEngineName,
    required int targetRenderFps,
    required double centsPrecision,
  }) {
    _ctx.dspEngineName = dspEngineName;
    _ctx.targetRenderFps = targetRenderFps;
    _ctx.centsPrecision = centsPrecision;
    _ctx.telemetryBus.setTargetRenderFps(targetRenderFps);
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  String formatCents(double cents) {
    final decimals = _ctx.centsPrecision <= 0.15 ? 2 : 1;
    final sign = cents >= 0 ? '+' : '';
    return '$sign${cents.toStringAsFixed(decimals)}';
  }

  void setPalette(TunnerThemePalette palette) {
    _ctx.currentPalette = palette;
    _ctx.themeMode = palette.mode;
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  void setThemeMode(TunnerThemeMode mode) {
    _ctx.themeMode = mode;
    _ctx.currentPalette = TunnerThemePalette.fromMode(mode);
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  void setPaletteById(String paletteId) {
    final query = paletteId.toLowerCase();
    for (final palette in TunnerThemePalette.allPresets) {
      if (palette.id.toLowerCase() == query ||
          palette.displayName.toLowerCase().contains(query)) {
        setPalette(palette);
        return;
      }
    }
  }

  void addCustomPalette(TunnerThemePalette palette) {
    _ctx.customPalettes.removeWhere((p) => p.id == palette.id);
    _ctx.customPalettes.add(palette);
    _ctx.currentPalette = palette;
    _ctx.themeMode = palette.mode;
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  void updateCustomPalette(TunnerThemePalette palette) {
    final index = _ctx.customPalettes.indexWhere((p) => p.id == palette.id);
    if (index != -1) {
      _ctx.customPalettes[index] = palette;
    } else {
      _ctx.customPalettes.add(palette);
    }
    if (_ctx.currentPalette.id == palette.id) {
      _ctx.currentPalette = palette;
    }
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  void deleteCustomPalette(String paletteId) {
    _ctx.customPalettes.removeWhere((p) => p.id == paletteId);
    if (_ctx.currentPalette.id == paletteId) {
      _ctx.currentPalette = TunnerThemePalette.obsidianStudio;
      _ctx.themeMode = TunnerThemeMode.obsidianStudio;
    }
    _ctx.notifyListeners();
    unawaited(triggerAutoSave());
  }

  bool importPaletteFromJson(String jsonString) {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is Map<String, dynamic>) {
        final imported = TunnerThemePalette.fromJson(decoded);
        addCustomPalette(imported);
        return true;
      }
      return false;
    } catch (e, st) {
      _ctx.logger.warning(
        'TunerViewModel',
        'Error al importar paleta JSON: $e',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  Future<void> loadPersistedState() async {
    await _ctx.recorderController.loadSettingsInto((settings) {
      _ctx.referencePitch = settings.referencePitch.clamp(415.0, 466.0);
      _ctx.isSmartWaitEnabled = settings.isSmartWaitEnabled;
      if (settings.bpm >= 20 && settings.bpm <= 300) {
        _ctx.bpm = settings.bpm;
        _ctx.scorePlaybackCoordinator.bpm = _ctx.bpm.toDouble();
      }

      if (settings.customPalettes.isNotEmpty) {
        _ctx.customPalettes.clear();
        _ctx.customPalettes.addAll(
          settings.customPalettes.map(TunnerThemePalette.fromPaletteData),
        );
      }

      final targetPalette = availablePalettes.firstWhere(
        (p) => p.id == settings.selectedThemeId,
        orElse: () => TunnerThemePalette.obsidianStudio,
      );
      _ctx.currentPalette = targetPalette;
      _ctx.themeMode = targetPalette.mode;

      final restoredStudioThemeId = settings.activeStudioThemeId.trim();
      if (restoredStudioThemeId.isNotEmpty) {
        _ctx.activeStudioThemeId = restoredStudioThemeId;
        _ctx.onStudioThemeIdChanged?.call(_ctx.activeStudioThemeId);
      }

      final targetInstrument = InstrumentProfileEntity.standardInstruments
          .firstWhere(
            (inst) => inst.id == settings.selectedInstrumentId,
            orElse: () => InstrumentProfileEntity.flute,
          );
      _ctx.activeInstrument = targetInstrument;
      _ctx.displayMode = settings.displayMode;
      _ctx.selectedTemperament = TemperamentEngine.getById(
        settings.selectedTemperamentId,
      );
      _ctx.temperamentRootKey = settings.temperamentRootKey;
      _ctx.learnerProfile = settings.learnerProfile;
      _ctx.activeWorkspace = settings.activeWorkspace;
      _ctx.dspEngineName = settings.dspEngineName;
      _ctx.targetRenderFps = settings.targetRenderFps;
      _ctx.centsPrecision = settings.centsPrecision;
      _ctx.workspaceConfiguration =
          settings.workspaceConfiguration ??
          WorkspaceConfigurationEntity.defaultFor(_ctx.activeWorkspace);

      if (settings.sessionHistory.isNotEmpty) {
        _ctx.sessionHistory.clear();
        _ctx.sessionHistory.addAll(settings.sessionHistory);
        _ctx.lastReport = _ctx.sessionHistory.last;
      }

      if (settings.tuningPresets.isNotEmpty) {
        _ctx.tuningPresets.clear();
        _ctx.tuningPresets.addAll(settings.tuningPresets);
      }

      if (settings.workspaceScores.isNotEmpty) {
        _ctx.workspaceScores.clear();
        _ctx.workspaceScores.addAll(settings.workspaceScores);

        SongPackage? restoredActive;
        if (settings.activeScoreId != null) {
          restoredActive = _ctx.workspaceScores
              .where((s) => s.id == settings.activeScoreId)
              .firstOrNull;
        }
        restoredActive ??= _ctx.workspaceScores
            .where((s) => s.id == _ctx.activePackage.id)
            .firstOrNull;
        restoredActive ??= _ctx.workspaceScores.first;
        _ctx.activePackage = restoredActive;
      }

      if (settings.earTrainingItemsJson.isNotEmpty) {
        _ctx.ebbinghausEngine.restoreFromItemsJson(
          settings.earTrainingItemsJson,
        );
      }
      if (settings.taskStatuses.isNotEmpty) {
        _ctx.taskStatuses
          ..clear()
          ..addAll(settings.taskStatuses);
      }
      if (settings.completedLessonIds.isNotEmpty) {
        _ctx.completedLessonIds
          ..clear()
          ..addAll(settings.completedLessonIds);
      }

      if (_ctx.shouldSeedDefaults) {
        seedDefaultWorkspaceIfEmpty();
      }

      if (settings.mixerConsole != null) {
        _ctx.mixerConsole = settings.mixerConsole!;
      } else if (settings.workspaceScores.isNotEmpty) {
        _ctx.mixerConsole = MixerConsoleEntity(
          metronomeTrack: _ctx.mixerConsole.metronomeTrack,
          stems: _ctx.activePackage.tracks,
        );
      }

      _ctx.micProfile = settings.micCalibrationProfile;
      _ctx.acousticRigorProfile = settings.acousticRigorProfile;
      _ctx.isInstrumentIsolationActive =
          _ctx.acousticRigorProfile.enableInstrumentIsolation;
      _ctx.pitchService.updateCalibrationProfile(_ctx.micProfile);
      _ctx.pitchService.setReferencePitch(_ctx.referencePitch);
      _ctx.onSyncInstrumentAcousticFilter?.call();

      _ctx.notifyListeners();
    });
    await _ctx.onStudentProfilesLoad?.call();
  }

  void seedDefaultWorkspaceIfEmpty() {
    if (_ctx.workspaceScores.isEmpty && _ctx.curatedLibrary.isNotEmpty) {
      _ctx.workspaceScores.addAll(_ctx.curatedLibrary.take(3));
    }
    _ctx.recorderController.seedDefaultRecordingsIfEmpty();
    if (_ctx.tuningPresets.isEmpty) {
      _ctx.tuningPresets.addAll([
        TuningPresetEntity(
          id: 'preset_philharmonic_442',
          name: 'Afinación Filarmónica',
          referencePitchHz: 442.0,
          temperamentId: 'equal',
          rootKey: 0,
          description: 'Estándar orquestal europeo moderno (442 Hz)',
          createdAt: DateTime.now().subtract(const Duration(days: 1)),
        ),
        TuningPresetEntity(
          id: 'preset_baroque_415',
          name: 'Afinación Barroca',
          referencePitchHz: 415.0,
          temperamentId: 'werckmeister_iii',
          rootKey: 0,
          description:
              'Afinación historicista barroca a 415 Hz en Werckmeister III',
          createdAt: DateTime.now().subtract(const Duration(days: 2)),
        ),
      ]);
    }
  }

  Future<void> triggerAutoSave() async {
    try {
      await savePersistedState();
    } catch (_) {
      // Background autosave failures are logged by saveSettings; avoid unhandled async errors.
    }
  }

  Future<void> savePersistedState() async {
    final settings = AppUserSettingsEntity(
      referencePitch: _ctx.referencePitch,
      selectedThemeId: _ctx.currentPalette.id,
      activeStudioThemeId: _ctx.activeStudioThemeId,
      selectedInstrumentId: _ctx.activeInstrument.id,
      bpm: _ctx.bpm,
      isSmartWaitEnabled: _ctx.isSmartWaitEnabled,
      displayMode: _ctx.displayMode,
      selectedTemperamentId: _ctx.selectedTemperament.id,
      temperamentRootKey: _ctx.temperamentRootKey,
      customPalettes: _ctx.customPalettes,
      sessionHistory: _ctx.sessionHistory,
      recordingHistory: _ctx.recorderController.rawRecordingHistory,
      multiTrackSession: _ctx.recorderController.multiTrackSession,
      tuningPresets: _ctx.tuningPresets,
      workspaceScores: _ctx.workspaceScores,
      learnerProfile: _ctx.learnerProfile,
      activeWorkspace: _ctx.activeWorkspace,
      micCalibrationProfile: _ctx.micProfile,
      acousticRigorProfile: _ctx.acousticRigorProfile,
      dspEngineName: _ctx.dspEngineName,
      targetRenderFps: _ctx.targetRenderFps,
      centsPrecision: _ctx.centsPrecision,
      workspaceConfiguration: _ctx.workspaceConfiguration,
      earTrainingItemsJson: _ctx.ebbinghausEngine.exportItemsJson(),
      taskStatuses: Map<String, String>.from(_ctx.taskStatuses),
      completedLessonIds: List<String>.from(_ctx.completedLessonIds),
      mixerConsole: _ctx.mixerConsole,
      activeScoreId: _ctx.activePackage.id,
    );
    await Future.wait([
      _ctx.recorderController.saveSettings(settings),
      _ctx.onStudentProfilesSave?.call() ?? Future<void>.value(),
    ]);
  }
}
