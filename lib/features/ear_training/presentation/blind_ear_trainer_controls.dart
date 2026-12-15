part of 'blind_ear_trainer_modal.dart';

extension _TrainerControls on _BlindEarTrainerModalState {
  Widget _buildStimulusView(StudioDesignTokens tokens, EarTrainingQuestion? q) {
    return Container(
      key: const Key('ear_trainer_stimulus_box'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isPlayingAudio ? tokens.accentPrimary : tokens.borderHairline,
          width: _isPlayingAudio ? 2.0 : 1.0,
        ),
      ),
      child: Column(
        children: [
          // Botón circular central para reproducir
          GestureDetector(
            key: const Key('btn_replay_stimulus'),
            onTap: _playIntervalStimulus,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isPlayingAudio
                    ? tokens.accentPrimary
                    : tokens.elevatedSurface,
                border: Border.all(color: tokens.accentPrimary, width: 2),
                boxShadow: _isPlayingAudio
                    ? [
                        BoxShadow(
                          color: tokens.accentPrimary.withValues(alpha: 0.35),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: StudioIcon(
                  _isPlayingAudio
                      ? StudioIconId.audioVolumeOn
                      : StudioIconId.transportPlay,
                  color: _isPlayingAudio
                      ? tokens.textOnAccent
                      : tokens.accentPrimary,
                  size: 32,
                  tintCustomAsset: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _isPlayingAudio
                ? 'Escuchando intervalo...'
                : 'Toca o presiona [Espacio] para re-escuchar',
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          // Modo a Ciegas vs Detalle revelado
          if (_isBlindModeActive && _lastResult == null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.inputSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Text(
                'MODO A CIEGAS: PERCEPCIÓN AUDITIVA PURA',
                style: TextStyle(
                  color: tokens.accentWarning,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Nota Base: ${q?.baseNoteName ?? ''}',
                  style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                ),
                const SizedBox(width: 12),
                StudioIcon(
                  (q?.isAscending ?? true)
                      ? StudioIconId.transportForward
                      : StudioIconId.transportRewind,
                  size: 14,
                  color: tokens.accentPrimary,
                  tintCustomAsset: true,
                  fallbackOverride: (q?.isAscending ?? true)
                      ? Icons.arrow_upward
                      : Icons.arrow_downward,
                ),
                const SizedBox(width: 4),
                Text(
                  (q?.isAscending ?? true) ? 'Ascendente' : 'Descendente',
                  style: TextStyle(
                    color: tokens.accentPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildOptionsView(StudioDesignTokens tokens, EarTrainingQuestion q) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 2.6,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: q.options.length,
      itemBuilder: (ctx, index) {
        final option = q.options[index];
        final isAnswered = _lastResult != null;
        final isTarget = option == q.targetInterval;
        final isSelected = _lastResult?.selectedInterval == option;

        Color buttonBg = tokens.panelBackground;
        Color borderColor = tokens.borderHairline;

        if (isAnswered) {
          if (isTarget) {
            buttonBg = tokens.accentSuccess.withValues(alpha: 0.16);
            borderColor = tokens.accentSuccess;
          } else if (isSelected) {
            buttonBg = tokens.accentDanger.withValues(alpha: 0.16);
            borderColor = tokens.accentDanger;
          }
        }

        return InkWell(
          key: Key('btn_interval_option_$index'),
          onTap: isAnswered ? null : () => _selectOption(index),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: buttonBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: isTarget && isAnswered ? 2.0 : 1.0,
              ),
            ),
            child: Row(
              children: [
                // Badge del atajo de teclado [1]..[4]
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.elevatedSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        option.shortName,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        option.displayName,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 10,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
