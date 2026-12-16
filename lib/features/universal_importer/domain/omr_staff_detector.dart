import 'dart:math' as math;

import 'omr_models.dart';

class OmrStaffDetector {
  const OmrStaffDetector();

  List<StaffSystem> detectStaffSystems(List<OmrLine> lines) {
    final hLines = lines
        .where((l) => l.isHorizontal && l.length >= 80.0)
        .toList();
    if (hLines.length < 5) return const [];

    hLines.sort((a, b) => a.midY.compareTo(b.midY));

    final staves = <StaffSystem>[];
    int i = 0;

    while (i <= hLines.length - 5) {
      final candidateLines = hLines.sublist(i, i + 5);
      final yCoords = candidateLines.map((l) => l.midY).toList();

      final spacings = <double>[];
      for (int k = 0; k < 4; k++) {
        spacings.add(yCoords[k + 1] - yCoords[k]);
      }

      final avgSpacing = spacings.reduce((a, b) => a + b) / 4.0;

      // Espaciado tipico de pentagramas impresos (3 a 40 pt) con desviacion minima (< 2.5 pt)
      bool isEquidistant = avgSpacing >= 3.0 && avgSpacing <= 40.0;
      if (isEquidistant) {
        for (final sp in spacings) {
          if ((sp - avgSpacing).abs() > 2.5) {
            isEquidistant = false;
            break;
          }
        }
      }

      if (isEquidistant) {
        final minLen = candidateLines.map((l) => l.length).reduce(math.min);
        final maxLen = candidateLines.map((l) => l.length).reduce(math.max);
        final minStartX = candidateLines.map((l) => l.minX).reduce(math.min);
        final maxStartX = candidateLines.map((l) => l.minX).reduce(math.max);
        if (minLen < maxLen * 0.80 || (maxStartX - minStartX) > maxLen * 0.20) {
          isEquidistant = false;
        }
      }

      if (isEquidistant) {
        final startX = candidateLines.map((l) => l.minX).reduce(math.min);
        final endX = candidateLines.map((l) => l.maxX).reduce(math.max);

        staves.add(
          StaffSystem(
            lineY: yCoords,
            staffSpace: avgSpacing,
            startX: startX,
            endX: endX,
          ),
        );
        i += 5;
      } else {
        i++;
      }
    }

    // Ordenar sistemas de arriba hacia abajo (mayor Y a menor Y en espacio vectorial PDF)
    staves.sort((a, b) => b.bottomY.compareTo(a.bottomY));

    return staves;
  }

  /// Groups adjacent staves only when a connector spans both staff bodies.
  List<List<int>> groupByExplicitConnectors(
    List<StaffSystem> staves,
    List<OmrLine> lines,
  ) {
    if (staves.isEmpty) return const [];
    final groups = <List<int>>[];
    var group = <int>[0];
    for (var i = 0; i + 1 < staves.length; i++) {
      final upper = staves[i];
      final lower = staves[i + 1];
      final overlapStart = math.max(upper.startX, lower.startX);
      final overlapEnd = math.min(upper.endX, lower.endX);
      final connected =
          overlapEnd > overlapStart &&
          lines.any((line) {
            if (!line.isVertical) return false;
            final x = line.midX;
            return x >= overlapStart &&
                x <= overlapEnd &&
                line.minY <= lower.topY &&
                line.maxY >= upper.bottomY;
          });
      if (connected) {
        group.add(i + 1);
      } else {
        groups.add(group);
        group = [i + 1];
      }
    }
    groups.add(group);
    return groups;
  }
}
