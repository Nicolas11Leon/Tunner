import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../controllers/composition_workspace_controller.dart';
import 'composition_canvas_toolbar.dart';

class CompositionDoricoBars {
  final CompositionWorkspaceController ctrl;
  final CompositionCanvasToolbar toolbar;

  const CompositionDoricoBars(this.ctrl, this.toolbar);

  Widget buildDoricoWorkflowModeSelector(
    BuildContext context,
    StudioDesignTokens tokens,
  ) {
    Widget buildModeChip({
      required Key key,
      required ScoreWorkflowTaskMode mode,
      required StudioIconId icon,
      required String label,
    }) {
      final isSelected = ctrl.workflowTaskMode == mode;
      return InkWell(
        key: key,
        onTap: () => ctrl.updateState(() => ctrl.workflowTaskMode = mode),
        borderRadius: BorderRadius.circular(tokens.radiusSmall),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: isSelected
                ? tokens.accentPrimary.withValues(alpha: 0.22)
                : tokens.elevatedSurface,
            borderRadius: BorderRadius.circular(tokens.radiusSmall),
            border: Border.all(
              color: isSelected ? tokens.accentPrimary : tokens.borderHairline,
              width: isSelected ? 1.2 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StudioIcon(
                icon,
                size: 12,
                color: isSelected ? tokens.accentPrimary : tokens.textSecondary,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? tokens.textPrimary : tokens.textSecondary,
                  fontSize: 10.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
      child: Container(
        key: const Key('dorico_score_task_mode_selector'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelBackground,
          borderRadius: BorderRadius.circular(tokens.radiusMedium),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                'Flujo Dorico:',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              buildModeChip(
                key: const Key('dorico_mode_all_chip'),
                mode: ScoreWorkflowTaskMode.all,
                icon: StudioIconId.uiWorkspaceLayout,
                label: 'Todo',
              ),
              const SizedBox(width: 6),
              buildModeChip(
                key: const Key('dorico_mode_write_chip'),
                mode: ScoreWorkflowTaskMode.write,
                icon: StudioIconId.moduleScoreEditor,
                label: 'Escribir (Write)',
              ),
              const SizedBox(width: 6),
              buildModeChip(
                key: const Key('dorico_mode_mix_chip'),
                mode: ScoreWorkflowTaskMode.mixStems,
                icon: StudioIconId.moduleTuner,
                label: 'Mezclar Stems (Mix)',
              ),
              const SizedBox(width: 6),
              buildModeChip(
                key: const Key('dorico_mode_practice_chip'),
                mode: ScoreWorkflowTaskMode.practice,
                icon: StudioIconId.transportLoop,
                label: 'Practicar (Practice)',
              ),
              const SizedBox(width: 8),
              InkWell(
                key: const Key('btn_open_dorico_quick_popover'),
                onTap: () => ctrl.updateState(() {
                  ctrl.isDoricoPopoverOpen = !ctrl.isDoricoPopoverOpen;
                }),
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: ctrl.isDoricoPopoverOpen
                        ? tokens.accentPrimary.withValues(alpha: 0.22)
                        : tokens.elevatedSurface,
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    border: Border.all(
                      color: ctrl.isDoricoPopoverOpen
                          ? tokens.accentPrimary
                          : tokens.borderHairline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StudioIcon(
                        StudioIconId.uiAutomations,
                        size: 12,
                        color: tokens.accentPrimary,
                        tintCustomAsset: true,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Popover Rápido (Tempo/Compás)',
                        style: TextStyle(
                          color: ctrl.isDoricoPopoverOpen
                              ? tokens.textPrimary
                              : tokens.textSecondary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (ctrl.workflowTaskMode != ScoreWorkflowTaskMode.practice) ...[
                const SizedBox(width: 8),
                toolbar.buildToolChip(
                  key: const Key('btn_set_loop_point_a'),
                  tokens: tokens,
                  icon: StudioIconId.transportRewind,
                  label: 'Fijar A',
                  isSelected: ctrl.isAbLoopActive,
                  onTap: ctrl.setLoopPointA,
                ),
                const SizedBox(width: 6),
                toolbar.buildToolChip(
                  key: const Key('btn_set_loop_point_b'),
                  tokens: tokens,
                  icon: StudioIconId.transportForward,
                  label: 'Fijar B',
                  isSelected: ctrl.isAbLoopActive,
                  onTap: ctrl.setLoopPointB,
                ),
                if (ctrl.isAbLoopActive) ...[
                  const SizedBox(width: 6),
                  Container(
                    key: const Key('chip_ab_loop_status'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accentSecondary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(tokens.radiusSmall),
                      border: Border.all(color: tokens.accentSecondary),
                    ),
                    child: Text(
                      'LOOP A-B: Compás ${ctrl.loopMeasureA} - ${ctrl.loopMeasureB}',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    key: const Key('btn_clear_ab_loop'),
                    onTap: ctrl.clearAbLoop,
                    child: StudioIcon(
                      StudioIconId.uiCloseConfirm,
                      size: 14,
                      color: tokens.textMuted,
                      tintCustomAsset: true,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget buildDoricoQuickPopoverBar(
    BuildContext context,
    StudioDesignTokens tokens,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
      child: Container(
        key: const Key('dorico_quick_command_popover'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelBackground,
          borderRadius: BorderRadius.circular(tokens.radiusMedium),
          border: Border.all(
            color: tokens.accentPrimary.withValues(alpha: 0.7),
            width: 1.1,
          ),
        ),
        child: Row(
          children: [
            StudioIcon(
              StudioIconId.uiAutomations,
              size: 15,
              color: tokens.accentPrimary,
              tintCustomAsset: true,
            ),
            const SizedBox(width: 6),
            Text(
              'Popover Rápido (Tempo/Compás):',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 28,
                child: TextField(
                  key: const Key('dorico_popover_input_field'),
                  controller: ctrl.doricoPopoverController,
                  onSubmitted: (_) => ctrl.applyDoricoQuickCommand(),
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    hintText: 'Ej: 120 (BPM) o m3 (Ir a compás 3)',
                    hintStyle: TextStyle(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    filled: true,
                    fillColor: tokens.inputSurface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusSmall),
                      borderSide: BorderSide(color: tokens.borderHairline),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusSmall),
                      borderSide: BorderSide(color: tokens.borderHairline),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              key: const Key('dorico_popover_apply_btn'),
              onTap: ctrl.applyDoricoQuickCommand,
              borderRadius: BorderRadius.circular(tokens.radiusSmall),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: tokens.accentPrimary.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(tokens.radiusSmall),
                  border: Border.all(color: tokens.accentPrimary),
                ),
                child: Text(
                  'Aplicar',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildAbMeasureLoopBar(
    BuildContext context,
    StudioDesignTokens tokens,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
      child: Container(
        key: const Key('score_ab_measure_loop_bar'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelBackground,
          borderRadius: BorderRadius.circular(tokens.radiusMedium),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              StudioIcon(
                StudioIconId.transportLoop,
                size: 13,
                color: ctrl.isAbLoopActive
                    ? tokens.accentSecondary
                    : tokens.textMuted,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 6),
              Text(
                'Bucle A-B:',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              toolbar.buildToolChip(
                key: const Key('btn_set_loop_point_a'),
                tokens: tokens,
                icon: StudioIconId.transportRewind,
                label: 'Fijar A',
                isSelected: ctrl.isAbLoopActive,
                onTap: ctrl.setLoopPointA,
              ),
              const SizedBox(width: 6),
              toolbar.buildToolChip(
                key: const Key('btn_set_loop_point_b'),
                tokens: tokens,
                icon: StudioIconId.transportForward,
                label: 'Fijar B',
                isSelected: ctrl.isAbLoopActive,
                onTap: ctrl.setLoopPointB,
              ),
              if (ctrl.isAbLoopActive) ...[
                const SizedBox(width: 8),
                Container(
                  key: const Key('chip_ab_loop_status'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accentSecondary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    border: Border.all(color: tokens.accentSecondary),
                  ),
                  child: Text(
                    'LOOP A-B: Compás ${ctrl.loopMeasureA} - ${ctrl.loopMeasureB}',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  key: const Key('btn_clear_ab_loop'),
                  onTap: ctrl.clearAbLoop,
                  borderRadius: BorderRadius.circular(tokens.radiusSmall),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.elevatedSurface,
                      borderRadius: BorderRadius.circular(tokens.radiusSmall),
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StudioIcon(
                          StudioIconId.uiCloseConfirm,
                          size: 12,
                          color: tokens.accentDanger,
                          tintCustomAsset: true,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'Limpiar',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget buildInlineStemsAndMinusOneBar(
    BuildContext context,
    StudioDesignTokens tokens,
  ) {
    final tracks = ctrl.viewModel.activePackage.tracks;
    if (tracks.isEmpty) {
      return const SizedBox.shrink();
    }

    final stems = ctrl.viewModel.mixerConsole.stems.isNotEmpty
        ? ctrl.viewModel.mixerConsole.stems
        : tracks;
    final isMinusOne = ctrl.viewModel.isMinusOneActive;
    final targetTrackId = ctrl.viewModel.minusOneUserTrackId ?? tracks.first.id;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
      child: Container(
        key: const Key('inline_stems_minus_one_bar'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelBackground,
          borderRadius: BorderRadius.circular(tokens.radiusMedium),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              InkWell(
                key: const Key('inline_minus_one_toggle_chip'),
                onTap: () => ctrl.viewModel.toggleMinusOneMode(
                  targetTrackId: targetTrackId,
                ),
                borderRadius: BorderRadius.circular(tokens.radiusSmall),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isMinusOne
                        ? tokens.accentSecondary.withValues(alpha: 0.22)
                        : tokens.elevatedSurface,
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    border: Border.all(
                      color: isMinusOne
                          ? tokens.accentSecondary
                          : tokens.borderHairline,
                      width: isMinusOne ? 1.2 : 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StudioIcon(
                        isMinusOne
                            ? StudioIconId.audioHeadphones
                            : StudioIconId.audioHeadphones,
                        size: 13,
                        color: isMinusOne
                            ? tokens.accentSecondary
                            : tokens.textSecondary,
                        tintCustomAsset: true,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Minus-One',
                        style: TextStyle(
                          color: isMinusOne
                              ? tokens.textPrimary
                              : tokens.textSecondary,
                          fontSize: 10.5,
                          fontWeight: isMinusOne
                              ? FontWeight.bold
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              toolbar.buildToolbarDivider(tokens),
              ...stems.map((track) {
                final isAudible = !track.isMuted;
                return Padding(
                  padding: const EdgeInsets.only(right: 6.0),
                  child: InkWell(
                    key: Key('inline_stem_toggle_${track.id}'),
                    onTap: () => ctrl.viewModel.toggleTrackMute(track.id),
                    borderRadius: BorderRadius.circular(tokens.radiusSmall),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isAudible
                            ? tokens.accentPrimary.withValues(alpha: 0.16)
                            : tokens.elevatedSurface,
                        borderRadius: BorderRadius.circular(tokens.radiusSmall),
                        border: Border.all(
                          color: isAudible
                              ? tokens.accentPrimary.withValues(alpha: 0.65)
                              : tokens.borderHairline,
                          width: isAudible ? 1.1 : 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StudioIcon(
                            isAudible
                                ? StudioIconId.audioVolumeOn
                                : StudioIconId.audioMicOff,
                            size: 13,
                            color: isAudible
                                ? tokens.accentPrimary
                                : tokens.accentDanger,
                            tintCustomAsset: true,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            track.title,
                            style: TextStyle(
                              color: isAudible
                                  ? tokens.textPrimary
                                  : tokens.textMuted,
                              fontSize: 10.5,
                              fontWeight: isAudible
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              decoration: isAudible
                                  ? null
                                  : TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
