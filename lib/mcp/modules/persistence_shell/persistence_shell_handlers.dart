import 'dart:io';
import '../../../core/theme/domain/theme_palette_data.dart';
import '../../../features/navigation/domain/app_tool_item.dart';
import '../../../features/persistence/domain/app_user_settings_entity.dart';
import '../../../features/workspaces/domain/workspace_type.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'persistence_shell_context.dart';

class PersistenceShellMcpHandlers {
  final PersistenceShellMcpContext ctx;

  const PersistenceShellMcpHandlers(this.ctx);

  Future<McpToolResult> handleGetUserSettings(Map<String, dynamic> args) async {
    final settings = await ctx.persistence.loadSettings();
    final fullMap = settings.toMap();

    final rawSections = args['sections'];
    if (rawSections == null) {
      return McpToolResult.json({
        'sections': ['all'],
        'settings': fullMap,
      });
    }

    if (rawSections is! List) {
      throw const McpException.invalidParams(
        'Parameter "sections" must be an array of section names.',
      );
    }

    final filtered = <String, dynamic>{};
    final requested = <String>[];
    for (final raw in rawSections) {
      if (raw is! String) {
        throw const McpException.invalidParams(
          'Each entry in "sections" must be a string.',
        );
      }
      final section = raw.trim().toLowerCase();
      requested.add(section);
      switch (section) {
        case 'audio':
          filtered['audio'] = {
            'referencePitch': settings.referencePitch,
            'bpm': settings.bpm,
            'selectedInstrumentId': settings.selectedInstrumentId,
            'selectedTemperamentId': settings.selectedTemperamentId,
            'temperamentRootKey': settings.temperamentRootKey,
            'dspEngineName': settings.dspEngineName,
            'centsPrecision': settings.centsPrecision,
            'micCalibrationProfile': settings.micCalibrationProfile.toJson(),
            'acousticRigorProfile': settings.acousticRigorProfile.toJson(),
          };
          break;
        case 'workspace':
          filtered['workspace'] = {
            'activeWorkspace': settings.activeWorkspace.serializedKey,
            'displayMode': settings.displayMode.name,
            'targetRenderFps': settings.targetRenderFps,
            'activeScoreId': settings.activeScoreId,
            'workspaceConfiguration':
                (settings.workspaceConfiguration ??
                        WorkspaceConfigurationEntity.defaultFor(
                          settings.activeWorkspace,
                        ))
                    .toMap(),
            'workspaceScoresCount': settings.workspaceScores.length,
          };
          break;
        case 'pedagogy':
          filtered['pedagogy'] = {
            'isSmartWaitEnabled': settings.isSmartWaitEnabled,
            'learnerProfile': settings.learnerProfile.toJson(),
            'earTrainingItemsCount': settings.earTrainingItemsJson.length,
            'taskStatuses': settings.taskStatuses,
            'completedLessonIds': settings.completedLessonIds,
          };
          break;
        case 'themes':
          filtered['themes'] = {
            'selectedThemeId': settings.selectedThemeId,
            'activeStudioThemeId': settings.activeStudioThemeId,
            'customPalettes': settings.customPalettes
                .map(PersistenceShellMcpContext.paletteSummaryJson)
                .toList(growable: false),
          };
          break;
        case 'history':
          filtered['history'] = {
            'sessionHistoryCount': settings.sessionHistory.length,
            'recordingHistoryCount': settings.recordingHistory.length,
            'tuningPresetsCount': settings.tuningPresets.length,
            'hasMultiTrackSession': settings.multiTrackSession != null,
            'hasMixerConsole': settings.mixerConsole != null,
          };
          break;
        default:
          throw McpException.invalidParams(
            'Unknown settings section: "$raw". Allowed: audio, workspace, pedagogy, themes, history.',
          );
      }
    }

    return McpToolResult.json({'sections': requested, 'settings': filtered});
  }

