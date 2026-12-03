import 'dart:io';
import '../../../features/song_library/domain/song_decomposer_service.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'project_library_context.dart';

class ProjectLibraryMcpResourcesPrompts {
  final ProjectLibraryMcpContext ctx;

  const ProjectLibraryMcpResourcesPrompts(this.ctx);

  void registerResources(McpRegistry registry) {
    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://project/active',
        name: 'Active Tunner Project',
        description:
            'Serialized state of the currently loaded .tunner project package in session.',
        mimeType: 'application/json',
        reader: () async {
          final project = ctx.facade.activeProject;
          if (project == null) {
            return McpResourceContent.json(
              uri: 'tunner://project/active',
              data: const {'hasActiveProject': false, 'project': null},
            );
          }
          return McpResourceContent.json(
            uri: 'tunner://project/active',
            data: {'hasActiveProject': true, ...project.toJson()},
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://projects/workspace',
        name: 'Workspace Projects and Presets',
        description:
            'Lists .tunner project packages and .tnt tool presets inside the authorized workspace directory.',
        mimeType: 'application/json',
        reader: () async {
          final workspaceRoot = ctx.facade.pathGuard.canonicalRootPath;
          final projectPaths = await ctx.storage.listProjects(
            directoryPath: workspaceRoot,
          );

          final projects = <Map<String, dynamic>>[];
          for (final fullPath in projectPaths) {
            final file = File(fullPath);
            if (!await file.exists()) continue;
            final stat = await file.stat();
            projects.add({
              'fileName': ProjectLibraryMcpContext.baseName(fullPath),
              'relativePath': ProjectLibraryMcpContext.toRelativePath(
                workspaceRoot,
                fullPath,
              ),
              'sizeBytes': stat.size,
              'modifiedAt': stat.modified.toUtc().toIso8601String(),
            });
          }

          final presets = <Map<String, dynamic>>[];
          final rootDir = Directory(workspaceRoot);
          if (await rootDir.exists()) {
            await for (final entity in rootDir.list(
              recursive: true,
              followLinks: false,
            )) {
              if (entity is File &&
                  entity.path.toLowerCase().endsWith('.tnt')) {
                final stat = await entity.stat();
                presets.add({
                  'fileName': ProjectLibraryMcpContext.baseName(entity.path),
                  'relativePath': ProjectLibraryMcpContext.toRelativePath(
                    workspaceRoot,
                    entity.path,
                  ),
                  'sizeBytes': stat.size,
                  'modifiedAt': stat.modified.toUtc().toIso8601String(),
                });
              }
            }
          }
          presets.sort(
            (a, b) => (a['relativePath'] as String).compareTo(
              b['relativePath'] as String,
            ),
          );

          return McpResourceContent.json(
            uri: 'tunner://projects/workspace',
            data: {
              'workspaceRoot': workspaceRoot,
              'projects': projects,
              'presets': presets,
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://library/curated',
        name: 'Curated Offline Song Library',
        description:
            'Built-in curated song packages returned by SongDecomposerService.getCuratedLibrary().',
        mimeType: 'application/json',
        reader: () async {
          final songs = SongDecomposerService.getCuratedLibrary();
          return McpResourceContent.json(
            uri: 'tunner://library/curated',
            data: {
              'songs': songs
                  .map(
                    (s) => {
                      'id': s.id,
                      'title': s.title,
                      'composer': s.composer,
                      'genre': s.genre.name,
                      'difficulty': s.difficulty.name,
                      'defaultBpm': s.defaultBpm,
                      'totalMeasures': s.totalMeasures,
                      'timeSignature': s.initialTimeSignature.toString(),
                      'tracks': s.tracks
                          .map((t) => t.toMap())
                          .toList(growable: false),
                    },
                  )
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://library/templates',
        name: 'Song Decomposition Templates',
        description:
            'Ready-to-decompose melody templates from SongDecomposerService.getDecompositionTemplates().',
        mimeType: 'application/json',
        reader: () async {
          final templates = SongDecomposerService.getDecompositionTemplates();
          return McpResourceContent.json(
            uri: 'tunner://library/templates',
            data: {
              'templates': templates
                  .map(
                    (t) => {
                      'title': t.title,
                      'composer': t.composer,
                      'genre': t.genre.name,
                      'difficulty': t.difficulty.name,
                      'bpm': t.bpm,
                      'timeSignature': t.timeSignature.toString(),
                      'melodyNotation': t.melodyNotation,
                    },
                  )
                  .toList(growable: false),
            },
          );
        },
      ),
    );

    registry.registerResource(
      McpResourceDefinition(
        uri: 'tunner://minus-one/session',
        name: 'Active Minus-One Session',
        description:
            'State and pedagogical metrics of the active Minus-One practice ensemble session.',
        mimeType: 'application/json',
        reader: () async {
          final session = ctx.activeMinusOneSession;
          if (session == null) {
            return McpResourceContent.json(
              uri: 'tunner://minus-one/session',
              data: const {'hasActiveSession': false, 'session': null},
            );
          }
          return McpResourceContent.json(
            uri: 'tunner://minus-one/session',
            data: {
              'hasActiveSession': true,
              ...ProjectLibraryMcpContext.serializeMinusOneSession(session),
            },
          );
        },
      ),
    );
  }

  void registerPrompts(McpRegistry registry) {
    registry.registerPrompt(
      McpPromptDefinition(
        name: 'create_practice_arrangement_package',
        description:
            'Creates a multi-stem practice arrangement from melody notation, adapts it to a target instrument, configures Minus-One, and saves a .tunner project.',
        arguments: const [
          McpPromptArgument(
            name: 'title',
            description: 'Title of the arrangement.',
            required: true,
          ),
          McpPromptArgument(
            name: 'instrumentId',
            description:
                'Target instrument ID (e.g. "flute", "violin", "cello").',
            required: true,
          ),
          McpPromptArgument(
            name: 'melodyNotation',
            description: 'Melody string (e.g. "Do4:4 Re4:4 Mi4:4 Fa4:4").',
            required: false,
          ),
          McpPromptArgument(
            name: 'projectPath',
            description: 'Workspace-relative .tunner file path.',
            required: false,
          ),
        ],
        builder: (args) async {
          final title = args['title']!.trim();
          final instrumentId = args['instrumentId']!.trim();
          final melody = (args['melodyNotation']?.trim().isNotEmpty ?? false)
              ? args['melodyNotation']!.trim()
              : 'Do4:4 Re4:4 Mi4:4 Fa4:4 | Sol4:8 Do4:8';
          final projectPath = (args['projectPath']?.trim().isNotEmpty ?? false)
              ? args['projectPath']!.trim()
              : 'projects/${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}.tunner';

          return McpPromptResult(
            description:
                'End-to-end arrangement decomposition, instrument adaptation, Minus-One setup, and .tunner archival.',
            messages: [
              McpPromptMessage.user(
                'Build a complete practice arrangement for "$title" targeting instrument "$instrumentId":\n'
                '1. Call `tunner_song_decompose` with `title: "$title"`, `bpm: 100`, `timeSignature: "4/4"`, `melodyNotation: "$melody"`, and all 4 stems enabled.\n'
                '2. Call `tunner_song_adapt_instrument` with `instrumentId: "$instrumentId"`.\n'
                '3. Call `tunner_minus_one_configure` with `activeInstrumentId: "$instrumentId"`.\n'
                '4. Call `tunner_project_save` with `relativePath: "$projectPath"` and `projectName: "$title"`.\n'
                '5. Verify persistence by reading `tunner://projects/workspace` and `tunner://project/active`.',
              ),
            ],
          );
        },
      ),
    );

    registry.registerPrompt(
      McpPromptDefinition(
        name: 'audit_tunner_project_file',
        description:
            'Loads an existing .tunner project file, inspects its rack modules, patchbay routing, tuning calibration, and embedded scores.',
        arguments: const [
          McpPromptArgument(
            name: 'relativePath',
            description: 'Workspace-relative path to the .tunner project file.',
            required: true,
          ),
        ],
        builder: (args) async {
          final relativePath = args['relativePath']!.trim();
          return McpPromptResult(
            description:
                'Technical audit workflow for a .tunner project archive.',
            messages: [
              McpPromptMessage.user(
                'Audit the Tunner project at "$relativePath":\n'
                '1. Call `tunner_project_load` with `relativePath: "$relativePath"`.\n'
                '2. Read `tunner://project/active` to inspect `formatVersion`, `masterBpm`, `referenceA4Hz`, `tools`, `patchConnections`, and `songPackages`.\n'
                '3. If an embedded score was loaded, call `tunner_score_validate` to check metric integrity.\n'
                '4. Summarize any configuration anomalies, missing connections, or metric warnings.',
              ),
            ],
          );
        },
      ),
    );
  }
}
