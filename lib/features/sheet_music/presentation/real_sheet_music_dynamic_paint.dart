part of 'real_sheet_music_painter.dart';

void _paintDynamicOverlay({
  required Canvas canvas,
  required Size size,
  required int currentSubTick,
  double? playheadTick,
  int ticksPerQuarter = legacyTicksPerQuarter,
  required List<HierarchicalNote> notes,
  required Map<int, Object?> history,
  required String liveNote,
  required double liveCents,
  required bool isCountingIn,
  required int countInBeat,
  required TimeSignature timeSignature,
  required int measureIndex,
  required int totalMeasures,
  required TunnerThemePalette palette,
  required InstrumentClef clef,
  required int? selectedNoteIndex,
  required int keySignatureFifths,
  required bool enableSemanticNoteColoring,
  required bool enableLivePitchTrail,
  required int? loopStartMeasure,
  required int? loopEndMeasure,
  required int? ghostHoverTick,
  required String? ghostHoverNoteName,
  required int ghostHoverDurationTicks,
  required bool ghostHoverIsRest,
  required SmuflGlyphPathEngine smuflEngine,
}) {
  if (!size.width.isFinite ||
      !size.height.isFinite ||
      size.width <= 0 ||
      size.height <= 0) {
    return;
  }

  final double leftMargin = (keySignatureFifths.abs().clamp(0, 7) == 0
      ? 75.0
      : 75.0 + (keySignatureFifths.abs().clamp(0, 7) * 7.5));
  final double rightMargin = 20.0;
  final double playAreaWidth = math.max(
    1.0,
    size.width - leftMargin - rightMargin,
  );
  final int totalMeasureTicks = math.max(
    1,
    timeSignature.totalTicksForPpq(ticksPerQuarter),
  );
  final double stepWidth = playAreaWidth / totalMeasureTicks;
  final double staffSpacing = math.min(size.height / 14.0, 16.0);
  final double centerY = size.height / 2;
  double baseLine1Y = centerY + (staffSpacing * 2);
  double topStaffY = baseLine1Y - (4 * staffSpacing);
  double centerLine3Y = baseLine1Y - (2 * staffSpacing);

  if (isCountingIn) {
    final textPainter = RealSheetMusicPainter.getCachedGlyphTextPainter(
      "$countInBeat",
      'sans-serif',
      120,
      palette.secondaryAccent,
      FontWeight.w900,
    );
    textPainter.paint(
      canvas,
      Offset(
        (size.width - textPainter.width) / 2,
        (size.height - textPainter.height) / 2,
      ),
    );
    return;
  }

  if (ghostHoverTick != null &&
      (ghostHoverIsRest ||
          (ghostHoverNoteName != null && ghostHoverNoteName.isNotEmpty))) {
    final int clampedGhostTick = ghostHoverTick.clamp(
      0,
      math.max(0, totalMeasureTicks - 1),
    );
    final double ghostStartX = leftMargin + (clampedGhostTick * stepWidth);
    final double ghostCenterX = ghostStartX + (stepWidth / 2);
    final Color ghostColor = palette.primaryAccent.withValues(alpha: 0.38);
    final ghostFigure = EngravingRhythmicFigure.fromDurationTicks(
      ghostHoverDurationTicks,
      ticksPerQuarter: ticksPerQuarter,
    );

    double ghostPillTargetY = centerLine3Y;

    if (ghostHoverIsRest) {
      smuflEngine.drawRest(
        canvas,
        centerLine3: Offset(ghostCenterX, centerLine3Y),
        staffSpace: staffSpacing,
        durationTicks: ghostHoverDurationTicks,
        durationBase: ghostFigure.base,
        color: ghostColor,
      );
    } else {
      final String ghostNote = ghostHoverNoteName!;
      final int step = RealSheetMusicPainter.computeNoteStepForClef(
        ghostNote,
        clef,
      );
      final double noteY = baseLine1Y - (step * (staffSpacing / 2));
      ghostPillTargetY = noteY;

      final bool isWhole = ghostFigure.isWhole;
      final bool isHalf = ghostFigure.isHalf;
      final bool hasStem = ghostFigure.hasStem;
      final bool stemGoesDown = step >= 4;

      final parsedGhost = MeasureAccidentalResolver.tryParsePitch(ghostNote);
      final String? ghostAccidental =
          (parsedGhost != null && parsedGhost.alter != 0)
          ? MeasureAccidentalResolver.alterToAccidentalSymbol(parsedGhost.alter)
          : (RegExp(
                  r'^([A-Ga-g]|Do|Re|Mi|Fa|Sol|La|Si)(n|\u266e)',
                  caseSensitive: false,
                ).hasMatch(ghostNote.trim())
                ? 'n'
                : null);

      final double accidentalOffsetX = stemGoesDown
          ? (staffSpacing * 1.35)
          : (staffSpacing * 1.15);

      if (ghostAccidental != null) {
        smuflEngine.drawAccidental(
          canvas,
          center: Offset(ghostCenterX - accidentalOffsetX, noteY),
          staffSpace: staffSpacing,
          accidental: ghostAccidental,
          color: ghostColor,
        );
      }

      final ghostNoteheadName = ghostFigure.noteheadGlyphName;
      smuflEngine.drawNotehead(
        canvas,
        center: Offset(ghostCenterX, noteY),
        staffSpace: staffSpacing,
        color: ghostColor,
        isWhole: isWhole,
        isHalf: isHalf,
      );

      if (hasStem) {
        smuflEngine.drawStem(
          canvas,
          noteCenter: Offset(ghostCenterX, noteY),
          staffSpace: staffSpacing,
          isUp: !stemGoesDown,
          color: ghostColor,
          noteheadGlyphName: ghostNoteheadName,
        );
      }

      smuflEngine.drawLedgerLines(
        canvas,
        noteCenter: Offset(ghostCenterX, noteY),
        staffSpace: staffSpacing,
        stepFromLine1: step,
        color: ghostColor,
        isWhole: isWhole,
      );
    }

    final int safeTpq = ticksPerQuarter > 0
        ? ticksPerQuarter
        : legacyTicksPerQuarter;
    final int displayStep =
        ((clampedGhostTick * legacyTicksPerQuarter) ~/ safeTpq) + 1;
    final String pillLabel =
        '${ghostHoverIsRest ? "Silencio" : ghostHoverNoteName} • T$displayStep';
    final pillTextPainter = RealSheetMusicPainter.getCachedGlyphTextPainter(
      pillLabel,
      'monospace',
      9.5,
      palette.primaryAccent,
      FontWeight.w700,
    );

    final double pillW = pillTextPainter.width + 10.0;
    final double pillH = pillTextPainter.height + 4.0;
    final double pillX = (ghostCenterX - (pillW / 2.0)).clamp(
      4.0,
      math.max(4.0, size.width - pillW - 4.0),
    );
    final double pillY = (ghostPillTargetY - staffSpacing * 1.8 - pillH).clamp(
      4.0,
      math.max(4.0, size.height - pillH - 4.0),
    );
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pillX, pillY, pillW, pillH),
      const Radius.circular(5.0),
    );

    final pillBgPaint = Paint()
      ..color = palette.primaryAccent.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;
    final pillBorderPaint = Paint()
      ..color = palette.primaryAccent.withValues(alpha: 0.38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawRRect(pillRect, pillBgPaint);
    canvas.drawRRect(pillRect, pillBorderPaint);
    pillTextPainter.paint(canvas, Offset(pillX + 5.0, pillY + 2.0));
  }

  if (currentSubTick >= 0) {
    final cursorPaint = Paint()
      ..color = palette.playheadColor.withValues(alpha: 0.2);
    canvas.drawRect(
      Rect.fromLTWH(
        leftMargin + ((playheadTick ?? currentSubTick.toDouble()) * stepWidth),
        0,
        stepWidth,
        size.height,
      ),
      cursorPaint,
    );

    final playheadLinePaint = Paint()
      ..color = palette.playheadColor
      ..strokeWidth = 2.0;
    canvas.drawLine(
      Offset(
        leftMargin + ((playheadTick ?? currentSubTick.toDouble()) * stepWidth),
        0,
      ),
      Offset(
        leftMargin + ((playheadTick ?? currentSubTick.toDouble()) * stepWidth),
        size.height,
      ),
      playheadLinePaint,
    );
  }

  final List<Offset> pitchTrailPoints = [];
  final sortedHistoryKeys = history.keys.toList()..sort();

  for (final tick in sortedHistoryKeys) {
    final entry = history[tick];
    final bool isCorrect =
        RealSheetMusicPainter._extractHistoryEvaluation(entry) ?? false;
    double startX = leftMargin + (tick * stepWidth);
    Color feedbackColor = isCorrect
        ? palette.correctPitchColor.withValues(alpha: 0.45)
        : palette.errorPitchColor.withValues(alpha: 0.45);

    final histPaint = Paint()..color = feedbackColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          startX + 2,
          topStaffY,
          stepWidth - 4,
          baseLine1Y - topStaffY,
        ),
        const Radius.circular(4),
      ),
      histPaint,
    );

    double trailY = centerLine3Y;

    if (entry is PlayedRecord &&
        !entry.isRest &&
        entry.noteName.isNotEmpty &&
        entry.noteName != '--') {
      final step = RealSheetMusicPainter.computeNoteStepForClef(
        entry.noteName,
        clef,
      );
      final centsOffset =
          (entry.cents.clamp(-50.0, 50.0) / 100.0) * (staffSpacing / 2.0);
      trailY = baseLine1Y - (step * (staffSpacing / 2.0)) - centsOffset;
    } else {
      HierarchicalNote? matchingNote;
      for (final n in notes) {
        if (!n.isRest && tick >= n.startTick && tick < n.endTick) {
          matchingNote = n;
          break;
        }
      }
      if (matchingNote != null) {
        final step = RealSheetMusicPainter.computeNoteStepForClef(
          matchingNote.noteName,
          clef,
        );
        trailY =
            baseLine1Y -
            (step * (staffSpacing / 2.0)) +
            (isCorrect ? 0.0 : (staffSpacing * 0.35));
      } else {
        trailY = isCorrect
            ? (centerLine3Y - staffSpacing * 0.5)
            : (centerLine3Y + staffSpacing * 0.5);
      }
    }
    pitchTrailPoints.add(Offset(startX + (stepWidth / 2.0), trailY));
  }

  if (enableLivePitchTrail && pitchTrailPoints.isNotEmpty) {
    final trailPath = Path()
      ..moveTo(pitchTrailPoints.first.dx, pitchTrailPoints.first.dy);
    for (int i = 1; i < pitchTrailPoints.length; i++) {
      trailPath.lineTo(pitchTrailPoints[i].dx, pitchTrailPoints[i].dy);
    }
    if (pitchTrailPoints.length == 1) {
      trailPath.lineTo(
        pitchTrailPoints.first.dx + (stepWidth * 0.4),
        pitchTrailPoints.first.dy,
      );
    }
    final trailPaint = Paint()
      ..color = palette.primaryAccent.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(trailPath, trailPaint);
  }

  if (currentSubTick >= 0 && liveNote != "--" && liveNote.isNotEmpty) {
    double currentPlayheadX =
        leftMargin +
        ((playheadTick ?? currentSubTick.toDouble()) * stepWidth) +
        (stepWidth / 2);
    int liveStep = RealSheetMusicPainter.computeNoteStepForClef(liveNote, clef);
    double liveY = baseLine1Y - (liveStep * (staffSpacing / 2));

    Color liveColor = liveCents.abs() <= 10.0
        ? palette.correctPitchColor
        : palette.errorPitchColor;

    final liveCirclePaint = Paint()
      ..color = liveColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(currentPlayheadX, liveY), 7.0, liveCirclePaint);

    final livePulsePaint = Paint()
      ..color = liveColor.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawCircle(Offset(currentPlayheadX, liveY), 12.0, livePulsePaint);
  }
  // La etiqueta se limita al último ataque y desaparece después de 900 ms.
  PlayedRecord? latestTiming;
  for (final entry in history.values) {
    if (entry is PlayedRecord &&
        entry.timingObservedAt != null &&
        (latestTiming?.timingObservedAt == null ||
            entry.timingObservedAt!.isAfter(latestTiming!.timingObservedAt!))) {
      latestTiming = entry;
    }
  }
  final delta = latestTiming?.timingDeltaMs;
  final observed = latestTiming?.timingObservedAt;
  if (currentSubTick >= 0 &&
      delta != null &&
      delta.abs() > RhythmTimingFeedback.toleranceMs &&
      observed != null &&
      DateTime.now().difference(observed).inMilliseconds < 900 &&
      size.width >= 160) {
    final label = delta < 0 ? 'Antes ${delta.abs()} ms' : 'Después +$delta ms';
    final text = RealSheetMusicPainter.getCachedGlyphTextPainter(
      label,
      'sans-serif',
      12,
      palette.textColor,
      FontWeight.w600,
    );
    final rect = Rect.fromLTWH(
      size.width - text.width - 20,
      6,
      text.width + 12,
      text.height + 8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      Paint()..color = palette.primaryAccent.withValues(alpha: 0.22),
    );
    text.paint(canvas, Offset(rect.left + 6, rect.top + 4));
  }
}