  Future<McpToolResult> handleUpdateUserSettings(
    Map<String, dynamic> args,
  ) async {
    final referencePitch = PersistenceShellMcpContext.optionalDouble(
      args,
      'referencePitch',
    );
    if (referencePitch != null &&
        (referencePitch < 415.0 || referencePitch > 466.0)) {
      throw const McpException.invalidParams(
        'Parameter "referencePitch" must be between 415.0 and 466.0 Hz.',
      );
    }

    final bpm = PersistenceShellMcpContext.optionalInt(args, 'bpm');
    if (bpm != null && (bpm < 20 || bpm > 300)) {
      throw const McpException.invalidParams(
        'Parameter "bpm" must be between 20 and 300.',
      );
    }

    final temperamentRootKey = PersistenceShellMcpContext.optionalInt(
      args,
      'temperamentRootKey',
    );
    if (temperamentRootKey != null &&
        (temperamentRootKey < 0 || temperamentRootKey > 11)) {
      throw const McpException.invalidParams(
        'Parameter "temperamentRootKey" must be between 0 and 11.',
      );
    }

    final targetRenderFps = PersistenceShellMcpContext.optionalInt(
      args,
      'targetRenderFps',
    );
    if (targetRenderFps != null &&
        (targetRenderFps < 30 || targetRenderFps > 144)) {
      throw const McpException.invalidParams(
        'Parameter "targetRenderFps" must be between 30 and 144.',
      );
    }

    final centsPrecision = PersistenceShellMcpContext.optionalDouble(
      args,
      'centsPrecision',
    );
    if (centsPrecision != null &&
        (centsPrecision < 0.1 || centsPrecision > 1.0)) {
      throw const McpException.invalidParams(
        'Parameter "centsPrecision" must be between 0.1 and 1.0.',
      );
    }

    AppDisplayMode? displayMode;
    final displayModeRaw = PersistenceShellMcpContext.optionalString(
      args,
      'displayMode',
    );
    if (displayModeRaw != null) {
      if (displayModeRaw == AppDisplayMode.essential.name) {
        displayMode = AppDisplayMode.essential;
      } else if (displayModeRaw == AppDisplayMode.conservatoryPro.name) {
        displayMode = AppDisplayMode.conservatoryPro;
      } else {
        throw McpException.invalidParams(
          'Invalid displayMode "$displayModeRaw". Allowed: essential, conservatoryPro.',
        );
      }
    }

    final current = await ctx.persistence.loadSettings();
    final updated = current.copyWith(
      referencePitch: referencePitch,
      bpm: bpm,
      selectedInstrumentId: PersistenceShellMcpContext.optionalString(
        args,
        'selectedInstrumentId',
      ),
      selectedTemperamentId: PersistenceShellMcpContext.optionalString(
        args,
        'selectedTemperamentId',
      ),
      temperamentRootKey: temperamentRootKey,
      isSmartWaitEnabled: PersistenceShellMcpContext.optionalBool(
        args,
        'isSmartWaitEnabled',
      ),
      displayMode: displayMode,
      dspEngineName: PersistenceShellMcpContext.optionalString(
        args,
        'dspEngineName',
      ),
      targetRenderFps: targetRenderFps,
      centsPrecision: centsPrecision,
      selectedThemeId: PersistenceShellMcpContext.optionalString(
        args,
        'selectedThemeId',
      ),
      activeStudioThemeId: PersistenceShellMcpContext.optionalString(
        args,
        'activeStudioThemeId',
      ),
      activeScoreId: PersistenceShellMcpContext.optionalString(
        args,
        'activeScoreId',
      ),
    );

    await ctx.persistence.saveSettings(updated);

    final ipcNotified = ctx.facade.onIpcEvent != null;
    ctx.facade.emitIpcEvent('settings.updated', {
      'referencePitch': updated.referencePitch,
      'bpm': updated.bpm,
      'selectedInstrumentId': updated.selectedInstrumentId,
      'selectedTemperamentId': updated.selectedTemperamentId,
      'activeWorkspace': updated.activeWorkspace.serializedKey,
      'displayMode': updated.displayMode.name,
    });

    return McpToolResult.json({
      'updated': true,
      'persistedAtomically': true,
      'ipcNotified': ipcNotified,
      'settings': updated.toMap(),
    });
  }

  Future<McpToolResult> handleResetUserSettings(
    Map<String, dynamic> args,
  ) async {
    final confirm = PersistenceShellMcpContext.optionalBool(args, 'confirm');
    if (confirm != true) {
      throw const McpException.invalidParams(
        'Resetting user settings requires explicit confirmation: set "confirm": true.',
      );
    }

    await ctx.persistence.clearSettings();

    final ipcNotified = ctx.facade.onIpcEvent != null;
    ctx.facade.emitIpcEvent('settings.reset', {
      'reset': true,
      'activeWorkspace':
          AppUserSettingsEntity.defaultSettings.activeWorkspace.serializedKey,
    });

    return McpToolResult.json({
      'reset': true,
      'ipcNotified': ipcNotified,
      'settings': AppUserSettingsEntity.defaultSettings.toMap(),
    });
  }

