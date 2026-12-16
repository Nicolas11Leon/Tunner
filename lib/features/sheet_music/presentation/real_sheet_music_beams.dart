part of 'real_sheet_music_painter.dart';

extension _ScoreBeams on RealSheetMusicPainter {
  EngravedBeamGroupLayout _buildBeamGroupLayout({
    required BeamGroupPlan group,
    required List<EngravingNoteInput> currentInputs,
    required List<Offset> noteCenters,
    required double baseLine1Y,
    required double staffSpacing,
    required SmuflEngravingDefaults engraving,
    required double Function(int noteIndex) noteBaseCenterX,
  }) {
    final cols = group.columns;
    final stemIsUp = group.stemIsUp;
    final stemXs = <double>[];
    final beamSideYs = <double>[];
    final startYs = <double>[];
    int maxBeamCount = 1;

    for (final col in cols) {
      if (col.figure.beamCount > maxBeamCount) {
        maxBeamCount = col.figure.beamCount;
      }
      final baseCenterX =
          noteBaseCenterX(col.noteIndices.first) +
          (col.crossVoiceDxSpaces * staffSpacing);
      final glyphName = col.figure.noteheadGlyphName;
      final stemX = _smuflEngine.computeStemX(
        Offset(baseCenterX, 0.0),
        staffSpacing,
        isUp: stemIsUp,
        noteheadGlyphName: glyphName,
      );
      stemXs.add(stemX);

      final beamSideIdx = stemIsUp
          ? col.noteIndices.last
          : col.noteIndices.first;
      final awaySideIdx = stemIsUp
          ? col.noteIndices.first
          : col.noteIndices.last;
      beamSideYs.add(noteCenters[beamSideIdx].dy);
      startYs.add(
        _smuflEngine.computeStemStartY(
          Offset(baseCenterX, noteCenters[awaySideIdx].dy),
          staffSpacing,
          isUp: stemIsUp,
          noteheadGlyphName: glyphName,
        ),
      );
    }

    final double firstX = stemXs.first;
    final double lastX = stemXs.last;
    final double spanX = lastX - firstX;
    final double firstY = beamSideYs.first;
    final double lastY = beamSideYs.last;

    bool isConcave = false;
    if (cols.length >= 3) {
      for (int i = 1; i < cols.length - 1; i++) {
        if (stemIsUp && beamSideYs[i] < math.min(firstY, lastY)) {
          isConcave = true;
          break;
        }
        if (!stemIsUp && beamSideYs[i] > math.max(firstY, lastY)) {
          isConcave = true;
          break;
        }
      }
    }

    double slope = 0.0;
    if (!isConcave && spanX.abs() > 1e-4 && (lastY - firstY).abs() > 1e-4) {
      final rawSlope = (lastY - firstY) / spanX;
      final maxSlopeFromRise = (staffSpacing * 1.5) / spanX;
      final maxSlope = math.min(0.30, maxSlopeFromRise);
      slope = rawSlope.clamp(-maxSlope, maxSlope);
    }

    final double beamStep =
        staffSpacing * (engraving.beamThickness + engraving.beamSpacing);
    final double extraBeamClearance = (maxBeamCount - 1) * beamStep * 0.65;
    final double defaultStemLen =
        (SmuflGlyphPathEngine.defaultStemLengthSpaces * staffSpacing) +
        extraBeamClearance;
    final double minClearance = (2.5 * staffSpacing) + extraBeamClearance;

    double y0 = stemIsUp
        ? (firstY - defaultStemLen)
        : (firstY + defaultStemLen);

    if (stemIsUp) {
      double maxViolation = 0.0;
      for (int i = 0; i < cols.length; i++) {
        final lineY = y0 + (slope * (stemXs[i] - firstX));
        final maxAllowedY = beamSideYs[i] - minClearance;
        if (lineY > maxAllowedY) {
          maxViolation = math.max(maxViolation, lineY - maxAllowedY);
        }
      }
      y0 -= maxViolation;
    } else {
      double maxViolation = 0.0;
      for (int i = 0; i < cols.length; i++) {
        final lineY = y0 + (slope * (stemXs[i] - firstX));
        final minAllowedY = beamSideYs[i] + minClearance;
        if (lineY < minAllowedY) {
          maxViolation = math.max(maxViolation, minAllowedY - lineY);
        }
      }
      y0 += maxViolation;
    }

    double beamYAt(double x) => y0 + (slope * (x - firstX));

    final stems = <EngravedStemLayout>[
      for (int i = 0; i < cols.length; i++)
        EngravedStemLayout(
          staff: cols[i].staff,
          voice: cols[i].voice,
          startTick: cols[i].startTick,
          noteIndices: cols[i].noteIndices,
          isUp: stemIsUp,
          stemX: stemXs[i],
          startY: startYs[i],
          endY: beamYAt(stemXs[i]),
          flagCount: 0,
          isBeamed: true,
        ),
    ];

    final segments = <EngravedBeamSegmentLayout>[];
    for (final seg in group.segments) {
      final offsetSign = stemIsUp ? 1.0 : -1.0;
      final levelOffsetY = (seg.level - 1) * beamStep * offsetSign;

      if (!seg.isFractionalHook) {
        final sx = stemXs[seg.startColumnIndex];
        final ex = stemXs[seg.endColumnIndex];
        segments.add(
          EngravedBeamSegmentLayout(
            level: seg.level,
            start: Offset(sx, beamYAt(sx) + levelOffsetY),
            end: Offset(ex, beamYAt(ex) + levelOffsetY),
          ),
        );
      } else {
        final colIdx = seg.startColumnIndex;
        final sx = stemXs[colIdx];
        final double neighborDist;
        if (seg.hookPointsRight && colIdx + 1 < stemXs.length) {
          neighborDist = (stemXs[colIdx + 1] - sx).abs() * 0.48;
        } else if (!seg.hookPointsRight && colIdx - 1 >= 0) {
          neighborDist = (sx - stemXs[colIdx - 1]).abs() * 0.48;
        } else {
          neighborDist = staffSpacing * 0.9;
        }
        final hookLen = math.min(
          staffSpacing * 0.95,
          math.max(4.0, neighborDist),
        );
        final ex = seg.hookPointsRight ? (sx + hookLen) : (sx - hookLen);
        segments.add(
          EngravedBeamSegmentLayout(
            level: seg.level,
            start: Offset(sx, beamYAt(sx) + levelOffsetY),
            end: Offset(ex, beamYAt(ex) + levelOffsetY),
            isFractionalHook: true,
          ),
        );
      }
    }

    return EngravedBeamGroupLayout(
      staff: group.staff,
      voice: group.voice,
      stemIsUp: stemIsUp,
      stems: stems,
      segments: segments,
      primaryStart: Offset(firstX, beamYAt(firstX)),
      primaryEnd: Offset(lastX, beamYAt(lastX)),
      slope: slope,
    );
  }
}
