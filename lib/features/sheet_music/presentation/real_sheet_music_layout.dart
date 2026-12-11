part of 'real_sheet_music_painter.dart';

extension _ScoreEngravingLayout on RealSheetMusicPainter {
  List<EngravingNoteInput> _buildEngravingInputs(
    List<HierarchicalNote> source,
  ) {
    return [
      for (int i = 0; i < source.length; i++)
        () {
          final n = source[i];
          final parsed = n.isRest
              ? null
              : MeasureAccidentalResolver.tryParsePitch(n.noteName);
          final effectiveStaff =
              clef == InstrumentClef.grandStaff && parsed != null
              ? (parsed.diatonicStep >= 28 ? 0 : 1)
              : n.staff;
          return EngravingNoteInput(
            index: i,
            startTick: n.startTick,
            durationTicks: n.durationTicks,
            noteName: n.noteName,
            isRest: n.isRest,
            isTied: n.isTied,
            voice: n.voice,
            staff: effectiveStaff,
            parsedPitch: parsed,
            stepFromLine1: n.isRest ? 0 : getNoteStep(n.noteName),
            figure: EngravingRhythmicFigure.fromDurationTicks(
              n.durationTicks,
              ticksPerQuarter: ticksPerQuarter,
            ),
          );
        }(),
    ];
  }

  /// Calcula de forma determinista toda la geometria de grabado del compas para [size].
  EngravedMeasureLayout _computeEngravingLayout(Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return EngravedMeasureLayout.empty;
    }

    final double staffSpacing = _computeStaffSpacing(size);
    if (!staffSpacing.isFinite || staffSpacing <= 0) {
      return EngravedMeasureLayout.empty;
    }

    final engraving = _smuflEngine.engravingDefaults;
    final metadata = _smuflEngine.resolvedMetadata;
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
    final double barX = size.width - rightMargin;
    final double centerY = size.height / 2.0;
    final double grandSystemHeight = 11.5 * staffSpacing;
    final double grandTrebleLine1Y =
        ((size.height - grandSystemHeight) / 2.0) + (4.0 * staffSpacing);
    final double grandBassLine1Y = grandTrebleLine1Y + (7.5 * staffSpacing);
    final double baseLine1Y = clef == InstrumentClef.grandStaff
        ? grandTrebleLine1Y
        : centerY + (staffSpacing * 2.0);
    final double centerLine3Y = baseLine1Y - (2.0 * staffSpacing);

    if (notes.isEmpty) {
      return EngravedMeasureLayout(
        staffSpacing: staffSpacing,
        leftMargin: leftMargin,
        barX: barX,
        notes: const [],
        stems: const [],
        beamGroups: const [],
        ties: const [],
      );
    }

    final currentInputs = _buildEngravingInputs(notes);
    final prevInputs = previousMeasureNotes.isEmpty
        ? const <EngravingNoteInput>[]
        : _buildEngravingInputs(previousMeasureNotes);
    final nextInputs = nextMeasureNotes.isEmpty
        ? const <EngravingNoteInput>[]
        : _buildEngravingInputs(nextMeasureNotes);

    final double defaultHeadWidth =
        metadata.bboxFor('noteheadBlack')?.width ?? 1.18;
    final double stemThicknessSpaces = engraving.stemThickness;

    final chordColumns = EngravingRulesPlanner.planChordColumns(
      items: currentInputs,
      noteheadWidthSpaces: defaultHeadWidth,
      stemThicknessSpaces: stemThicknessSpaces,
    );

    final beamPlans = EngravingRulesPlanner.planBeamGroups(
      columns: chordColumns,
      timeSignature: timeSignature.toTheory(),
      ticksPerQuarter: ticksPerQuarter,
    );

    final Map<int, bool> stemUpByNoteIndex = {};
    final Map<int, double> noteheadDxByNoteIndex = {};
    final Map<int, double> crossVoiceDxByNoteIndex = {};
    final Map<int, EngravingChordColumn> columnByNoteIndex = {};

    for (final col in chordColumns) {
      for (final idx in col.noteIndices) {
        stemUpByNoteIndex[idx] = col.stemIsUp;
        noteheadDxByNoteIndex[idx] =
            (col.noteheadDxSpaces[idx] ?? 0.0) * staffSpacing;
        crossVoiceDxByNoteIndex[idx] = col.crossVoiceDxSpaces * staffSpacing;
        columnByNoteIndex[idx] = col;
      }
    }

