import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../../core/file_system/domain/studio_file_type.dart';
import '../../../core/packaging/domain/tunner_package_exceptions.dart';
import '../../../core/packaging/domain/tunner_project_package_entity.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import '../../protocol/mcp_registry.dart';
import 'workspace_fs_context.dart';
import 'workspace_fs_handlers.dart';

class WorkspaceFsMcpTools1 {
  final WorkspaceFsMcpContext ctx;
  final WorkspaceFsMcpHandlers handlers;

  const WorkspaceFsMcpTools1(this.ctx, this.handlers);

  void registerToolsPart1(McpRegistry registry) {
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_fs_list_workspace',
        description:
            'Lists the workspace file tree, optionally filtered case-insensitively by searchQuery.',
        inputSchema: {
          'type': 'object',
          'properties': {
            'searchQuery': {'type': 'string'},
          },
        },
        handler: (args) async {
          final query = WorkspaceFsMcpContext.optionalString(
            args,
            'searchQuery',
          )?.toLowerCase();
          final rootFolder = await ctx.fsRepo.loadRootWorkspace();
          if (query == null || query.isEmpty) {
            return McpToolResult.json({
              'rootPath': ctx.facade.workspaceDirectory.path,
              'totalFilesCount': rootFolder.totalFilesCount,
              'root': handlers.nodeToJson(rootFolder),
            });
          }

          final matches = <Map<String, dynamic>>[];
          handlers.collectMatchingNodes(rootFolder, query, matches);
          return McpToolResult.json({
            'rootPath': ctx.facade.workspaceDirectory.path,
            'searchQuery': query,
            'matchCount': matches.length,
            'matches': matches,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_fs_read_file',
        description:
            'Reads a file from the sandboxed workspace as UTF-8 text or Base64.',
        inputSchema: {
          'type': 'object',
          'required': ['relativePath'],
          'properties': {
            'relativePath': {'type': 'string'},
            'asBase64': {'type': 'boolean', 'default': false},
          },
        },
        handler: (args) async {
          final rawPath = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'relativePath',
          );
          final asBase64 = (args['asBase64'] as bool?) ?? false;
          final cleanPath = ctx.facade.pathGuard.resolveRelativePath(rawPath);

          final Uint8List bytes;
          try {
            bytes = await ctx.fsRepo.readFile(cleanPath);
          } on FileSystemException catch (e) {
            throw McpException.fileNotFound(
              'Workspace file not found: $cleanPath (${e.message})',
            );
          } on ArgumentError catch (e) {
            throw McpException.securityViolation(e.message.toString());
          }

          final fileName = cleanPath.split('/').last;
          final fileType = StudioFileType.fromFileName(fileName);
          String encoding;
          String content;
          if (asBase64) {
            encoding = 'base64';
            content = base64Encode(bytes);
          } else {
            try {
              content = utf8.decode(bytes);
              encoding = 'utf-8';
            } on FormatException {
              encoding = 'base64';
              content = base64Encode(bytes);
            }
          }

          return McpToolResult.json({
            'relativePath': cleanPath,
            'fileType': fileType.name,
            'encoding': encoding,
            'sizeBytes': bytes.lengthInBytes,
            'content': content,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_fs_write_file',
        description:
            'Creates or overwrites a file inside the sandboxed workspace using UTF-8 text or Base64 content.',
        inputSchema: {
          'type': 'object',
          'required': ['relativePath', 'content'],
          'properties': {
            'relativePath': {'type': 'string'},
            'content': {'type': 'string'},
            'isBase64': {'type': 'boolean', 'default': false},
          },
        },
        handler: (args) async {
          final rawPath = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'relativePath',
          );
          final rawContent = WorkspaceFsMcpContext.requireString(
            args,
            'content',
          );
          final isBase64 = (args['isBase64'] as bool?) ?? false;
          final cleanPath = ctx.facade.pathGuard.resolveRelativePath(rawPath);

          final Uint8List bytes;
          if (isBase64) {
            try {
              bytes = Uint8List.fromList(base64Decode(rawContent));
            } on FormatException catch (e) {
              throw McpException.invalidParams(
                'Invalid Base64 content: ${e.message}',
              );
            }
          } else {
            bytes = Uint8List.fromList(utf8.encode(rawContent));
          }

          try {
            await ctx.fsRepo.saveFile(relativePath: cleanPath, bytes: bytes);
          } on ArgumentError catch (e) {
            throw McpException.securityViolation(e.message.toString());
          }

          ctx.facade.emitIpcEvent('workspace.fs.changed', {
            'action': 'write',
            'relativePath': cleanPath,
          });

          return McpToolResult.json({
            'relativePath': cleanPath,
            'sizeBytes': bytes.lengthInBytes,
            'updated': true,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_fs_manage_node',
        description:
            'Manages workspace folders and files: create_folder, rename, move, or delete.',
        inputSchema: {
          'type': 'object',
          'required': ['action', 'relativePath'],
          'properties': {
            'action': {
              'type': 'string',
              'enum': ['create_folder', 'rename', 'move', 'delete'],
            },
            'relativePath': {'type': 'string'},
            'targetPath': {'type': 'string'},
            'newName': {'type': 'string'},
          },
        },
        handler: (args) async {
          final action = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'action',
          ).toLowerCase();
          final rawPath = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'relativePath',
          );
          final cleanPath = ctx.facade.pathGuard.resolveRelativePath(rawPath);

          String? resultingPath;
          try {
            switch (action) {
              case 'create_folder':
                await ctx.fsRepo.createFolder(cleanPath);
                resultingPath = cleanPath;
              case 'rename':
                final newName = WorkspaceFsMcpContext.requireNonEmptyString(
                  args,
                  'newName',
                );
                if (newName.contains('/') ||
                    newName.contains('\\') ||
                    newName == '..' ||
                    newName == '.') {
                  throw McpException.securityViolation(
                    'Invalid newName "$newName": path separators and traversal segments are forbidden.',
                  );
                }
                final segments = cleanPath.split('/');
                segments[segments.length - 1] = newName;
                final newRel = ctx.facade.pathGuard.resolveRelativePath(
                  segments.join('/'),
                );
                await ctx.fsRepo.movePath(
                  oldRelativePath: cleanPath,
                  newRelativePath: newRel,
                );
                resultingPath = newRel;
              case 'move':
                final rawTarget = WorkspaceFsMcpContext.requireNonEmptyString(
                  args,
                  'targetPath',
                );
                final cleanTarget = ctx.facade.pathGuard.resolveRelativePath(
                  rawTarget,
                );
                await ctx.fsRepo.movePath(
                  oldRelativePath: cleanPath,
                  newRelativePath: cleanTarget,
                );
                resultingPath = cleanTarget;
              case 'delete':
                await ctx.fsRepo.deletePath(cleanPath);
                resultingPath = null;
              default:
                throw McpException.invalidParams(
                  'Invalid action "$action". Expected create_folder, rename, move, or delete.',
                );
            }
          } on ArgumentError catch (e) {
            throw McpException.securityViolation(e.message.toString());
          }

          ctx.facade.emitIpcEvent('workspace.fs.changed', {
            'action': action,
            'relativePath': cleanPath,
            'resultingPath': ?resultingPath,
          });

          return McpToolResult.json({
            'action': action,
            'status': 'ok',
            'relativePath': cleanPath,
            'resultingPath': ?resultingPath,
          });
        },
      ),
    );
    registry.registerTool(
      McpToolDefinition(
        name: 'tunner_package_decode',
        description:
            'Decodes a .tunner project container in a background Isolate with optional SHA-256 cryptographic integrity verification.',
        inputSchema: {
          'type': 'object',
          'required': ['relativePath'],
          'properties': {
            'relativePath': {'type': 'string'},
            'verifyHashes': {'type': 'boolean', 'default': true},
          },
        },
        handler: (args) async {
          final rawPath = WorkspaceFsMcpContext.requireNonEmptyString(
            args,
            'relativePath',
          );
          final verifyHashes = (args['verifyHashes'] as bool?) ?? true;
          final cleanPath = ctx.facade.pathGuard.resolveRelativePath(rawPath);

          final Uint8List packageBytes;
          try {
            packageBytes = await ctx.fsRepo.readFile(cleanPath);
          } on FileSystemException catch (e) {
            throw McpException.fileNotFound(
              'Project package not found: $cleanPath (${e.message})',
            );
          }

          final TunnerProjectPackageEntity decoded;
          try {
            decoded = await WorkspaceFsMcpContext.decodePackageInIsolate(
              ctx.packageCodec,
              packageBytes,
              verifyHashes,
            );
          } on TunnerPackageCorruptedException catch (e) {
            throw McpException.securityViolation(
              'Package integrity/security check failed: $e',
              data: {
                'filePath': e.filePath,
                'expectedHash': e.expectedHash,
                'actualHash': e.actualHash,
              },
            );
          } on TunnerPackageInvalidFormatException catch (e) {
            throw McpException.invalidParams(
              'Invalid .tunner package format: ${e.message}',
            );
          }

          return McpToolResult.json({
            'relativePath': cleanPath,
            'integrityVerified': verifyHashes,
            'manifest': decoded.manifest.toJson(),
            'hasRoutingMatrix': decoded.hasRoutingMatrix,
            'hasScore': decoded.hasScore,
            'hasSynthPreset': decoded.hasSynthPreset,
            'hasDjSession': decoded.hasDjSession,
            'hasAudioFiles': decoded.hasAudioFiles,
            'totalAudioBytes': decoded.totalAudioBytes,
            'audioFiles': decoded.audioFiles.entries
                .map((e) => {'name': e.key, 'sizeBytes': e.value.lengthInBytes})
                .toList(growable: false),
            if (decoded.hasRoutingMatrix)
              'routingMatrixJson': decoded.routingMatrixJson,
            if (decoded.hasScore) 'scoreJson': decoded.scoreJson,
            if (decoded.hasSynthPreset)
              'synthPresetJson': decoded.synthPresetJson,
            if (decoded.hasDjSession) 'djSessionJson': decoded.djSessionJson,
          });
        },
      ),
    );
  }
}
