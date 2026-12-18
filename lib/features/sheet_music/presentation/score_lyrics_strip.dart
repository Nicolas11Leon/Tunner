import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/score_lyrics_entity.dart';

/// Renders aligned vocal lyric syllables and hyphens beneath the staff.
class ScoreLyricsStrip extends StatelessWidget {
  final List<ScoreLyricSyllable> syllables;
  final List<double> noteXCoordinates;
  final double width;
  final ValueChanged<ScoreLyricSyllable>? onSyllableTap;

  const ScoreLyricsStrip({
    super.key,
    required this.syllables,
    required this.noteXCoordinates,
    this.width = 480.0,
    this.onSyllableTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      width: width,
      height: 30,
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        children: [
          for (int i = 0; i < syllables.length; i++)
            _buildSyllableWidget(tokens, syllables[i], i),
        ],
      ),
    );
  }

  Widget _buildSyllableWidget(
    StudioDesignTokens tokens,
    ScoreLyricSyllable syl,
    int listIdx,
  ) {
    final x = syl.noteIndex < noteXCoordinates.length
        ? noteXCoordinates[syl.noteIndex]
        : (listIdx * 40.0) + 16.0;
    final label = syl.needsTrailingHyphen
        ? '${syl.text} -'
        : (syl.extend ? '${syl.text} ___' : syl.text);

    return Positioned(
      left: (x - 12.0).clamp(4.0, width - 36.0),
      top: 6,
      child: GestureDetector(
        key: ValueKey('lyric_${syl.noteIndex}_v${syl.verseNumber}'),
        onTap: onSyllableTap == null ? null : () => onSyllableTap!(syl),
        child: Text(
          label,
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
