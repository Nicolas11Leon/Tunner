import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../../core/design_system/domain/studio_theme_skin_entity.dart';
import '../../../core/design_system/domain/studio_workspace_tab_spec.dart';
import '../../../core/docking/domain/studio_dock_layout_entity.dart';
import '../../../core/packaging/domain/tunner_project_manifest_entity.dart';
import '../../../core/packaging/domain/tunner_project_package_entity.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'workspace_fs_context.dart';
import 'workspace_fs_handlers.dart';

class WorkspaceFsMcpTools2 {
  final WorkspaceFsMcpContext ctx;
  final WorkspaceFsMcpHandlers handlers;

  const WorkspaceFsMcpTools2(this.ctx, this.handlers);

  void registerToolsPart2(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_package_encode',
        description:
            'Encodes a canonical .tunner project container with SHA-256 signatures in a background Isolate and writes it into the workspace.',
        inputSchema: {
          'type': 'object',
          'required': ['outputRelativePath', 'manifest'],
          'properties': {
            'outputRelativePath': {'type': 'string'},
            'manifest': {'type': 'object'},
            'routingMatrixJson': {'type': 'object'},
            'scoreJson': {'type': 'object'},
            'synthPresetJson': {'type': 'object'},
            'djSessionJson': {'type': 'object'},
            'audioFilePaths': {
              'type': 'array',
              'items': {'type': 'string'},
            },
          },
        },
        handler: (args) async {
          final rawOutput = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'outputRelativePath',
          );
          final cleanOutput = ctx.facade.pathGuard.resolveRelativePath(
            rawOutput,
          );
          final rawManifest = args['manifest'];
          if (rawManifest is! Map<String, dynamic>) {
            throw const McpException.invalidParams(
              'Parameter "manifest" must be a JSON object.',
            );
          }

          final manifest = TunnerProjectManifestEntity.fromJson(rawManifest);
          final routingMatrixJson = WorkspaceFsMcpContext.optionalJsonMap(
            args,
            'routingMatrixJson',
          );
          final scoreJson = WorkspaceFsMcpContext.optionalJsonMap(
            args,
            'scoreJson',
          );
          final synthPresetJson = WorkspaceFsMcpContext.optionalJsonMap(
            args,
            'synthPresetJson',
          );
          final djSessionJson = WorkspaceFsMcpContext.optionalJsonMap(
            args,
            'djSessionJson',
          );

          final audioFiles = <String, Uint8List>{};
          final rawAudioPaths = args['audioFilePaths'];
          if (rawAudioPaths != null) {
            if (rawAudioPaths is! List) {
              throw const McpException.invalidParams(
                'Parameter "audioFilePaths" must be an array of strings.',
              );
            }
            for (final item in rawAudioPaths) {
              if (item is! String || item.trim().isEmpty) {
                throw const McpException.invalidParams(
                  'Every entry in "audioFilePaths" must be a non-empty string.',
                );
              }
              final cleanAudio = ctx.facade.pathGuard.resolveRelativePath(item);
              try {
                audioFiles[cleanAudio.split('/').last] = await ctx.fsRepo
                    .readFile(cleanAudio);
              } on FileSystemException catch (e) {
                throw McpException.fileNotFound(
                  'Audio file not found for packaging: $cleanAudio (${e.message})',
                );
              }
            }
          }

          final packageEntity = TunnerProjectPackageEntity(
            manifest: manifest,
            routingMatrixJson: routingMatrixJson,
            scoreJson: scoreJson,
            synthPresetJson: synthPresetJson,
            djSessionJson: djSessionJson,
            audioFiles: audioFiles,
          );

          final encodedBytes =
              await WorkspaceFsMcpContext.encodePackageInIsolate(
                ctx.packageCodec,
                packageEntity,
              );
          await ctx.fsRepo.saveFile(
            relativePath: cleanOutput,
            bytes: encodedBytes,
          );
          final finalManifest = ctx.packageCodec.readManifest(encodedBytes);

          ctx.facade.emitIpcEvent('workspace.fs.changed', {
            'action': 'write',
            'relativePath': cleanOutput,
          });

          return McpToolResult.json({
            'outputRelativePath': cleanOutput,
            'sizeBytes': encodedBytes.lengthInBytes,
            'fileHashes': finalManifest.fileHashes,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ui_set_theme',
        description:
            'Selects an active studio theme skin by skinId and emits the ui.theme.changed IPC event.',
        inputSchema: {
          'type': 'object',
          'required': ['skinId'],
          'properties': {
            'skinId': {'type': 'string'},
          },
        },
        handler: (args) async {
          final skinId = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'skinId',
          );
          final match = ctx.availableSkins
              .where((s) => s.id == skinId)
              .cast<StudioThemeSkinEntity?>()
              .firstWhere((s) => s != null, orElse: () => null);
          if (match == null) {
            throw McpException.invalidParams(
              'Unknown skinId "$skinId". Available: ${ctx.availableSkins.map((s) => s.id).join(", ")}.',
            );
          }

          ctx.activeSkinId = match.id;
          ctx.facade.emitIpcEvent('ui.theme.changed', {
            'skinId': match.id,
            'skinJson': match.toJson(),
          });

          return McpToolResult.json({
            'activeSkinId': ctx.activeSkinId,
            'skinName': match.name,
            'ipcBroadcastSent': ctx.facade.onIpcEvent != null,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ui_import_theme',
        description:
            'Imports a custom .tntheme JSON definition, activates it, and emits ui.theme.imported / ui.theme.changed IPC events.',
        inputSchema: {
          'type': 'object',
          'required': ['themeJson'],
          'properties': {
            'themeJson': {'type': 'string'},
          },
        },
        handler: (args) async {
          final rawJson = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'themeJson',
          );
          final Map<String, dynamic> decoded;
          try {
            final parsed = jsonDecode(rawJson);
            if (parsed is! Map<String, dynamic>) {
              throw const FormatException('Theme JSON root must be an object.');
            }
            decoded = parsed;
          } on FormatException catch (e) {
            throw McpException.invalidParams(
              'Invalid themeJson payload: ${e.message}',
            );
          }

          final skin = StudioThemeSkinEntity.fromJson(decoded);
          ctx.availableSkins.removeWhere((s) => s.id == skin.id);
          ctx.availableSkins.add(skin);
          ctx.activeSkinId = skin.id;

          final skinJson = skin.toJson();
          ctx.facade.emitIpcEvent('ui.theme.imported', {'skinJson': skinJson});
          ctx.facade.emitIpcEvent('ui.theme.changed', {
            'skinId': skin.id,
            'skinJson': skinJson,
          });

          return McpToolResult.json({
            'importedSkinId': skin.id,
            'activeSkinId': ctx.activeSkinId,
            'ipcBroadcastSent': ctx.facade.onIpcEvent != null,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ui_set_dock_layout',
        description:
            'Applies a docking layout preset, moves a panel to a target zone, and/or updates split ratios, emitting ui.docking.layout_changed.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'preset': {
              'type': 'string',
              'enum': [
                'default',
                'club_classic',
                'hardware_focus',
                'stems_studio',
                'three_columns',
              ],
            },
            'movePanel': {
              'type': 'object',
              'required': ['panelId', 'targetZone'],
              'properties': {
                'panelId': {'type': 'string'},
                'targetZone': {
                  'type': 'string',
                  'enum': ['left', 'center', 'right', 'bottom', 'floating'],
                },
              },
            },
            'ratios': {
              'type': 'object',
              'properties': {
                'left': {'type': 'number', 'minimum': 0.15, 'maximum': 0.60},
                'right': {'type': 'number', 'minimum': 0.15, 'maximum': 0.60},
                'bottom': {'type': 'number', 'minimum': 0.15, 'maximum': 0.60},
              },
            },
          },
        },
        handler: (args) async {
          final preset = WorkspaceFsMcpContext.optionalString(
            args,
            'preset',
          )?.toLowerCase();
          final movePanel = WorkspaceFsMcpContext.optionalJsonMap(
            args,
            'movePanel',
          );
          final ratios = WorkspaceFsMcpContext.optionalJsonMap(args, 'ratios');

          if (preset == null && movePanel == null && ratios == null) {
            throw const McpException.invalidParams(
              'Provide at least one of "preset", "movePanel", or "ratios".',
            );
          }

          var nextLayout = ctx.dockLayout;
          if (preset != null) {
            switch (preset) {
              case 'default':
                nextLayout = StudioDockLayoutEntity.defaultLayout();
              case 'club_classic':
                nextLayout = StudioDockLayoutEntity.presetClubClassic();
              case 'hardware_focus':
                nextLayout = StudioDockLayoutEntity.presetHardwareFocus();
              case 'stems_studio':
                nextLayout = StudioDockLayoutEntity.presetStemsStudio();
              case 'three_columns':
                nextLayout = StudioDockLayoutEntity.presetThreeColumns();
              default:
                throw McpException.invalidParams(
                  'Unknown docking preset "$preset".',
                );
            }
          }

          if (movePanel != null) {
            final panelId = WorkspaceFsMcpContext.requireNonEmptyString(
              movePanel,
              'panelId',
            );
            final zoneStr = WorkspaceFsMcpContext.requireNonEmptyString(
              movePanel,
              'targetZone',
            ).toLowerCase();
            final targetZone = handlers.parseDockZone(zoneStr);
            nextLayout = nextLayout.movePanel(panelId, targetZone);
          }

          if (ratios != null) {
            final left = WorkspaceFsMcpContext.optionalDouble(ratios, 'left');
            final right = WorkspaceFsMcpContext.optionalDouble(ratios, 'right');
            final bottom = WorkspaceFsMcpContext.optionalDouble(
              ratios,
              'bottom',
            );
            nextLayout = nextLayout.updateRatio(
              left: left,
              right: right,
              bottom: bottom,
            );
          }

          ctx.dockLayout = nextLayout;
          final payload = handlers.dockLayoutToJson(ctx.dockLayout);
          ctx.facade.emitIpcEvent('ui.docking.layout_changed', payload);
          return McpToolResult.json(payload);
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_ui_navigate_tab',
        description:
            'Switches the active Tunner Studio workspace tab and emits the ui.navigation.tab_changed IPC event.',
        inputSchema: {
          'type': 'object',
          'required': ['tabId'],
          'properties': {
            'tabId': {
              'type': 'string',
              'enum': ['home', 'tuner', 'learning', 'studio', 'library', 'dj'],
            },
          },
        },
        handler: (args) async {
          final tabId = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'tabId',
          );
          final spec = StudioWorkspaceTabSpec.findById(tabId);
          if (spec == null) {
            throw McpException.invalidParams(
              'Unknown tabId "$tabId". Expected one of: home, tuner, learning, studio, library, dj.',
            );
          }

          ctx.activeTabId = spec.tabId;
          final payload = {
            'tabId': spec.id,
            'index': spec.index,
            'label': spec.desktopLabel,
          };
          ctx.facade.emitIpcEvent('ui.navigation.tab_changed', payload);

          return McpToolResult.json({
            'activeTabId': spec.id,
            'index': spec.index,
            'label': spec.desktopLabel,
            'ipcBroadcastSent': ctx.facade.onIpcEvent != null,
          });
        },
      ),
    );
  }
}
