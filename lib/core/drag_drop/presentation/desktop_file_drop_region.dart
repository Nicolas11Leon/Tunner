import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../file_system/data/platform_file_gateway.dart';
import '../../file_system/domain/studio_file_system_node.dart';
import '../application/desktop_file_drop_importer.dart';

/// Native desktop drop surface. Files are opened in arrival order.
class DesktopFileDropRegion extends StatefulWidget {
  const DesktopFileDropRegion({
    super.key,
    required this.child,
    required this.onOpen,
    required this.onError,
  });

  final Widget child;
  final Future<void> Function(StudioFileEntity file) onOpen;
  final void Function(String message) onError;

  @override
  State<DesktopFileDropRegion> createState() => _DesktopFileDropRegionState();
}

class _DesktopFileDropRegionState extends State<DesktopFileDropRegion> {
  bool _hovering = false;
  bool _processing = false;
  final _importer = DesktopFileDropImporter(
    const PlatformFileGateway().readFileBytes,
  );

  Future<void> _openPaths(List<String> paths) async {
    if (_processing) return;
    _processing = true;
    try {
      for (final path in paths) {
        if (!mounted) return;
        try {
          final file = await _importer.importPath(path);
          if (!mounted) return;
          await widget.onOpen(file);
        } catch (error) {
          if (mounted) widget.onError(error.toString());
        }
      }
    } finally {
      _processing = false;
    }
  }

  void _setHover(bool value) {
    if (mounted && _hovering != value) setState(() => _hovering = value);
  }

  @override
  Widget build(BuildContext context) {
    final desktop =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.windows);
    if (!desktop) return widget.child;
    return DropTarget(
      onDragEntered: (_) => _setHover(true),
      onDragExited: (_) => _setHover(false),
      onDragDone: (details) {
        _setHover(false);
        unawaited(_openPaths(details.files.map((file) => file.path).toList()));
      },
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (_hovering)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
