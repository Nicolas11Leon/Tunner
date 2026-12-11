part of 'real_sheet_music_painter.dart';

extension _ScoreStaticPaint on RealSheetMusicPainter {
  void _paintStaticScore(Canvas canvas, Size size) {
    final engraving = _smuflEngine.engravingDefaults;
    final double staffSpacing = _computeStaffSpacing(
      size,
    );
    final double staffLineThickness = math.max(
      1.0,
      staffSpacing * engraving.staffLineThickness,
    );
    final double thinBarlineThickness = math.max(
      1.0,
      staffSpacing * engraving.thinBarlineThickness,
    );
    final double thickBarlineThickness = math.max(
      2.5,
      staffSpacing * engraving.thickBarlineThickness,
    );
    final linePaint = Paint()
      ..color = palette.staffLinesColor
      ..strokeWidth = staffLineThickness;

    final double leftMargin = _computeLeftMargin();
    const double rightMargin = 20.0;
    final double playAreaWidth = math.max(
      1.0,
      size.width - leftMargin - rightMargin,
    );
    final int totalMeasureTicks = math.max(
      1,
      timeSignature.totalTicksForPpq(ticksPerQuarter),
    );
    final double stepWidth = playAreaWidth / totalMeasureTicks;
    final double centerY = size.height / 2;

    double baseLine1Y = centerY + (staffSpacing * 2);
    double topStaffY = baseLine1Y - (4 * staffSpacing);
    double centerLine3Y = baseLine1Y - (2 * staffSpacing);

    if (clef == InstrumentClef.grandStaff) {
      final double grandSystemHeight = 11.5 * staffSpacing;
      final double grandTrebleLine1Y =
          ((size.height - grandSystemHeight) / 2.0) + (4.0 * staffSpacing);
      final double grandBassLine1Y = grandTrebleLine1Y + (7.5 * staffSpacing);
      baseLine1Y = grandTrebleLine1Y;
      topStaffY = grandTrebleLine1Y - (4.0 * staffSpacing);
      centerLine3Y = grandTrebleLine1Y - (2.0 * staffSpacing);

      for (int i = 0; i < 5; i++) {
        final double ty = grandTrebleLine1Y - (i * staffSpacing);
        final double by = grandBassLine1Y - (i * staffSpacing);
        canvas.drawLine(Offset(0, ty), Offset(size.width, ty), linePaint);
        canvas.drawLine(Offset(0, by), Offset(size.width, by), linePaint);
      }

      _smuflEngine.drawBrace(
        canvas,
        topLeft: Offset(16, topStaffY),
        totalHeight: grandSystemHeight,
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
      );
      _smuflEngine.drawGClef(
        canvas,
        anchorLine2: Offset(28, grandTrebleLine1Y - staffSpacing),
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
      );
      _smuflEngine.drawFClef(
        canvas,
        anchorLine4: Offset(28, grandBassLine1Y - (3.0 * staffSpacing)),
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
      );
    } else {
      for (int i = 0; i < 5; i++) {
        double y = baseLine1Y - (i * staffSpacing);
        canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
      }
    }

    final beatWindows = EngravingTimeContext.beatWindows(
      timeSignature: timeSignature.toTheory(),
      ticksPerQuarter: ticksPerQuarter,
    );
    final beatGuidePaint = Paint()
      ..color = palette.staffLinesColor.withValues(alpha: 0.25)
      ..strokeWidth = 1.0;
    for (final window in beatWindows) {
      final double beatX = leftMargin + (window.$1 * stepWidth);
      canvas.drawLine(
        Offset(beatX, topStaffY - (staffSpacing * 0.6)),
        Offset(beatX, baseLine1Y + (staffSpacing * 0.6)),
        beatGuidePaint,
      );
    }

    final double barX = size.width - rightMargin;
    if (measureIndex == totalMeasures - 1) {
      canvas.drawLine(
        Offset(
          barX - (staffSpacing * engraving.thinThickBarlineSeparation * 1.1),
          topStaffY,
        ),
        Offset(
          barX - (staffSpacing * engraving.thinThickBarlineSeparation * 1.1),
          baseLine1Y,
        ),
        linePaint..strokeWidth = thinBarlineThickness,
      );
      canvas.drawLine(
        Offset(barX, topStaffY),
        Offset(barX, baseLine1Y),
        linePaint..strokeWidth = thickBarlineThickness,
      );
    } else {
      canvas.drawLine(
        Offset(barX, topStaffY),
        Offset(barX, baseLine1Y),
        linePaint..strokeWidth = thinBarlineThickness,
      );
    }

    _drawUnicodeText(
      canvas,
      "${measureIndex + 1}",
      leftMargin - 15,
      topStaffY - 14,
      13,
      palette.textMutedColor,
    );

    if (clef == InstrumentClef.grandStaff) {
      // Both clefs and brace already drawn above.
    } else if (clef == InstrumentClef.bass) {
      final line4Y = baseLine1Y - (3 * staffSpacing);
      _smuflEngine.drawFClef(
        canvas,
        anchorLine4: Offset(28, line4Y),
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
      );
    } else if (clef == InstrumentClef.alto) {
      final line3Y = baseLine1Y - (2 * staffSpacing);
      _smuflEngine.drawCClef(
        canvas,
        anchorLine: Offset(28, line3Y),
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
      );
    } else if (clef == InstrumentClef.tenor) {
      final line4Y = baseLine1Y - (3 * staffSpacing);
      _smuflEngine.drawCClef(
        canvas,
        anchorLine: Offset(28, line4Y),
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
      );
    } else if (clef == InstrumentClef.treble8va) {
      final line2Y = baseLine1Y - (1 * staffSpacing);
      _smuflEngine.drawGClef(
        canvas,
        anchorLine2: Offset(28, line2Y),
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
        is8va: true,
      );
    } else {
      final line2Y = baseLine1Y - (1 * staffSpacing);
      _smuflEngine.drawGClef(
        canvas,
        anchorLine2: Offset(28, line2Y),
        staffSpace: staffSpacing,
        color: palette.musicalSymbolsColor,
      );
    }

    if (keySignatureFifths != 0) {
      final isSharps = keySignatureFifths > 0;
      final count = keySignatureFifths.abs().clamp(0, 7);
      final accidentalChar = isSharps ? '#' : 'b';

      final trebleSharpSteps = [8, 5, 9, 6, 3, 7, 4];
      final trebleFlatSteps = [4, 7, 3, 6, 2, 5, 1];
      final bassSharpSteps = [6, 3, 7, 4, 1, 5, 2];
      final bassFlatSteps = [2, 5, 1, 4, 0, 3, -1];
      final altoSharpSteps = [7, 4, 8, 5, 2, 6, 3];
      final altoFlatSteps = [3, 6, 2, 5, 1, 4, 0];

      List<int> steps;
      if (clef == InstrumentClef.bass) {
        steps = isSharps ? bassSharpSteps : bassFlatSteps;
      } else if (clef == InstrumentClef.alto) {
        steps = isSharps ? altoSharpSteps : altoFlatSteps;
      } else {
        steps = isSharps ? trebleSharpSteps : trebleFlatSteps;
      }

      for (int i = 0; i < count; i++) {
        final double accX = 42.0 + (i * 7.5);
        final double accY = baseLine1Y - (steps[i] * (staffSpacing / 2.0));
        _smuflEngine.drawAccidental(
          canvas,
          center: Offset(accX, accY),
          staffSpace: staffSpacing,
          accidental: accidentalChar,
          color: palette.musicalSymbolsColor,
        );
      }
    }

    final double timeSigX = 56.0 + (keySignatureFifths.abs().clamp(0, 7) * 7.5);
    _smuflEngine.drawTimeSignatureNumber(
      canvas,
      number: timeSignature.numerator,
      center: Offset(timeSigX, centerY - staffSpacing),
      staffSpace: staffSpacing,
      color: palette.musicalSymbolsColor,
    );
    _smuflEngine.drawTimeSignatureNumber(
      canvas,
      number: timeSignature.denominator,
      center: Offset(timeSigX, centerY + staffSpacing),
      staffSpace: staffSpacing,
      color: palette.musicalSymbolsColor,
    );

    final layout = computeEngravingLayout(size);
    final noteColors = <int, Color>{};

    for (final noteLayout in layout.notes) {
      final idx = noteLayout.noteIndex;
      final note = noteLayout.note;
      final double startX = leftMargin + (note.startTick * stepWidth);
      final isSelected = selectedNoteIndex == idx;

      if (isSelected) {
        final highlightPaint = Paint()
          ..color = palette.secondaryAccent.withValues(alpha: 0.28)
          ..style = PaintingStyle.fill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              startX + 1,
              topStaffY - staffSpacing,
              (note.durationTicks * stepWidth) - 2,
              6 * staffSpacing,
            ),
            const Radius.circular(6),
          ),
          highlightPaint,
        );
      }

      final noteColor = RealSheetMusicPainter.resolveNoteEvaluationColor(
        isSelected: isSelected,
        isRest: note.isRest,
        noteIndex: idx,
        totalNotes: math.max(1, notes.length),
        history: history,
        palette: palette,
        enableSemanticColoring: enableSemanticNoteColoring,
        noteStartSubTick: note.startTick,
        noteEndSubTick: note.endTick,
        totalMeasureTicks: totalMeasureTicks,
      );
      noteColors[idx] = noteColor;

      if (note.isRest) {
        _smuflEngine.drawRest(
          canvas,
          centerLine3: Offset(noteLayout.center.dx, centerLine3Y),
          staffSpace: staffSpacing,
          durationTicks: note.durationTicks,
          durationBase: noteLayout.figure.base,
          ticksPerQuarter: ticksPerQuarter,
          color: noteColor,
        );
        for (final dotCenter in noteLayout.dotCenters) {
          _smuflEngine.drawAugmentationDot(
            canvas,
            center: dotCenter,
            staffSpace: staffSpacing,
            color: noteColor,
          );
        }
      } else {
        if (noteLayout.displayedAccidental != null &&
            noteLayout.accidentalCenter != null) {
          _smuflEngine.drawAccidental(
            canvas,
            center: noteLayout.accidentalCenter!,
            staffSpace: staffSpacing,
            accidental: noteLayout.displayedAccidental!,
            color: noteColor,
          );
        }

        _smuflEngine.drawNotehead(
          canvas,
          center: noteLayout.center,
          staffSpace: staffSpacing,
          color: noteColor,
          isWhole: noteLayout.figure.isWhole,
          isHalf: noteLayout.figure.isHalf,
        );

        for (final dotCenter in noteLayout.dotCenters) {
          _smuflEngine.drawAugmentationDot(
            canvas,
            center: dotCenter,
            staffSpace: staffSpacing,
            color: noteColor,
          );
        }

        _smuflEngine.drawLedgerLines(
          canvas,
          noteCenter: noteLayout.center,
          staffSpace: staffSpacing,
          stepFromLine1: noteLayout.stepFromLine1,
          color: noteColor,
          isWhole: noteLayout.figure.isWhole,
        );
      }
    }

    // Plicas unificadas, individuales y banderillas
    for (final stem in layout.stems) {
      final stemColor = stem.noteIndices.length == 1
          ? (noteColors[stem.noteIndices.first] ?? palette.musicalSymbolsColor)
          : (stem.noteIndices.any((i) => i == selectedNoteIndex)
                ? palette.secondaryAccent
                : palette.musicalSymbolsColor);

      _smuflEngine.drawStemSegment(
        canvas,
        stemX: stem.stemX,
        startY: stem.startY,
        endY: stem.endY,
        staffSpace: staffSpacing,
        color: stemColor,
      );

      if (!stem.isBeamed && stem.flagCount > 0) {
        _smuflEngine.drawFlag(
          canvas,
          stemTip: Offset(stem.stemX, stem.endY),
          staffSpace: staffSpacing,
          isUp: stem.isUp,
          flagCount: stem.flagCount,
          color: stemColor,
        );
      }
    }

    // Barras de agrupacion (`beaming`) primarias, secundarias y parciales
    final beamPaint = Paint()
      ..color = palette.musicalSymbolsColor
      ..strokeWidth = math.max(3.0, staffSpacing * engraving.beamThickness)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    for (final group in layout.beamGroups) {
      for (final seg in group.segments) {
        canvas.drawLine(seg.start, seg.end, beamPaint);
      }
    }

    // Ligaduras de prolongacion (`tie`) intra-compas e inter-compas
    for (final tie in layout.ties) {
      final tieColor =
          noteColors[tie.sourceNoteIndex] ?? palette.musicalSymbolsColor;
      final tiePaint = Paint()
        ..color = tieColor
        ..strokeWidth = math.max(
          1.4,
          staffSpacing * engraving.tieMidpointThickness,
        )
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final tiePath = Path()
        ..moveTo(tie.start.dx, tie.start.dy)
        ..quadraticBezierTo(
          tie.control.dx,
          tie.control.dy,
          tie.end.dx,
          tie.end.dy,
        );
      canvas.drawPath(tiePath, tiePaint);
    }

    if (loopStartMeasure != null && loopEndMeasure != null) {
      final badgeText =
          'LOOP A-B [${loopStartMeasure! + 1}-${loopEndMeasure! + 1}]';
      final badgeTextPainter = RealSheetMusicPainter.getCachedGlyphTextPainter(
        badgeText,
        'monospace',
        10.5,
        palette.primaryAccent,
        FontWeight.w800,
      );

      final badgeWidth = badgeTextPainter.width + 14.0;
      final badgeHeight = badgeTextPainter.height + 6.0;
      final badgeRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width - rightMargin - badgeWidth - 4.0,
          6.0,
          badgeWidth,
          badgeHeight,
        ),
        const Radius.circular(6.0),
      );

      final badgeBgPaint = Paint()
        ..color = palette.primaryAccent.withValues(alpha: 0.16)
        ..style = PaintingStyle.fill;
      final badgeBorderPaint = Paint()
        ..color = palette.primaryAccent.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;

      canvas.drawRRect(badgeRect, badgeBgPaint);
      canvas.drawRRect(badgeRect, badgeBorderPaint);
      badgeTextPainter.paint(
        canvas,
        Offset(badgeRect.left + 7.0, badgeRect.top + 3.0),
      );
    }
  }
}
