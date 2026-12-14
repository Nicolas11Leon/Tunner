import 'package:flutter/material.dart';

import '../../design_system/studio_design_system.dart';
import '../domain/i_studio_workspace_file_system.dart';
import '../domain/studio_file_system_node.dart';

/// Dialog used by [StudioFileSystemModals] to create a folder.
class CreateFolderModalDialog extends StatefulWidget {
  final IStudioWorkspaceFileSystem service;
  final String? targetFolderId;

  const CreateFolderModalDialog({
    super.key,
    required this.service,
    this.targetFolderId,
  });

  @override
  State<CreateFolderModalDialog> createState() =>
      _CreateFolderModalDialogState();
}

class _CreateFolderModalDialogState extends State<CreateFolderModalDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: 'Nueva Carpeta');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final created = widget.service.createFolder(
      name: name,
      parentFolderId: widget.targetFolderId,
    );
    Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return Dialog(
      backgroundColor: tokens.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.borderRadiusMedium),
        side: BorderSide(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StudioIcon(
                    StudioIconId.fileFolder,
                    color: tokens.accentSecondary,
                    size: 20,
                    tintCustomAsset: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'NUEVA CARPETA',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: StudioIcon(
                      StudioIconId.uiCloseConfirm,
                      color: tokens.textMuted,
                      size: 18,
                      tintCustomAsset: true,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _nameController,
                autofocus: true,
                style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                decoration: InputDecoration(
                  labelText: 'Nombre de la carpeta',
                  labelStyle: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 11,
                  ),
                  filled: true,
                  fillColor: tokens.inputSurface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      tokens.borderRadiusSmall,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      tokens.borderRadiusSmall,
                    ),
                    borderSide: BorderSide(
                      color: tokens.accentSecondary,
                      width: 1.5,
                    ),
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancelar',
                      style: TextStyle(color: tokens.textSecondary),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentSecondary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    onPressed: _submit,
                    child: const Text(
                      'Crear Carpeta',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dialog used by [StudioFileSystemModals] to rename a filesystem node.
class RenameNodeModalDialog extends StatefulWidget {
  final IStudioWorkspaceFileSystem service;
  final StudioFileSystemNode node;

  const RenameNodeModalDialog({
    super.key,
    required this.service,
    required this.node,
  });

  @override
  State<RenameNodeModalDialog> createState() => _RenameNodeModalDialogState();
}

class _RenameNodeModalDialogState extends State<RenameNodeModalDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.node.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final newName = _nameController.text.trim();
    if (newName.isNotEmpty) {
      widget.service.renameNode(widget.node.id, newName);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return Dialog(
      backgroundColor: tokens.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.borderRadiusMedium),
        side: BorderSide(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StudioIcon(
                    StudioIconId.moduleScoreEditor,
                    color: tokens.accentPrimary,
                    size: 18,
                    tintCustomAsset: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.node.isFolder
                          ? 'RENOMBRAR CARPETA'
                          : 'RENOMBRAR ARCHIVO',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: StudioIcon(
                      StudioIconId.uiCloseConfirm,
                      color: tokens.textMuted,
                      size: 18,
                      tintCustomAsset: true,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _nameController,
                autofocus: true,
                style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                decoration: InputDecoration(
                  labelText: 'Nuevo nombre',
                  labelStyle: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 11,
                  ),
                  filled: true,
                  fillColor: tokens.inputSurface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      tokens.borderRadiusSmall,
                    ),
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancelar',
                      style: TextStyle(color: tokens.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentPrimary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    onPressed: _submit,
                    child: const Text(
                      'Guardar',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dialog used by [StudioFileSystemModals] to move a filesystem node.
class MoveNodeModalDialog extends StatefulWidget {
  final IStudioWorkspaceFileSystem service;
  final StudioFileSystemNode node;

  const MoveNodeModalDialog({
    super.key,
    required this.service,
    required this.node,
  });

  @override
  State<MoveNodeModalDialog> createState() => _MoveNodeModalDialogState();
}

class _MoveNodeModalDialogState extends State<MoveNodeModalDialog> {
  String? _selectedTargetFolderId;

  List<StudioFolderEntity> _getAvailableFolders(
    StudioFolderEntity root,
    String excludeId,
  ) {
    final result = <StudioFolderEntity>[];
    void traverse(StudioFolderEntity folder) {
      if (folder.id == excludeId) return;
      result.add(folder);
      for (final child in folder.children) {
        if (child is StudioFolderEntity) {
          traverse(child);
        }
      }
    }

    traverse(root);
    return result;
  }

  @override
  void initState() {
    super.initState();
    final available = _getAvailableFolders(
      widget.service.rootFolder,
      widget.node.id,
    );
    if (available.isNotEmpty) {
      _selectedTargetFolderId = available.first.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final availableFolders = _getAvailableFolders(
      widget.service.rootFolder,
      widget.node.id,
    );

    return Dialog(
      backgroundColor: tokens.elevatedSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.borderRadiusMedium),
        side: BorderSide(color: tokens.borderHairline),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 440),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StudioIcon(
                    StudioIconId.fileFolder,
                    color: tokens.accentPrimary,
                    size: 18,
                    tintCustomAsset: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mover "${widget.node.name}"',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Selecciona la carpeta de destino en el proyecto:',
                style: TextStyle(color: tokens.textSecondary, fontSize: 11),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.inputSurface,
                    borderRadius: BorderRadius.circular(
                      tokens.borderRadiusSmall,
                    ),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: ListView.separated(
                    itemCount: availableFolders.length,
                    separatorBuilder: (context, index) =>
                        Divider(height: 1, color: tokens.borderHairline),
                    itemBuilder: (ctx, index) {
                      final f = availableFolders[index];
                      final isChosen = f.id == _selectedTargetFolderId;
                      return ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: StudioIcon(
                          StudioIconId.fileFolder,
                          size: 16,
                          color: isChosen
                              ? tokens.accentPrimary
                              : tokens.textSecondary,
                          tintCustomAsset: true,
                        ),
                        title: Text(
                          f.relativePath.isEmpty ? '/' : f.relativePath,
                          style: TextStyle(
                            color: isChosen
                                ? tokens.accentPrimary
                                : tokens.textPrimary,
                            fontSize: 11,
                            fontWeight: isChosen
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        selected: isChosen,
                        onTap: () {
                          setState(() {
                            _selectedTargetFolderId = f.id;
                          });
                        },
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancelar',
                      style: TextStyle(color: tokens.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentPrimary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    onPressed: _selectedTargetFolderId == null
                        ? null
                        : () {
                            widget.service.moveNode(
                              widget.node.id,
                              _selectedTargetFolderId!,
                            );
                            Navigator.of(context).pop();
                          },
                    child: const Text(
                      'Mover Aquí',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