    final Set<int> beamedNoteIndices = {};
    for (final group in beamPlans) {
      for (final col in group.columns) {
        for (final idx in col.noteIndices) {
          stemUpByNoteIndex[idx] = group.stemIsUp;
          beamedNoteIndices.add(idx);
        }
      }
    }

    final tieResult = EngravingRulesPlanner.resolveTies(
      currentItems: currentInputs,
      stemUpByNoteIndex: stemUpByNoteIndex,
      previousItems: prevInputs,
      nextItems: nextInputs,
    );

    // Calcular alteraciones visibles con el algoritmo canonico por compas
    final accidentalInputs = <MeasureAccidentalInput>[
      for (final item in currentInputs)
        MeasureAccidentalInput(
          id: item.index,
          startTick: item.startTick,
          staff: item.staff,
          voice: item.voice,
          step: item.parsedPitch?.step.letter ?? 'C',
          alter: item.parsedPitch?.alter ?? 0,
          octave: item.parsedPitch?.octave ?? 4,
          isPitched: !item.isRest && item.parsedPitch != null,
          isTieReceiver: tieResult.tieReceiverNoteIndices.contains(item.index),
        ),
    ];

    final resolvedAccidentals =
        MeasureAccidentalResolver.resolveMeasureAccidentals(
          notes: accidentalInputs,
          keySignatureFifths: keySignatureFifths,
        );

    // Calcular centros de cabezas, silencios, puntillos y escalonado de alteraciones por columna
    final noteCenters = List<Offset>.filled(notes.length, Offset.zero);
    final dotCentersList = List<List<Offset>>.filled(notes.length, const []);
    final accidentalCenters = List<Offset?>.filled(notes.length, null);

    double noteBaseCenterX(int index) {
      final n = notes[index];
      final startX = leftMargin + (n.startTick * stepWidth);
      return startX + (stepWidth / 2.0);
    }

    for (final item in currentInputs) {
      final idx = item.index;
      final baseCenterX = noteBaseCenterX(idx);
      if (item.isRest) {
        final center = Offset(baseCenterX, centerLine3Y);
        noteCenters[idx] = center;
        if (item.figure.dots > 0) {
          final restWidth =
              metadata.bboxFor(item.figure.restGlyphName)?.width ?? 1.08;
          final dots = <Offset>[];
          final firstDotX =
              center.dx + ((restWidth / 2.0 + 0.35) * staffSpacing);
          for (int d = 0; d < item.figure.dots; d++) {
            dots.add(
              Offset(
                firstDotX + (d * 0.55 * staffSpacing),
                centerLine3Y - (staffSpacing * 0.5),
              ),
            );
          }
          dotCentersList[idx] = dots;
        }
      } else {
        final dx =
            (noteheadDxByNoteIndex[idx] ?? 0.0) +
            (crossVoiceDxByNoteIndex[idx] ?? 0.0);
        final double staffBaseLine1Y =
            clef == InstrumentClef.grandStaff && item.staff == 1
            ? grandBassLine1Y
            : baseLine1Y;
        final noteY =
            staffBaseLine1Y - (item.stepFromLine1 * (staffSpacing / 2.0));
        noteCenters[idx] = Offset(baseCenterX + dx, noteY);
      }
    }

    // Puntillos por columna (alineados a la derecha de la cabeza mas desplazada a la derecha)
    for (final col in chordColumns) {
      double maxRightEdge = double.negativeInfinity;
      for (final idx in col.noteIndices) {
        final item = currentInputs[idx];
        final w =
            metadata.bboxFor(item.figure.noteheadGlyphName)?.width ??
            defaultHeadWidth;
        final rightEdge = noteCenters[idx].dx + ((w / 2.0) * staffSpacing);
        if (rightEdge > maxRightEdge) maxRightEdge = rightEdge;
      }

      for (final idx in col.noteIndices) {
        final item = currentInputs[idx];
        if (item.figure.dots <= 0) continue;
        final noteY = noteCenters[idx].dy;
        final dotY = (item.stepFromLine1 % 2 == 0)
            ? noteY - (staffSpacing * 0.28)
            : noteY;
        final firstDotX = maxRightEdge + (0.35 * staffSpacing);
        dotCentersList[idx] = [
          for (int d = 0; d < item.figure.dots; d++)
            Offset(firstDotX + (d * 0.55 * staffSpacing), dotY),
        ];
      }

      // Escalonamiento de alteraciones multiples en el mismo acorde
      final accIndices =
          col.noteIndices
              .where((idx) => resolvedAccidentals[idx] != null)
              .toList()
            ..sort(
              (a, b) => currentInputs[b].stepFromLine1.compareTo(
                currentInputs[a].stepFromLine1,
              ),
            );

      if (accIndices.isNotEmpty) {
        double minLeftEdge = double.infinity;
        for (final idx in col.noteIndices) {
          final item = currentInputs[idx];
          final w =
              metadata.bboxFor(item.figure.noteheadGlyphName)?.width ??
              defaultHeadWidth;
          final leftEdge = noteCenters[idx].dx - ((w / 2.0) * staffSpacing);
          if (leftEdge < minLeftEdge) minLeftEdge = leftEdge;
        }
        final double baseAccX = minLeftEdge - (staffSpacing * 0.65);
        int columnSlot = 0;
        int? prevStep;
        for (final idx in accIndices) {
          final curStep = currentInputs[idx].stepFromLine1;
          if (prevStep != null && (prevStep - curStep).abs() < 4) {
            columnSlot++;
          } else {
            columnSlot = 0;
          }
          prevStep = curStep;
          accidentalCenters[idx] = Offset(
            baseAccX - (columnSlot * staffSpacing * 1.05),
            noteCenters[idx].dy,
          );
        }
      }
    }

