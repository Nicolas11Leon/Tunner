import '../../../core/docking/domain/studio_dock_layout_entity.dart';
import '../../../core/docking/domain/studio_dock_zone.dart';
import '../../../core/file_system/domain/studio_file_system_node.dart';
import '../../protocol/mcp_error_codes.dart';
import 'workspace_fs_context.dart';

class WorkspaceFsMcpHandlers {
  final WorkspaceFsMcpContext ctx;

  const WorkspaceFsMcpHandlers(this.ctx);

  Map<String, dynamic> nodeToJson(StudioFileSystemNode node) {
    if (node is StudioFolderEntity) {
      return {
        'id': node.id,
        'name': node.name,
        'relativePath': node.relativePath,
        'isFolder': true,
        'fileType': 'folder',
        'modifiedAtMicros': node.modifiedAtMicros,
        'children': node.children.map(nodeToJson).toList(growable: false),
      };
    }
    final file = node as StudioFileEntity;
    return {
      'id': file.id,
      'name': file.name,
      'relativePath': file.relativePath,
      'isFolder': false,
      'extension': file.extension,
      'fileType': file.fileType.name,
      'sizeBytes': file.sizeBytes,
      'modifiedAtMicros': file.modifiedAtMicros,
    };
  }

  void collectMatchingNodes(
    StudioFileSystemNode node,
    String query,
    List<Map<String, dynamic>> out,
  ) {
    if (node.name.toLowerCase().contains(query) ||
        node.relativePath.toLowerCase().contains(query)) {
      if (node is StudioFileEntity) {
        out.add(nodeToJson(node));
      } else if (node is StudioFolderEntity && node.relativePath != '/') {
        out.add({
          'id': node.id,
          'name': node.name,
          'relativePath': node.relativePath,
          'isFolder': true,
          'fileType': 'folder',
        });
      }
    }
    if (node is StudioFolderEntity) {
      for (final child in node.children) {
        collectMatchingNodes(child, query, out);
      }
    }
  }

  Map<String, dynamic> dockLayoutToJson(StudioDockLayoutEntity layout) {
    final zones = <String, List<String>>{};
    for (final zone in StudioDockZone.values) {
      zones[zone.name] = List<String>.from(
        layout.zonePanelIds[zone] ?? const [],
      );
    }
    return {
      'zonePanelIds': zones,
      'leftSplitRatio': layout.leftSplitRatio,
      'rightSplitRatio': layout.rightSplitRatio,
      'bottomSplitRatio': layout.bottomSplitRatio,
      'presets': const [
        'default',
        'club_classic',
        'hardware_focus',
        'stems_studio',
        'three_columns',
      ],
    };
  }

  StudioDockZone parseDockZone(String raw) {
    for (final zone in StudioDockZone.values) {
      if (zone.name == raw) return zone;
    }
    throw McpException.invalidParams(
      'Invalid targetZone "$raw". Expected left, center, right, bottom, or floating.',
    );
  }
}
