part of 'vector_omr_engine.dart';

extension VectorOmrEngineAnalysis on VectorOmrEngine {
  OmrAnalysisResult _analyzeStaves({
    required List<StaffSystem> staves,
    required List<OmrLine> lines,
    required List<OmrRect> rects,
    required List<OmrTextElement> texts,
    required List<OmrGlyphPrimitive> glyphs,
    required String title,
    required int bpm,
    required TimeSignature fallbackTimeSignature,
    OmrRecognitionOptions options = const OmrRecognitionOptions(),
    Map<int, theory.ClefType> clefOverrides = const {},
    Map<int, List<({double cx, double pitchY, OmrAccidentalKind kind})>>
        extraAccidentalHints =
        const {},
    Map<int, List<({double cx, double cy, int digit})>> extraDigitHints =
        const {},
  }) {
    final staffMeasures = <List<MeasureEntity>>[];
    final staffHeaders = <OmrStaffHeader>[];
    final evidenceScores = <double>[];
    final evidenceReasons = <String>[];
    final keyChanges = <theory.KeyChange>[];
    theory.ClefType activeClef = theory.ClefType.treble;
    int activeFifths = 0;
    TimeSignature activeTimeSignature = fallbackTimeSignature;

    for (int sIdx = 0; sIdx < staves.length; sIdx++) {
      final measures = <MeasureEntity>[];
      staffMeasures.add(measures);
      final staff = staves[sIdx];
      final aboveStaff = sIdx > 0 ? staves[sIdx - 1] : null;
      final belowStaff = sIdx + 1 < staves.length ? staves[sIdx + 1] : null;

      final consumedLineIndices = <int>{};
      final consumedRectIndices = <int>{};

      // 1. Detectar Clave
      final clefResult = const OmrVectorClefRecognizer().detectClefForStaff(
        staff: staff,
        lines: lines,
        rects: rects,
        texts: texts,
        glyphs: glyphs,
        overrideClef: clefOverrides[sIdx],
        consumedLineIndices: consumedLineIndices,
        consumedRectIndices: consumedRectIndices,
      );
      var evidence = 1;
      if (clefResult.clef == null) {
        evidenceReasons.add('Pentagrama ${sIdx + 1}: clave no confirmada.');
      } else {
        evidence++;
      }
      final detectedClef =
          clefResult.clef ?? (sIdx == 0 ? theory.ClefType.treble : activeClef);
      if (sIdx == 0 || clefResult.clef != null) {
        activeClef = detectedClef;
      }

      // 2. Detectar todos los accidentales vectoriales en la vecindad de este pentagrama
      final staffAccidentals = const OmrVectorHeaderRecognizer()
          .detectVectorAccidentalsForStaff(
            staff: staff,
            lines: lines,
            rects: rects,
            consumedLineIndices: consumedLineIndices,
            consumedRectIndices: consumedRectIndices,
          );

      // Combinar con hints raster si vienen de bitmap
      final bitmapAccHints = extraAccidentalHints[sIdx] ?? const [];

      // 3. Detectar Armadura de Clave a la derecha de la clave
      final keySigResult = const OmrVectorHeaderRecognizer()
          .detectKeySignatureForStaff(
            staff: staff,
            clef: activeClef,
            clefEndX: clefResult.clefEndX,
            vectorAccidentals: staffAccidentals,
            bitmapAccidentals: bitmapAccHints,
            consumedLineIndices: consumedLineIndices,
            consumedRectIndices: consumedRectIndices,
          );
      final detectedFifths = keySigResult.hasKeySig
          ? keySigResult.fifths
          : (sIdx == 0 ? 0 : activeFifths);
      if (sIdx == 0 || keySigResult.hasKeySig) {
        activeFifths = detectedFifths;
      }

      // 4. Detectar Compas (TimeSignature) a la derecha de la armadura
      final meterResult = const OmrVectorHeaderRecognizer()
          .detectTimeSignatureForStaff(
            staff: staff,
            searchStartX: keySigResult.keySigEndX,
            lines: lines,
            rects: rects,
            texts: texts,
            bitmapDigits: extraDigitHints[sIdx] ?? const [],
            consumedLineIndices: consumedLineIndices,
            consumedRectIndices: consumedRectIndices,
          );
      if (meterResult.timeSignature != null) {
        activeTimeSignature = meterResult.timeSignature!;
      }

      final headerEndX = math.max(
        clefResult.clefEndX,
        math.max(keySigResult.keySigEndX, meterResult.meterEndX),
      );

      staffHeaders.add(
        OmrStaffHeader(
          clef: activeClef,
          keySignatureFifths: activeFifths,
          timeSignature: activeTimeSignature,
          clefEndX: clefResult.clefEndX,
          keySigEndX: keySigResult.keySigEndX,
          headerEndX: headerEndX,
        ),
      );

      final repeatMarks = const OmrRepeatDetector().detect(staff, lines, rects);
      for (final mark in repeatMarks) {
        consumedRectIndices.addAll(mark.dotIndices);
      }

      // 5. Detectar barras de compas verticales despues de la cabecera
      final barlines = _detectBarlinesForStaff(
        lines,
        rects,
        staff,
        minBarX: math.max(staff.startX + 10.0, headerEndX + 2.0),
        consumedLineIndices: consumedLineIndices,
      );
      if (barlines.isNotEmpty) {
        evidence++;
      } else {
        evidenceReasons.add('Pentagrama ${sIdx + 1}: barras no detectadas.');
      }

      final barRanges = <({double startX, double endX})>[];
      var hasNotes = false;
      double currentX = math.max(staff.startX, headerEndX);

      for (final barline in barlines) {
        if (barline > currentX + 12.0) {
          barRanges.add((startX: currentX, endX: barline));
          currentX = barline;
        }
      }
      if (staff.endX > currentX + 12.0) {
        barRanges.add((startX: currentX, endX: staff.endX));
      }

      if (barRanges.isEmpty) {
        final usableStart = math.min(currentX, staff.endX - 40.0);
        final totalWidth = math.max(40.0, staff.endX - usableStart);
        final step = totalWidth / 4.0;
        for (int i = 0; i < 4; i++) {
          barRanges.add((
            startX: usableStart + i * step,
            endX: usableStart + (i + 1) * step,
          ));
        }
      }

      // 6. Extraer notas de cada compas usando clave, armadura y alteraciones incidentales
      for (final bar in barRanges) {
        final notesInBar = const OmrNoteReconstructor().findNotesInStaffRegion(
          rects: rects,
          lines: lines,
          staff: staff,
          aboveStaff: aboveStaff,
          belowStaff: belowStaff,
          barlineXs: barlines,
          startX: bar.startX,
          endX: bar.endX,
          maxTicks: activeTimeSignature.totalTicks,
          clef: activeClef,
          keySignatureFifths: activeFifths,
          accidentals: staffAccidentals,
          consumedLineIndices: consumedLineIndices,
          consumedRectIndices: consumedRectIndices,
          detectVoices: options.detectVoices,
          staffNumber: sIdx + 1,
        );

        if (notesInBar.any((note) => !note.isRest)) hasNotes = true;

        measures.add(
          MeasureEntity(
            index: measures.length,
            repeatStart: repeatMarks.any(
              (m) =>
                  m.forward &&
                  (m.x - bar.startX).abs() <= staff.staffSpace * 1.5,
            ),
            repeatEnd: repeatMarks.any(
              (m) =>
                  !m.forward &&
                  (m.x - bar.endX).abs() <= staff.staffSpace * 1.5,
            ),
            timeSignature: activeTimeSignature,
            keySignatureFifths: activeFifths,
            clef: activeClef,
            notes: notesInBar,
          ),
        );
      }
      if (hasNotes) {
        evidence++;
      } else {
        evidenceReasons.add(
          'Pentagrama ${sIdx + 1}: no se reconocieron notas.',
        );
      }
      evidenceScores.add(evidence / 4);
    }

    final groupedStaffs = options.groupStaves
        ? const OmrStaffDetector().groupByExplicitConnectors(staves, lines)
        : <List<int>>[
            for (var i = 0; i < staves.length; i++) [i],
          ];
    int maxStaffCount = 1;
    final measures = <MeasureEntity>[];
    for (final candidateGroup in groupedStaffs) {
      final measureCounts = candidateGroup
          .map((index) => staffMeasures[index].length)
          .toSet();
      final groups = candidateGroup.length > 1 && measureCounts.length > 1
          ? [
              for (final index in candidateGroup) [index],
            ]
          : [candidateGroup];
      for (final group in groups) {
        if (group.length > maxStaffCount) {
          maxStaffCount = group.length;
        }
        final groupMeasureCount = group
            .map((index) => staffMeasures[index].length)
            .reduce(math.min);
        for (
          var measureIndex = 0;
          measureIndex < groupMeasureCount;
          measureIndex++
        ) {
          final staffParts = [
            for (final staffIndex in group)
              staffMeasures[staffIndex][measureIndex],
          ];
          final primary = staffParts.first;
          final notes = <HierarchicalNote>[
            for (var localIdx = 0; localIdx < staffParts.length; localIdx++)
              for (final note in staffParts[localIdx].notes)
                note.copyWith(staff: localIdx + 1),
          ];
          final combined = MeasureEntity(
            index: measures.length,
            repeatStart: staffParts.any((part) => part.repeatStart),
            repeatEnd: staffParts.any((part) => part.repeatEnd),
            timeSignature: primary.timeSignature,
            keySignatureFifths: primary.keySignatureFifths,
            clef: primary.clef,
            staffClefs: {
              for (var localIdx = 0; localIdx < group.length; localIdx++)
                localIdx + 1: staffHeaders[group[localIdx]].clef,
            },
            notes: notes,
          );
          measures.add(combined);
          final tickStart =
              combined.index * combined.timeSignature.totalTicks960;
          if (keyChanges.isEmpty ||
              keyChanges.last.fifths != combined.keySignatureFifths) {
            keyChanges.add(
              theory.KeyChange(
                tick: tickStart,
                fifths: combined.keySignatureFifths,
              ),
            );
          }
        }
      }
    }

    final firstHeader = staffHeaders.isNotEmpty
        ? staffHeaders.first
        : OmrStaffHeader(
            clef: activeClef,
            keySignatureFifths: activeFifths,
            timeSignature: activeTimeSignature,
            clefEndX: 0.0,
            keySigEndX: 0.0,
            headerEndX: 0.0,
          );
    final confidence = OmrConfidenceAssessment(
      score: evidenceScores.isEmpty
          ? 0
          : evidenceScores.reduce((a, b) => a + b) / evidenceScores.length,
      reasons: evidenceReasons,
    );

    final score = HierarchicalScore(
      title: title,
      baseBpm: bpm,
      keyMap: theory.KeyMap.fromChanges(
        keyChanges,
        defaultFifths: firstHeader.keySignatureFifths,
      ),
      measures: measures.isNotEmpty
          ? measures
          : [
              MeasureEntity(
                index: 0,
                timeSignature: firstHeader.timeSignature,
                keySignatureFifths: firstHeader.keySignatureFifths,
                clef: firstHeader.clef,
                notes: [
                  HierarchicalNote.rest(
                    startTick: 0,
                    durationTicks: firstHeader.timeSignature.totalTicks,
                  ),
                ],
              ),
            ],
      staffCount: maxStaffCount,
    );

    return OmrAnalysisResult(
      score: score,
      staffHeaders: staffHeaders,
      detectedClef: firstHeader.clef,
      detectedKeySignatureFifths: firstHeader.keySignatureFifths,
      detectedTimeSignature: firstHeader.timeSignature,
      confidence: confidence,
    );
  }
}