    // Construccion de grupos de barras y calculo exacto de plicas
    final engravedBeamGroups = <EngravedBeamGroupLayout>[];
    final allStems = <EngravedStemLayout>[];

    for (final group in beamPlans) {
      final groupLayout = _buildBeamGroupLayout(
        group: group,
        currentInputs: currentInputs,
        noteCenters: noteCenters,
        baseLine1Y: baseLine1Y,
        staffSpacing: staffSpacing,
        engraving: engraving,
        noteBaseCenterX: noteBaseCenterX,
      );
      engravedBeamGroups.add(groupLayout);
      allStems.addAll(groupLayout.stems);
    }

    // Plicas individuales / acordes no agrupados bajo barra
    for (final col in chordColumns) {
      if (!col.figure.hasStem) continue;
      final isBeamed = col.noteIndices.any(beamedNoteIndices.contains);
      if (isBeamed) continue;

      final stemIsUp = col.stemIsUp;
      final baseCenterX =
          noteBaseCenterX(col.noteIndices.first) +
          (col.crossVoiceDxSpaces * staffSpacing);
      final glyphName = col.figure.noteheadGlyphName;
      final double stemX = _smuflEngine.computeStemX(
        Offset(baseCenterX, 0.0),
        staffSpacing,
        isUp: stemIsUp,
        noteheadGlyphName: glyphName,
      );

      final anchorNoteIdx = stemIsUp
          ? col.noteIndices.first
          : col.noteIndices.last;
      final tipAnchorNoteIdx = stemIsUp
          ? col.noteIndices.last
          : col.noteIndices.first;
      final double startY = _smuflEngine.computeStemStartY(
        Offset(baseCenterX, noteCenters[anchorNoteIdx].dy),
        staffSpacing,
        isUp: stemIsUp,
        noteheadGlyphName: glyphName,
      );

      final extraFlagSpaces = col.figure.flagCount >= 3
          ? (col.figure.flagCount - 2) * 0.5
          : 0.0;
      final stemLen =
          (SmuflGlyphPathEngine.defaultStemLengthSpaces + extraFlagSpaces) *
          staffSpacing;
      final double endY = stemIsUp
          ? (noteCenters[tipAnchorNoteIdx].dy - stemLen)
          : (noteCenters[tipAnchorNoteIdx].dy + stemLen);

      allStems.add(
        EngravedStemLayout(
          staff: col.staff,
          voice: col.voice,
          startTick: col.startTick,
          noteIndices: col.noteIndices,
          isUp: stemIsUp,
          stemX: stemX,
          startY: startY,
          endY: endY,
          flagCount: col.figure.flagCount,
          isBeamed: false,
        ),
      );
    }

    // Geometria de ligaduras
    final voicesPerStaff = <int, Set<int>>{};
    for (final item in currentInputs) {
      if (!item.isRest) {
        voicesPerStaff.putIfAbsent(item.staff, () => <int>{}).add(item.voice);
      }
    }

