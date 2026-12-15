part of 'blind_ear_trainer_modal.dart';

extension _TrainerSync on _BlindEarTrainerModalState {
  Widget _buildEbbinghausSyncCard(StudioDesignTokens tokens) {
    return AnimatedBuilder(
      animation: widget.viewModel,
      builder: (context, _) {
        final dueItems = _getPriorityDueItems();
        final dueSummary = dueItems.isEmpty
            ? 'Al día'
            : dueItems.take(3).map((e) => e.name).join(', ');

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: tokens.panelBackground,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _prioritizeEbbinghausDueIntervals
                  ? tokens.accentPrimary.withValues(alpha: 0.45)
                  : tokens.borderHairline,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    key: const Key('toggle_ebbinghaus_adaptive_mode'),
                    avatar: StudioIcon(
                      StudioIconId.modulePedagogy,
                      size: 14,
                      color: _prioritizeEbbinghausDueIntervals
                          ? tokens.textOnAccent
                          : tokens.accentPrimary,
                      tintCustomAsset: true,
                    ),
                    label: const Text(
                      'Priorizar Intervalos Débiles (Ebbinghaus)',
                    ),
                    selected: _prioritizeEbbinghausDueIntervals,
                    showCheckmark: true,
                    checkmarkColor: tokens.textOnAccent,
                    selectedColor: tokens.accentPrimary,
                    backgroundColor: tokens.elevatedSurface,
                    labelStyle: TextStyle(
                      color: _prioritizeEbbinghausDueIntervals
                          ? tokens.textOnAccent
                          : tokens.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                    side: BorderSide(
                      color: _prioritizeEbbinghausDueIntervals
                          ? tokens.accentPrimary
                          : tokens.borderHairline,
                    ),
                    onSelected: (selected) {
                      _updateView(() {
                        _prioritizeEbbinghausDueIntervals = selected;
                      });
                    },
                  ),
                  Text(
                    _prioritizeEbbinghausDueIntervals
                        ? 'Modo Adaptativo'
                        : 'Modo Aleatorio Libre',
                    style: TextStyle(
                      color: _prioritizeEbbinghausDueIntervals
                          ? tokens.accentPrimary
                          : tokens.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                key: const Key('ebbinghaus_due_intervals_badge'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: tokens.elevatedSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: dueItems.isEmpty
                        ? tokens.accentSuccess.withValues(alpha: 0.4)
                        : tokens.accentWarning.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  'Intervalos por reforzar: $dueSummary',
                  style: TextStyle(
                    color: dueItems.isEmpty
                        ? tokens.accentSuccess
                        : tokens.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatBadge(
    String label,
    String value,
    Color accentColor,
    StudioDesignTokens tokens,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 8,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: TextStyle(
              color: accentColor,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
