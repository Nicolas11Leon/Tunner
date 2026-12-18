import 'package:flutter/material.dart';

import '../../../core/design_system/studio_design_system.dart';
import 'dj_track_loader_content.dart';

class DjTrackLoaderPresetCard extends StatelessWidget {
  final DjStudioPresetTrack track;
  final String deckId;
  final Color accentColor;
  final VoidCallback onPreview;
  final VoidCallback onLoad;

  const DjTrackLoaderPresetCard({
    super.key,
    required this.track,
    required this.deckId,
    required this.accentColor,
    required this.onPreview,
    required this.onLoad,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.elevatedSurface,
        borderRadius: BorderRadius.circular(tokens.radiusSmall),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact =
              constraints.maxWidth < 460 ||
              MediaQuery.textScalerOf(context).scale(1.0) > 1.15;
          final bpmBadge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                Text(
                  track.bpm.toStringAsFixed(0),
                  style: TextStyle(
                    color: tokens.accentPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                  ),
                ),
                const Text(
                  'BPM',
                  style: TextStyle(color: Colors.white38, fontSize: 8),
                ),
              ],
            ),
          );
          final camelotBadge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              track.camelotKey,
              style: TextStyle(
                color: tokens.accentSecondary,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          );
          final cueButton = IconButton(
            tooltip: 'Preescucha Cue',
            visualDensity: VisualDensity.compact,
            onPressed: onPreview,
            icon: const StudioIcon(StudioIconId.audioHeadphones, size: 17),
          );
          final loadButton = ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
            ),
            onPressed: onLoad,
            child: Text(
              'CARGAR EN $deckId',
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
            ),
          );
          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    bpmBadge,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${track.artist} • ${track.genre}',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 10,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    cueButton,
                    const SizedBox(width: 4),
                    loadButton,
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    camelotBadge,
                    Text(
                      'Stems: ${track.stemsDescription}',
                      style: TextStyle(
                        color: tokens.accentSuccess,
                        fontSize: 9.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              bpmBadge,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${track.artist} • ${track.genre}',
                      style: TextStyle(color: tokens.textMuted, fontSize: 10),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Stems: ${track.stemsDescription}',
                      style: TextStyle(
                        color: tokens.accentSuccess,
                        fontSize: 9.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              camelotBadge,
              const SizedBox(width: 8),
              cueButton,
              const SizedBox(width: 4),
              loadButton,
            ],
          );
        },
      ),
    );
  }
}