    final engravedTies = <EngravedTieLayout>[];
    for (final tie in tieResult.connections) {
      final isPolyphonicStaff = (voicesPerStaff[tie.staff]?.length ?? 1) > 1;
      final double curveDir;
      if (isPolyphonicStaff) {
        curveDir = tie.voice.isOdd ? -1.0 : 1.0;
      } else {
        curveDir = tie.stemIsUp ? 1.0 : -1.0;
      }

      if (tie.isCrossMeasureOutgoing) {
        final srcCenter = noteCenters[tie.sourceNoteIndex];
        final p1 = Offset(
          srcCenter.dx + (staffSpacing * 0.55),
          srcCenter.dy + (curveDir * staffSpacing * 0.25),
        );
        final endX = math.max(p1.dx + (staffSpacing * 0.8), barX - 2.0);
        final p2 = Offset(endX, p1.dy);
        final control = Offset(
          (p1.dx + p2.dx) / 2.0,
          p1.dy + (curveDir * staffSpacing * 0.65),
        );
        engravedTies.add(
          EngravedTieLayout(
            sourceNoteIndex: tie.sourceNoteIndex,
            targetNoteIndex: null,
            staff: tie.staff,
            voice: tie.voice,
            start: p1,
            control: control,
            end: p2,
            isCrossMeasureOutgoing: true,
            isCrossMeasureIncoming: false,
          ),
        );
      } else if (tie.isCrossMeasureIncoming && tie.targetNoteIndex != null) {
        final dstCenter = noteCenters[tie.targetNoteIndex!];
        final p2 = Offset(
          dstCenter.dx - (staffSpacing * 0.55),
          dstCenter.dy + (curveDir * staffSpacing * 0.25),
        );
        final startX = math.max(
          leftMargin - (staffSpacing * 0.8),
          p2.dx - (staffSpacing * 1.8),
        );
        final p1 = Offset(startX, p2.dy);
        final control = Offset(
          (p1.dx + p2.dx) / 2.0,
          p2.dy + (curveDir * staffSpacing * 0.65),
        );
        engravedTies.add(
          EngravedTieLayout(
            sourceNoteIndex: tie.sourceNoteIndex,
            targetNoteIndex: tie.targetNoteIndex,
            staff: tie.staff,
            voice: tie.voice,
            start: p1,
            control: control,
            end: p2,
            isCrossMeasureOutgoing: false,
            isCrossMeasureIncoming: true,
          ),
        );
      } else if (tie.targetNoteIndex != null) {
        final srcCenter = noteCenters[tie.sourceNoteIndex];
        final dstCenter = noteCenters[tie.targetNoteIndex!];
        final p1 = Offset(
          srcCenter.dx + (staffSpacing * 0.55),
          srcCenter.dy + (curveDir * staffSpacing * 0.25),
        );
        final p2 = Offset(
          dstCenter.dx - (staffSpacing * 0.55),
          dstCenter.dy + (curveDir * staffSpacing * 0.25),
        );
        final span = math.max(staffSpacing, p2.dx - p1.dx);
        final arch = math.min(
          staffSpacing * 1.15,
          math.max(staffSpacing * 0.55, span * 0.18),
        );
        final control = Offset(
          (p1.dx + p2.dx) / 2.0,
          ((p1.dy + p2.dy) / 2.0) + (curveDir * arch),
        );
        engravedTies.add(
          EngravedTieLayout(
            sourceNoteIndex: tie.sourceNoteIndex,
            targetNoteIndex: tie.targetNoteIndex,
            staff: tie.staff,
            voice: tie.voice,
            start: p1,
            control: control,
            end: p2,
            isCrossMeasureOutgoing: false,
            isCrossMeasureIncoming: false,
          ),
        );
      }
    }

    final engravedNotes = <EngravedNoteLayout>[
      for (final item in currentInputs)
        EngravedNoteLayout(
          noteIndex: item.index,
          note: notes[item.index],
          center: noteCenters[item.index],
          noteheadDx: noteheadDxByNoteIndex[item.index] ?? 0.0,
          crossVoiceDx: crossVoiceDxByNoteIndex[item.index] ?? 0.0,
          noteheadGlyphName: item.figure.noteheadGlyphName,
          figure: item.figure,
          stepFromLine1: item.stepFromLine1,
          displayedAccidental: resolvedAccidentals[item.index],
          accidentalCenter: accidentalCenters[item.index],
          dotCenters: dotCentersList[item.index],
          stemIsUp: stemUpByNoteIndex[item.index] ?? true,
          isTieReceiver: tieResult.tieReceiverNoteIndices.contains(item.index),
        ),
    ];

    return EngravedMeasureLayout(
      staffSpacing: staffSpacing,
      leftMargin: leftMargin,
      barX: barX,
      notes: engravedNotes,
      stems: allStems,
      beamGroups: engravedBeamGroups,
      ties: engravedTies,
    );
  }
}
