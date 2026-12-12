import 'omr_models.dart';

/// Señal conservadora: dos líneas de barra y dos puntos rellenos en los
/// espacios centrales. Las dimensiones se expresan en espacios de pentagrama.
class OmrRepeatMark {
  final double x;
  final bool forward;
  final Set<int> dotIndices;
  const OmrRepeatMark(this.x, this.forward, this.dotIndices);
}

class OmrRepeatDetector {
  const OmrRepeatDetector();

  List<OmrRepeatMark> detect(
    StaffSystem staff,
    List<OmrLine> lines,
    List<OmrRect> rects,
  ) {
    final sp = staff.staffSpace;
    final bars = lines
        .where(
          (l) =>
              l.isVertical &&
              l.minY <= staff.bottomY + sp * .3 &&
              l.maxY >= staff.topY - sp * .3 &&
              l.midX >= staff.startX - sp &&
              l.midX <= staff.endX + sp,
        )
        .toList();
    final result = <OmrRepeatMark>[];
    for (var i = 0; i < bars.length; i++) {
      for (var j = i + 1; j < bars.length; j++) {
        final left = bars[i].midX < bars[j].midX ? bars[i].midX : bars[j].midX;
        final right = bars[i].midX < bars[j].midX ? bars[j].midX : bars[i].midX;
        if (right - left < sp * .15 || right - left > sp * 1.2) continue;
        for (final forward in [true, false]) {
          final dots = <int>[];
          for (var n = 0; n < rects.length; n++) {
            final r = rects[n];
            final distance = forward ? r.centerX - right : left - r.centerX;
            if (!r.isFilled ||
                r.width <= 0 ||
                r.height <= 0 ||
                r.width > sp * .6 ||
                r.height > sp * .6 ||
                distance < sp * .1 ||
                distance > sp * 1.5) {
              continue;
            }
            final middle = staff.bottomY + 2 * sp;
            if ((r.centerY - (middle - sp * .5)).abs() <= sp * .25 ||
                (r.centerY - (middle + sp * .5)).abs() <= sp * .25) {
              dots.add(n);
            }
          }
          if (dots.any((i) => rects[i].centerY < staff.bottomY + 2 * sp) &&
              dots.any((i) => rects[i].centerY > staff.bottomY + 2 * sp)) {
            result.add(
              OmrRepeatMark((left + right) / 2, forward, dots.toSet()),
            );
          }
        }
      }
    }
    return result;
  }
}
