import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../../../core/file_system/domain/i_studio_workspace_file_system.dart';
import '../../tuner_viewmodel.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../tuner/domain/tuning_preset_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'studio_assets_export_modals.dart';
import 'studio_new_tuning_preset_dialog.dart';

/// Diálogos modales atómicos profesionales para creación e importación de assets musicales.

class StudioAssetsModals {
  /// Despliega el diálogo modal para crear una nueva partitura MusicXML en blanco.
  static Future<void> showNewScoreDialog({
    required BuildContext context,
    required TunerViewModel viewModel,
    required void Function(int tabIndex) onNavigateToTab,
    void Function(SongPackage newScore)? onScoreCreated,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (ctx) => _StudioNewScoreDialog(
        viewModel: viewModel,
        onNavigateToTab: onNavigateToTab,
        onScoreCreated: onScoreCreated,
      ),
    );
  }

  /// Abre directamente el explorador nativo de archivos del sistema operativo
  /// para importar audio (MP3, WAV, FLAC, OGG, M4A) o partituras (MusicXML, MIDI, ABC, PDF).
  static Future<void> showImportScoreDialog({
    required BuildContext context,
    required TunerViewModel viewModel,
    required void Function(int tabIndex) onNavigateToTab,
    void Function(SongPackage importedScore)? onScoreImported,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final result = await viewModel.importScoreFromFilePicker();
      if (!context.mounted) return;
      if (result != null) {
        onScoreImported?.call(result.package);
        onNavigateToTab(4);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Importado: "${result.package.title}" (${result.totalMeasures} compases, ${result.package.tracks.length} pistas).',
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      } else {
        final errorMessage = viewModel.lastImportError;
        if (errorMessage != null && errorMessage.isNotEmpty) {
          messenger?.showSnackBar(
            SnackBar(
              content: Text(
                'No se pudo importar o decodificar el archivo: $errorMessage',
              ),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (error) {
      if (!context.mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Error al importar el archivo seleccionado: $error'),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  /// Despliega el diálogo modal para guardar un nuevo preset de afinación personalizado.
  static Future<void> showNewTuningPresetDialog({
    required BuildContext context,
    required TunerViewModel viewModel,
    void Function(TuningPresetEntity preset)? onSavePreset,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (ctx) => StudioNewTuningPresetDialog(
        viewModel: viewModel,
        onSavePreset: onSavePreset,
      ),
    );
  }

  /// Despliega el diálogo modal para guardar el proyecto actual con un nuevo nombre.
  static Future<void> showSaveAsDialog({
    required BuildContext context,
    required TunerViewModel viewModel,
    IStudioWorkspaceFileSystem? fileSystemService,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (ctx) => StudioSaveAsDialog(
        viewModel: viewModel,
        fileSystemService: fileSystemService,
      ),
    );
  }

  /// Despliega el diálogo modal para exportar partitura y audio en múltiples formatos canónicos.
  static Future<void> showExportDialog({
    required BuildContext context,
    required TunerViewModel viewModel,
    IStudioWorkspaceFileSystem? fileSystemService,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (ctx) => StudioExportDialog(
        viewModel: viewModel,
        fileSystemService: fileSystemService,
      ),
    );
  }
}

class _StudioNewScoreDialog extends StatefulWidget {
  final TunerViewModel viewModel;
  final void Function(int tabIndex) onNavigateToTab;
  final void Function(SongPackage newScore)? onScoreCreated;

  const _StudioNewScoreDialog({
    required this.viewModel,
    required this.onNavigateToTab,
    this.onScoreCreated,
  });

  @override
  State<_StudioNewScoreDialog> createState() => _StudioNewScoreDialogState();
}

class _StudioNewScoreDialogState extends State<_StudioNewScoreDialog> {
  final TextEditingController _titleCtrl = TextEditingController(
    text: 'Nueva Composición',
  );
  int _selectedBpm = 120;
  String _selectedTimeSig = '4/4';

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _createAndOpenScore() {
    final title = _titleCtrl.text.trim().isEmpty
        ? 'Composición sin título'
        : _titleCtrl.text.trim();
    final parts = _selectedTimeSig.split('/');
    final numBeats = int.tryParse(parts[0]) ?? 4;
    final beatUnit = int.tryParse(parts[1]) ?? 4;
    final initialTimeSignature = TimeSignature(numBeats, beatUnit);

    final pkg = widget.viewModel.createWorkspaceScore(
      title: title,
      bpm: _selectedBpm,
      timeSignature: initialTimeSignature,
      initialMeasures: 4,
    );

    widget.onScoreCreated?.call(pkg);
    Navigator.of(context).pop();
    widget.onNavigateToTab(4); // Navega a biblioteca/partituras
  }

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);

    return Dialog(
      backgroundColor: tokens.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMedium),
        side: BorderSide(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Container(
        width: 420,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                StudioIcon(
                  StudioIconId.fileNew,
                  tintCustomAsset: true,
                  size: 18,
                  color: tokens.accentPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'NUEVA PARTITURA EN BLANCO',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiCloseConfirm,
                    size: 16,
                    color: tokens.textMuted,
                    tintCustomAsset: true,
                  ),
                  splashRadius: 14,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Título
            Text(
              'Título de la Obra',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                border: Border.all(
                  color: tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: TextField(
                controller: _titleCtrl,
                style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Ej. Preludio en Do Menor',
                  hintStyle: TextStyle(color: tokens.textMuted, fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Compás y Tempo
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Compás Inicial',
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.inputSurface,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          border: Border.all(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedTimeSig,
                            isDense: true,
                            isExpanded: true,
                            dropdownColor: tokens.panelBackground,
                            items: const [
                              DropdownMenuItem(
                                value: '4/4',
                                child: Text('4/4 (Común)'),
                              ),
                              DropdownMenuItem(
                                value: '3/4',
                                child: Text('3/4 (Vals)'),
                              ),
                              DropdownMenuItem(
                                value: '6/8',
                                child: Text('6/8 (Compuesto)'),
                              ),
                              DropdownMenuItem(
                                value: '2/4',
                                child: Text('2/4 (Binario)'),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedTimeSig = val);
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tempo: $_selectedBpm BPM',
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.inputSurface,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSmall,
                          ),
                          border: Border.all(
                            color: tokens.borderHairline,
                            width: tokens.borderWidth,
                          ),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const StudioIcon(
                                StudioIconId.uiAddRemove,
                                size: 14,
                                tintCustomAsset: true,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 24,
                                minHeight: 24,
                              ),
                              onPressed: () => setState(
                                () => _selectedBpm = (_selectedBpm - 1).clamp(
                                  20,
                                  300,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Slider(
                                value: _selectedBpm.toDouble().clamp(
                                  20.0,
                                  300.0,
                                ),
                                min: 20.0,
                                max: 300.0,
                                divisions: 280,
                                activeColor: tokens.accentPrimary,
                                onChanged: (val) => setState(
                                  () =>
                                      _selectedBpm = val.round().clamp(20, 300),
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const StudioIcon(
                                StudioIconId.uiAddRemove,
                                size: 14,
                                tintCustomAsset: true,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 24,
                                minHeight: 24,
                              ),
                              onPressed: () => setState(
                                () => _selectedBpm = (_selectedBpm + 1).clamp(
                                  20,
                                  300,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Botones de acción
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.textSecondary,
                    side: BorderSide(color: tokens.borderHairline),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    ),
                  ),
                  child: const Text('Cancelar', style: TextStyle(fontSize: 11)),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _createAndOpenScore,
                  icon: const StudioIcon(
                    StudioIconId.uiAddRemove,
                    size: 14,
                    tintCustomAsset: true,
                  ),
                  label: const Text(
                    'Crear Partitura',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accentPrimary,
                    foregroundColor: tokens.textOnAccent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
