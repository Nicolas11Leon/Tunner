import 'package:flutter/material.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../domain/dj_deck_entity.dart';

/// Tactile transport action row (CUE and PLAY/PAUSE) for a DJ deck panel.
class DjDeckTransportRow extends StatelessWidget {
  final DjDeckEntity deck;
  final Color accentColor;
  final bool isCueActive;
  final VoidCallback onCue;
  final VoidCallback onTogglePlay;

  const DjDeckTransportRow({
    super.key,
    required this.deck,
    required this.accentColor,
    required this.isCueActive,
    required this.onCue,
    required this.onTogglePlay,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Row(
      children: [
        Expanded(
          child: ElevatedButton(
            onPressed: onCue,
            style: ElevatedButton.styleFrom(
              backgroundColor: isCueActive
                  ? tokens.accentWarning
                  : tokens.accentWarning.withValues(alpha: 0.45),
              foregroundColor: Colors.white,
              side: BorderSide(
                color: tokens.accentWarning,
                width: isCueActive ? 2.0 : 1.0,
              ),
              shadowColor: isCueActive
                  ? tokens.accentWarning
                  : Colors.transparent,
              elevation: isCueActive ? 6.0 : 1.0,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: const Text(
              'CUE',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: ElevatedButton.icon(
            onPressed: onTogglePlay,
            icon: StudioIcon(
              deck.isPlaying
                  ? StudioIconId.transportPause
                  : StudioIconId.transportPlay,
              size: 18,
              color: deck.isPlaying ? Colors.white : Colors.black,
              tintCustomAsset: true,
            ),
            label: Text(
              deck.isPlaying ? 'PAUSE' : 'PLAY',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 1.0,
                color: deck.isPlaying ? Colors.white : Colors.black,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: deck.isPlaying
                  ? tokens.accentSuccess
                  : accentColor,
              foregroundColor: deck.isPlaying ? Colors.white : Colors.black,
              side: BorderSide(
                color: deck.isPlaying
                    ? tokens.accentSuccess
                    : Colors.transparent,
                width: deck.isPlaying ? 2.0 : 0.0,
              ),
              shadowColor: deck.isPlaying
                  ? tokens.accentSuccess
                  : Colors.transparent,
              elevation: deck.isPlaying ? 6.0 : 2.0,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
