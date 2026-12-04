import 'dart:async';

import 'package:flutter/material.dart';
import '../../design_system/studio_design_system.dart';
import '../domain/i_platform_file_gateway.dart';
import '../domain/i_studio_workspace_file_system.dart';
import '../domain/studio_file_type.dart';
import 'studio_file_system_modals.dart';

/// Barra de acciones de cabecera estilo VS Code con botones de archivo/carpeta y buscador en vivo.
class StudioExplorerActionHeader extends StatefulWidget {
  final IStudioWorkspaceFileSystem service;
  final IPlatformFileGateway? fileGateway;
  final VoidCallback? onImportExternalFile;

  const StudioExplorerActionHeader({
    super.key,
    required this.service,
    this.fileGateway,
    this.onImportExternalFile,
  });

  @override
  State<StudioExplorerActionHeader> createState() =>
      _StudioExplorerActionHeaderState();
}

class _StudioExplorerActionHeaderState
    extends State<StudioExplorerActionHeader> {
  late final TextEditingController _searchController;
  bool _showSearchBar = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.service.searchQuery);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.fileFolder,
                size: 14,
                color: tokens.accentPrimary,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'EXPLORADOR DE PROYECTO',
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 10.0,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Botón Buscar
              IconButton(
                key: const Key('btn_toggle_search'),
                tooltip: 'Buscar / Filtrar archivos',
                icon: StudioIcon(
                  StudioIconId.uiSearch,
                  size: 13,
                  color: _showSearchBar
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(20, 20),
                ),
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: () {
                  setState(() {
                    _showSearchBar = !_showSearchBar;
                    if (!_showSearchBar) {
                      _searchController.clear();
                      widget.service.setSearchQuery('');
                    }
                  });
                },
              ),

              // Botón Nuevo Archivo
              IconButton(
                key: const Key('btn_new_file'),
                tooltip: 'Nuevo Archivo...',
                icon: StudioIcon(
                  StudioIconId.fileNew,
                  size: 14,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(20, 20),
                ),
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: () => StudioFileSystemModals.showCreateFileModal(
                  context,
                  service: widget.service,
                ),
              ),

              // Botón Importar Archivo Externo
              IconButton(
                key: const Key('btn_import_external_file'),
                tooltip: 'Importar Audio o Partitura del Computador...',
                icon: StudioIcon(
                  StudioIconId.fileOpen,
                  size: 14,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(20, 20),
                ),
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: () async {
                  if (widget.onImportExternalFile != null) {
                    widget.onImportExternalFile!.call();
                    return;
                  }
                  final gateway = widget.fileGateway;
                  if (gateway == null) {
                    return;
                  }
                  final picked = await gateway.pickFile(
                    allowedExtensions: const [
                      'mp3',
                      'wav',
                      'flac',
                      'ogg',
                      'm4a',
                      'aac',
                      'opus',
                      'musicxml',
                      'xml',
                      'mxl',
                      'mid',
                      'midi',
                      'abc',
                      'pdf',
                    ],
                  );
                  if (picked == null ||
                      picked.bytes == null ||
                      picked.bytes!.isEmpty) {
                    return;
                  }
                  final inferredType = StudioFileType.fromFileName(picked.name);
                  final created = widget.service.createFile(
                    name: picked.name,
                    fileType: inferredType,
                    sizeBytes: picked.bytes!.length,
                    payload: picked.bytes,
                    initialBytes: picked.bytes,
                  );
                  widget.service.onOpenFile?.call(created);
                },
              ),

              // Botón Nueva Carpeta
              IconButton(
                key: const Key('btn_new_folder'),
                tooltip: 'Nueva Carpeta...',
                icon: StudioIcon(
                  StudioIconId.fileFolder,
                  size: 14,
                  color: tokens.accentSecondary,
                  tintCustomAsset: true,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(20, 20),
                ),
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: () => StudioFileSystemModals.showCreateFolderModal(
                  context,
                  service: widget.service,
                ),
              ),

              // Botón Abrir en Explorador del Sistema
              IconButton(
                key: const Key('btn_open_in_system_explorer'),
                tooltip: 'Abrir carpeta del proyecto en explorador',
                icon: StudioIcon(
                  StudioIconId.fileFolder,
                  size: 14,
                  color: tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(20, 20),
                ),
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: () => widget.service.openInSystemExplorer('/'),
              ),

              // Botón Refrescar
              IconButton(
                key: const Key('btn_refresh_tree'),
                tooltip: 'Refrescar Explorador',
                icon: StudioIcon(
                  StudioIconId.uiPower,
                  size: 14,
                  color: tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(20, 20),
                ),
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: () {
                  _searchController.clear();
                  widget.service.setSearchQuery('');
                  unawaited(widget.service.refreshFromDisk());
                },
              ),

              // Botón Colapsar Todo
              IconButton(
                key: const Key('btn_collapse_all'),
                tooltip: 'Colapsar Carpetas',
                icon: StudioIcon(
                  StudioIconId.uiSidebarToggle,
                  size: 14,
                  color: tokens.textSecondary,
                  tintCustomAsset: true,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(20, 20),
                ),
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: () => widget.service.collapseAll(),
              ),
            ],
          ),

          // Barra de búsqueda expandible
          if (_showSearchBar) ...[
            const SizedBox(height: 4),
            Container(
              height: 28,
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(tokens.borderRadiusSmall),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: TextField(
                key: const Key('file_explorer_search_input'),
                controller: _searchController,
                autofocus: true,
                style: TextStyle(color: tokens.textPrimary, fontSize: 11),
                decoration: InputDecoration(
                  hintText: 'Filtrar archivos o carpetas...',
                  hintStyle: TextStyle(color: tokens.textMuted, fontSize: 10),
                  prefixIcon: StudioIcon(
                    StudioIconId.uiSearch,
                    size: 12,
                    color: tokens.accentPrimary,
                    tintCustomAsset: true,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: StudioIcon(
                            StudioIconId.uiCloseConfirm,
                            size: 11,
                            color: tokens.textMuted,
                            tintCustomAsset: true,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            widget.service.setSearchQuery('');
                          },
                        )
                      : null,
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                ),
                onChanged: (query) => widget.service.setSearchQuery(query),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
