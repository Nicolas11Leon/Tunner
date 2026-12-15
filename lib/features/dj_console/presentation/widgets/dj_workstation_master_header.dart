import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../media_vault/presentation/media_vault_viewmodel.dart';
import '../../../media_vault/presentation/media_vault_workspace_modal.dart';
import '../../../tuner_viewmodel.dart';
import '../../../../core/channels/domain/studio_modular_plug.dart';
import '../../../../core/channels/domain/studio_plug_type.dart';
import '../../domain/dj_harmonic_camelot_engine.dart';
import '../dj_console_model_builder_modal.dart';
import '../dj_console_view_model.dart';
import '../dj_interactive_keymap_visualizer_modal.dart';
import 'dj_workstation_controller.dart';
import 'dj_track_history_dialog.dart';

class DjWorkstationMasterHeader {
  final DjWorkstationController ctrl;

  const DjWorkstationMasterHeader(this.ctrl);

  Widget buildMasterHeader(
    BuildContext context,
    DjConsoleViewModel vm,
    StudioDesignTokens tokens,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.panelHeaderBackground,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            StudioIcon(
              StudioIconId.moduleDjConsole,
              color: tokens.accentPrimary,
              size: 20,
              tintCustomAsset: true,
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CONSOLA DJ PRO STUDIO',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                Text(
                  'Modelos Fieles • Mapeo QWERTY • Club 4-Band Isolator',
                  style: TextStyle(color: tokens.textMuted, fontSize: 10),
                ),
              ],
            ),
            const SizedBox(width: 16),

            // Selector de Modo de Trabajo (Split / Hardware / Modular / Docking)
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'split',
                  icon: StudioIcon(
                    StudioIconId.uiWorkspaceLayout,
                    size: 13,
                    tintCustomAsset: true,
                  ),
                  label: Text('Split Híbrido', style: TextStyle(fontSize: 10)),
                ),
                ButtonSegment(
                  value: 'hardware',
                  icon: StudioIcon(
                    StudioIconId.moduleDjConsole,
                    size: 13,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    'Consola Hardware',
                    style: TextStyle(fontSize: 10),
                  ),
                ),
                ButtonSegment(
                  value: 'modular',
                  icon: StudioIcon(
                    StudioIconId.moduleRack,
                    size: 13,
                    tintCustomAsset: true,
                  ),
                  label: Text('Modular DAW', style: TextStyle(fontSize: 10)),
                ),
                ButtonSegment(
                  value: 'docking',
                  icon: StudioIcon(
                    StudioIconId.uiWorkspaceLayout,
                    size: 13,
                    tintCustomAsset: true,
                  ),
                  label: Text(
                    'Docking DAW (Arrastrar)',
                    style: TextStyle(fontSize: 10),
                  ),
                ),
              ],
              selected: {ctrl.workstationViewMode},
              onSelectionChanged: (newSelection) {
                ctrl.updateState(() {
                  ctrl.workstationViewMode = newSelection.first;
                });
              },
              style: SegmentedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                backgroundColor: tokens.canvasBackground,
                selectedBackgroundColor: const Color(
                  0xFF00E5FF,
                ).withValues(alpha: 0.2),
                selectedForegroundColor: tokens.accentPrimary,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 24),

            // Compatibilidad Camelot
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.accentSecondary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                border: Border.all(
                  color: tokens.accentSecondary.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StudioIcon(
                    StudioIconId.fileMusicXmlMidi,
                    size: 12,
                    color: tokens.accentSecondary,
                    tintCustomAsset: true,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${vm.deckA.effectiveCamelotKey.code} vs ${vm.deckB.effectiveCamelotKey.code}: ${vm.harmonicCompatibility.label}',
                    style: TextStyle(
                      color: tokens.accentSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            TextButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => DjTrackHistoryDialog(viewModel: vm),
              ),
              icon: const StudioIcon(
                StudioIconId.transportRewind,
                size: 16,
                tintCustomAsset: true,
              ),
              label: const Text('Historial DJ'),
            ),
            const SizedBox(width: 8),

            // Botón Grabación WAV
            ElevatedButton.icon(
              icon: StudioIcon(
                vm.recorder.isRecording
                    ? StudioIconId.transportStop
                    : StudioIconId.transportRecord,
                size: 14,
                tintCustomAsset: true,
                color: vm.recorder.isRecording
                    ? Colors.white
                    : Colors.redAccent,
              ),
              label: Text(
                vm.recorder.isRecording
                    ? 'REC ${vm.recorder.durationSeconds}s'
                    : 'GRABAR',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: vm.recorder.isRecording
                    ? Colors.redAccent
                    : tokens.elevatedSurface,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
              ),
              onPressed: () async {
                if (vm.recorder.isRecording) {
                  final duration = vm.recorder.durationSeconds;
                  final bytes = vm.stopRecording();
                  final filename =
                      'dj_mix_${DateTime.now().millisecondsSinceEpoch}.wav';
                  await vm.saveRecordingToDisk(filename);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Sesión guardada como $filename ($duration seg, ${bytes?.lengthInBytes ?? 0} bytes WAV)',
                      ),
                      backgroundColor: tokens.accentSuccess,
                    ),
                  );
                } else {
                  vm.startRecording();
                }
              },
            ),
            const SizedBox(width: 8),

            // Emular Consola (+)
            ElevatedButton.icon(
              key: const Key('open_console_builder_btn'),
              icon: StudioIcon(
                StudioIconId.uiAddRemove,
                size: 14,
                tintCustomAsset: true,
              ),
              label: const Text(
                'EMULAR CONSOLA (+)',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(
                  0xFF10B981,
                ).withValues(alpha: 0.18),
                foregroundColor: tokens.accentSuccess,
                side: BorderSide(color: tokens.accentSuccess),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
              ),
              onPressed: () => DjConsoleModelBuilderModal.show(
                context,
                vm,
                TunnerThemePalette.obsidianStudio,
                storageService: vm.blueprintStorageService,
              ),
            ),
            const SizedBox(width: 8),

            // Teclado QWERTY Visualizer
            ElevatedButton.icon(
              key: const Key('open_interactive_keymap_btn'),
              icon: StudioIcon(
                StudioIconId.uiSettings,
                size: 14,
                tintCustomAsset: true,
              ),
              label: const Text(
                'TECLADO QWERTY',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: tokens.elevatedSurface,
                foregroundColor: tokens.accentPrimary,
                side: BorderSide(color: tokens.accentPrimary),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
              ),
              onPressed: () => DjInteractiveKeymapVisualizerModal.show(
                context,
                vm,
                TunnerThemePalette.obsidianStudio,
              ),
            ),
            const SizedBox(width: 8),

            // Botón Modular Enviar Partitura (Canal A)
            ElevatedButton.icon(
              key: const Key('inject_score_melody_btn'),
              icon: StudioIcon(
                StudioIconId.fileMusicXmlMidi,
                size: 14,
                tintCustomAsset: true,
              ),
              label: const Text(
                'ENVIAR PARTITURA (CH A)',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: tokens.accentSecondary.withValues(alpha: 0.2),
                foregroundColor: tokens.accentSecondary,
                side: BorderSide(color: tokens.accentSecondary),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
              ),
              onPressed: () {
                TunerViewModel? tunerVm;
                try {
                  tunerVm = Provider.of<TunerViewModel>(context, listen: false);
                } on ProviderNotFoundException {
                  tunerVm = null;
                }

                final String scoreTitle = tunerVm != null
                    ? 'Partitura: ${tunerVm.activePackage.title}'
                    : 'Partitura: Sonata No. 1 en C Mayor';
                final double scoreBpm = tunerVm != null
                    ? tunerVm.bpm.toDouble()
                    : 120.0;
                final List<String> measureNotes =
                    (tunerVm != null &&
                        tunerVm.activePackage.score.measures.isNotEmpty)
                    ? tunerVm.currentMeasureNotes
                          .map((n) => n.noteName)
                          .toList()
                    : const <String>[];

                const scorePlug = StudioModularPlug(
                  id: 'plug_score_melody_out',
                  label: 'OUT PARTITURA',
                  toolId: 'score_editor',
                  type: StudioPlugType.audioOutput,
                  connectedChannelId: 'canal_a',
                );
                ctrl.patchbayBridge.routingService.registerPlug(scorePlug);
                ctrl.patchbayBridge.routingService.publishChannelParameters(
                  'canal_a',
                  title: scoreTitle,
                  bpm: scoreBpm,
                  key: '8B',
                  initiatorPlugId: 'plug_score_melody_out',
                );
                ctrl.patchbayBridge.routingService.dispatchSignalFromPlug(
                  sourcePlugId: 'plug_score_melody_out',
                  payload: {
                    'title': scoreTitle,
                    'bpm': scoreBpm,
                    'key': '8B',
                    if (tunerVm != null) 'notes': measureNotes,
                  },
                );
                ctrl.viewModel.loadTrackSimple(
                  'A',
                  title: scoreTitle,
                  bpm: scoreBpm,
                  camelotKey: '8B',
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: const Text(
                      'Partitura enviada por CANAL A y sincronizada en Deck A',
                    ),
                    backgroundColor: tokens.accentPrimary,
                  ),
                );
              },
            ),
            const SizedBox(width: 8),

            // Botón Directo Bóveda Multimedia / Timeline
            ElevatedButton.icon(
              key: const Key('dj_open_media_vault_header_btn'),
              icon: StudioIcon(
                StudioIconId.fileFolder,
                size: 14,
                tintCustomAsset: true,
              ),
              label: const Text(
                'BÓVEDA / TIMELINE',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(
                  0xFF38BDF8,
                ).withValues(alpha: 0.16),
                foregroundColor: tokens.accentPrimary,
                side: BorderSide(color: tokens.accentPrimary),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
              ),
              onPressed: () {
                MediaVaultViewModel? vaultVm;
                try {
                  vaultVm = Provider.of<MediaVaultViewModel>(
                    context,
                    listen: false,
                  );
                } on ProviderNotFoundException {
                  vaultVm = ctrl.ownedMediaVaultVm ??= MediaVaultViewModel();
                }
                unawaited(
                  MediaVaultWorkspaceModal.show(context, viewModel: vaultVm),
                );
              },
            ),
            const SizedBox(width: 8),

            // Botón Showcase Auto (15s)
            ElevatedButton.icon(
              key: const Key('dj_showcase_routine_btn'),
              icon: StudioIcon(
                vm.isShowcaseRunning
                    ? StudioIconId.transportStop
                    : StudioIconId.transportPlay,
                size: 14,
                tintCustomAsset: true,
                color: vm.isShowcaseRunning
                    ? Colors.white
                    : tokens.accentWarning,
              ),
              label: Text(
                vm.isShowcaseRunning
                    ? 'SHOWCASE ACTIVO (${15 - vm.showcaseStep}s)'
                    : 'SHOWCASE DEMO (15S)',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: vm.isShowcaseRunning
                    ? tokens.accentWarning.withValues(alpha: 0.35)
                    : tokens.accentWarning.withValues(alpha: 0.15),
                foregroundColor: vm.isShowcaseRunning
                    ? Colors.white
                    : tokens.accentWarning,
                side: BorderSide(color: tokens.accentWarning),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
              ),
              onPressed: () => vm.runShowcaseRoutine(),
            ),
            if (ctrl.onClose != null) ...[
              const SizedBox(width: 8),
              IconButton(
                key: const Key('close_dj_studio_workstation_btn'),
                tooltip: 'Cerrar Estación DJ',
                icon: StudioIcon(
                  StudioIconId.uiCloseConfirm,
                  color: tokens.textSecondary,
                  size: 20,
                  tintCustomAsset: true,
                ),
                onPressed: ctrl.onClose,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