  Future<McpToolResult> handleSwitchWorkspace(Map<String, dynamic> args) async {
    final workspaceRaw = PersistenceShellMcpContext.requireString(
      args,
      'workspace',
    );
    if (workspaceRaw != 'learning' &&
        workspaceRaw != 'composition' &&
        workspaceRaw != 'production') {
      throw McpException.invalidParams(
        'Invalid workspace "$workspaceRaw". Allowed: learning, composition, production.',
      );
    }

    final workspaceType = WorkspaceType.fromSerializedKey(workspaceRaw);
    var config = WorkspaceConfigurationEntity.defaultFor(workspaceType);

    final rawOverrides = args['configurationOverrides'];
    if (rawOverrides != null) {
      if (rawOverrides is! Map<String, dynamic>) {
        throw const McpException.invalidParams(
          'Parameter "configurationOverrides" must be a JSON object.',
        );
      }
      config = config.copyWith(
        showMetronome: PersistenceShellMcpContext.optionalBool(
          rawOverrides,
          'showMetronome',
        ),
        showStrobeTuner: PersistenceShellMcpContext.optionalBool(
          rawOverrides,
          'showStrobeTuner',
        ),
        showSheetMusicCanvas: PersistenceShellMcpContext.optionalBool(
          rawOverrides,
          'showSheetMusicCanvas',
        ),
        showAcousticSpectrogram: PersistenceShellMcpContext.optionalBool(
          rawOverrides,
          'showAcousticSpectrogram',
        ),
        showChordAnalyzer: PersistenceShellMcpContext.optionalBool(
          rawOverrides,
          'showChordAnalyzer',
        ),
      );
    }

    final current = await ctx.persistence.loadSettings();
    final updated = current.copyWith(
      activeWorkspace: workspaceType,
      workspaceConfiguration: config,
    );
    await ctx.persistence.saveSettings(updated);

    final ipcNotified = ctx.facade.onIpcEvent != null;
    ctx.facade.emitIpcEvent('workspace.switched', {
      'activeWorkspace': workspaceType.serializedKey,
      'displayName': workspaceType.displayName,
      'configuration': config.toMap(),
    });

    return McpToolResult.json({
      'activeWorkspace': workspaceType.serializedKey,
      'displayName': workspaceType.displayName,
      'tagline': workspaceType.tagline,
      'configuration': config.toMap(),
      'ipcNotified': ipcNotified,
    });
  }

  Future<McpToolResult> handleSearchTools(Map<String, dynamic> args) async {
    final query =
        PersistenceShellMcpContext.optionalString(args, 'query') ?? '';
    final categoryRaw = PersistenceShellMcpContext.optionalString(
      args,
      'category',
    );

    var matches = AppToolCatalog.searchTools(query);
    if (categoryRaw != null && categoryRaw.isNotEmpty) {
      final norm = categoryRaw.toLowerCase();
      final matchedCategories = AppToolCategory.values
          .where((c) => c.name.toLowerCase() == norm)
          .toList();
      if (matchedCategories.isEmpty) {
        throw McpException.invalidParams(
          'Unknown AppToolCategory: "$categoryRaw".',
        );
      }
      final cat = matchedCategories.first;
      matches = matches.where((t) => t.category == cat).toList();
    }

    return McpToolResult.json({
      'query': query,
      'count': matches.length,
      'matches': matches
          .map(PersistenceShellMcpContext.toolItemToJson)
          .toList(growable: false),
    });
  }

