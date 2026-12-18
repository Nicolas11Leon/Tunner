import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import '../domain/tablature_ergonomic_engine.dart';

/// Synchronized guitar/bass tablature strip aligned horizontally with the staff
/// note X-coordinates, supporting tap-to-cycle ergonomic string fingering.
class SynchronizedTablatureStrip extends StatelessWidget {
  final TabInstrumentProfile profile;
  final List<TablaturePosition> positions;
  final List<double> noteXCoordinates;
  final int? activeNoteIndex;
  final ValueChanged<int>? onNoteCycleString;
  final double width;

  const SynchronizedTablatureStrip({
    super.key,
    required this.profile,
    required this.positions,
    required this.noteXCoordinates,
    this.activeNoteIndex,
    this.onNoteCycleString,
    this.width = 480.0,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = StudioThemeScope.tokensOf(context);
    final stringCount = profile.stringCount;
    final height = (stringCount * 16.0) + 16.0;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _TablatureGridPainter(
                stringCount: stringCount,
                lineColor: tokens.borderHairline,
                labelColor: tokens.textMuted,
              ),
            ),
          ),
          for (
            int i = 0;
            i < positions.length && i < noteXCoordinates.length;
            i++
          )
            _buildFretBadge(
              tokens: tokens,
              pos: positions[i],
              x: noteXCoordinates[i],
              stringCount: stringCount,
              isActive: activeNoteIndex == i,
              index: i,
            ),
        ],
      ),
    );
  }

  Widget _buildFretBadge({
    required StudioDesignTokens tokens,
    required TablaturePosition pos,
    required double x,
    required int stringCount,
    required bool isActive,
    required int index,
  }) {
    // Visual row 0 is the highest-pitched string.
    final row = (stringCount - 1) - pos.stringIndex;
    final top = 8.0 + (row * 16.0) - 8.0;
    return Positioned(
      left: (x - 10.0).clamp(24.0, width - 22.0),
      top: top.clamp(0.0, (stringCount * 16.0)),
      child: GestureDetector(
        key: ValueKey('tab_note_$index'),
        onTap: onNoteCycleString == null
            ? null
            : () => onNoteCycleString!(index),
        child: Container(
          width: 20,
          height: 16,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isActive
                ? tokens.accentPrimary
                : (pos.isManuallyEdited
                      ? tokens.accentSecondary.withValues(alpha: 0.25)
                      : tokens.elevatedSurface),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            '${pos.fret}',
            style: TextStyle(
              color: isActive ? tokens.textOnAccent : tokens.textPrimary,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _TablatureGridPainter extends CustomPainter {
  final int stringCount;
  final Color lineColor;
  final Color labelColor;

  _TablatureGridPainter({
    required this.stringCount,
    required this.lineColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    for (int s = 0; s < stringCount; s++) {
      final y = 8.0 + (s * 16.0);
      canvas.drawLine(Offset(20, y), Offset(size.width - 8, y), paint);
    }

    final tp = TextPainter(
      text: TextSpan(
        text: 'T\nA\nB',
        style: TextStyle(
          color: labelColor,
          fontSize: 9,
          fontWeight: FontWeight.bold,
          height: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(6, (size.height - tp.height) / 2));
  }

  @override
  bool shouldRepaint(covariant _TablatureGridPainter oldDelegate) =>
      oldDelegate.stringCount != stringCount ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.labelColor != labelColor;
}