  Future<McpToolResult> handleManageCustomTheme(
    Map<String, dynamic> args,
  ) async {
    final action = PersistenceShellMcpContext.requireString(args, 'action');
    final current = await ctx.persistence.loadSettings();

    switch (action) {
      case 'list':
        return McpToolResult.json({
          'action': 'list',
          'selectedThemeId': current.selectedThemeId,
          'activeStudioThemeId': current.activeStudioThemeId,
          'customPalettesCount': current.customPalettes.length,
          'customPalettes': current.customPalettes
              .map(PersistenceShellMcpContext.paletteSummaryJson)
              .toList(growable: false),
        });

      case 'upsert':
        final rawPalette = args['paletteData'];
        if (rawPalette is! Map<String, dynamic>) {
          throw const McpException.invalidParams(
            'Parameter "paletteData" (JSON object) is required for action="upsert".',
          );
        }
        final palette = ThemePaletteData.fromJson(rawPalette);
        final updatedPalettes = List<ThemePaletteData>.from(
          current.customPalettes,
        );
        final idx = updatedPalettes.indexWhere((p) => p.id == palette.id);
        if (idx >= 0) {
          updatedPalettes[idx] = palette;
        } else {
          updatedPalettes.add(palette);
        }
        final updated = current.copyWith(customPalettes: updatedPalettes);
        await ctx.persistence.saveSettings(updated);
        ctx.facade.emitIpcEvent('ui.theme.updated', {
          'action': 'upsert',
          'themeId': palette.id,
          'displayName': palette.displayName,
        });
        return McpToolResult.json({
          'action': 'upsert',
          'selectedThemeId': updated.selectedThemeId,
          'activeStudioThemeId': updated.activeStudioThemeId,
          'customPalettesCount': updated.customPalettes.length,
          'palette': PersistenceShellMcpContext.paletteSummaryJson(palette),
        });

      case 'delete':
        final themeId = PersistenceShellMcpContext.requireString(
          args,
          'themeId',
        );
        final updatedPalettes = current.customPalettes
            .where((p) => p.id != themeId)
            .toList();
        if (updatedPalettes.length == current.customPalettes.length) {
          throw McpException.fileNotFound(
            'Custom theme palette not found: "$themeId".',
          );
        }
        final updated = current.copyWith(
          customPalettes: updatedPalettes,
          selectedThemeId: current.selectedThemeId == themeId
              ? AppUserSettingsEntity.defaultSettings.selectedThemeId
              : current.selectedThemeId,
        );
        await ctx.persistence.saveSettings(updated);
        ctx.facade.emitIpcEvent('ui.theme.updated', {
          'action': 'delete',
          'themeId': themeId,
        });
        return McpToolResult.json({
          'action': 'delete',
          'deletedThemeId': themeId,
          'selectedThemeId': updated.selectedThemeId,
          'activeStudioThemeId': updated.activeStudioThemeId,
          'customPalettesCount': updated.customPalettes.length,
          'palette': null,
        });

      case 'select':
        final themeId = PersistenceShellMcpContext.optionalString(
          args,
          'themeId',
        );
        final studioThemeId = PersistenceShellMcpContext.optionalString(
          args,
          'studioThemeId',
        );
        if (themeId == null && studioThemeId == null) {
          throw const McpException.invalidParams(
            'Provide "themeId" and/or "studioThemeId" for action="select".',
          );
        }
        final updated = current.copyWith(
          selectedThemeId: themeId,
          activeStudioThemeId: studioThemeId,
        );
        await ctx.persistence.saveSettings(updated);
        ctx.facade.emitIpcEvent('ui.theme.updated', {
          'action': 'select',
          'selectedThemeId': updated.selectedThemeId,
          'activeStudioThemeId': updated.activeStudioThemeId,
        });
        final selectedCustom = updated.customPalettes
            .where((p) => p.id == updated.selectedThemeId)
            .toList();
        return McpToolResult.json({
          'action': 'select',
          'selectedThemeId': updated.selectedThemeId,
          'activeStudioThemeId': updated.activeStudioThemeId,
          'customPalettesCount': updated.customPalettes.length,
          'palette': selectedCustom.isNotEmpty
              ? PersistenceShellMcpContext.paletteSummaryJson(
                  selectedCustom.first,
                )
              : null,
        });

      default:
        throw McpException.invalidParams(
          'Invalid action "$action". Allowed: list, upsert, delete, select.',
        );
    }
  }

  Future<McpToolResult> handleSeedWorkspaceAssets(
    Map<String, dynamic> args,
  ) async {
    final targetDirRaw =
        PersistenceShellMcpContext.optionalString(args, 'targetDirectory') ??
        '.';
    final overwrite =
        PersistenceShellMcpContext.optionalBool(args, 'overwrite') ?? false;

    final targetDir = ctx.facade.pathGuard.resolveDirectory(
      targetDirRaw,
      allowRoot: true,
    );
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final seedFiles = await ctx.seedProvider.buildSeedBinaryFiles();
    final created = <Map<String, dynamic>>[];

    for (final entry in seedFiles.entries) {
      final relativePath = entry.key;
      final bytes = entry.value;
      final fullCandidate =
          '${targetDir.path}${Platform.pathSeparator}$relativePath';
      final outputFile = ctx.facade.pathGuard.resolveFile(fullCandidate);

      final existed = await outputFile.exists();
      if (existed && !overwrite) {
        created.add({
          'relativePath': relativePath,
          'fullPath': outputFile.path,
          'bytes': await outputFile.length(),
          'skipped': true,
        });
        continue;
      }

      if (!await outputFile.parent.exists()) {
        await outputFile.parent.create(recursive: true);
      }
      await outputFile.writeAsBytes(bytes, flush: true);
      created.add({
        'relativePath': relativePath,
        'fullPath': outputFile.path,
        'bytes': bytes.length,
        'skipped': false,
      });
    }

    return McpToolResult.json({
      'targetDirectory': targetDir.path,
      'overwrite': overwrite,
      'filesCount': created.length,
      'filesCreated': created,
    });
  }
}
