part of 'real_sheet_music_painter.dart';

/// Registro geometrico determinista de una nota o silencio grabado en el canvas.
class EngravedNoteLayout {
  final int noteIndex;
  final HierarchicalNote note;
  final Offset center;
  final double noteheadDx;
  final double crossVoiceDx;
  final String noteheadGlyphName;
  final EngravingRhythmicFigure figure;
  final int stepFromLine1;
  final String? displayedAccidental;
  final Offset? accidentalCenter;
  final List<Offset> dotCenters;
  final bool stemIsUp;
  final bool isTieReceiver;

  const EngravedNoteLayout({
    required this.noteIndex,
    required this.note,
    required this.center,
    required this.noteheadDx,
    required this.crossVoiceDx,
    required this.noteheadGlyphName,
    required this.figure,
    required this.stepFromLine1,
    required this.displayedAccidental,
    required this.accidentalCenter,
    required this.dotCenters,
    required this.stemIsUp,
    required this.isTieReceiver,
  });
}

/// Geometria exacta de una plica (individual, unificada de acorde o ligada a barra).
class EngravedStemLayout {
  final int staff;
  final int voice;
  final int startTick;
  final List<int> noteIndices;
  final bool isUp;
  final double stemX;
  final double startY;
  final double endY;
  final int flagCount;
  final bool isBeamed;

  const EngravedStemLayout({
    required this.staff,
    required this.voice,
    required this.startTick,
    required this.noteIndices,
    required this.isUp,
    required this.stemX,
    required this.startY,
    required this.endY,
    required this.flagCount,
    required this.isBeamed,
  });
}

/// Segmento de barra primaria, secundaria o fraccionada parcial.
class EngravedBeamSegmentLayout {
  final int level;
  final Offset start;
  final Offset end;
  final bool isFractionalHook;

  const EngravedBeamSegmentLayout({
    required this.level,
    required this.start,
    required this.end,
    this.isFractionalHook = false,
  });
}

/// Grupo de barras (`beaming`) con ecuacion de recta exacta para verificacion geometrica.
class EngravedBeamGroupLayout {
  final int staff;
  final int voice;
  final bool stemIsUp;
  final List<EngravedStemLayout> stems;
  final List<EngravedBeamSegmentLayout> segments;
  final Offset primaryStart;
  final Offset primaryEnd;
  final double slope;

  const EngravedBeamGroupLayout({
    required this.staff,
    required this.voice,
    required this.stemIsUp,
    required this.stems,
    required this.segments,
    required this.primaryStart,
    required this.primaryEnd,
    required this.slope,
  });

  /// Evalua la coordenada Y exacta de la barra primaria para una coordenada horizontal [x].
  double beamYAtX(double x) =>
      primaryStart.dy + (slope * (x - primaryStart.dx));
}

/// Geometria de una ligadura de prolongacion (`tie`) intra-compas o inter-compas.
class EngravedTieLayout {
  final int sourceNoteIndex;
  final int? targetNoteIndex;
  final int staff;
  final int voice;
  final Offset start;
  final Offset control;
  final Offset end;
  final bool isCrossMeasureOutgoing;
  final bool isCrossMeasureIncoming;

  const EngravedTieLayout({
    required this.sourceNoteIndex,
    required this.targetNoteIndex,
    required this.staff,
    required this.voice,
    required this.start,
    required this.control,
    required this.end,
    required this.isCrossMeasureOutgoing,
    required this.isCrossMeasureIncoming,
  });
}

/// Resultado completo y determinista del motor de grabado para un compas y tamano dados.
class EngravedMeasureLayout {
  final double staffSpacing;
  final double leftMargin;
  final double barX;
  final List<EngravedNoteLayout> notes;
  final List<EngravedStemLayout> stems;
  final List<EngravedBeamGroupLayout> beamGroups;
  final List<EngravedTieLayout> ties;

  const EngravedMeasureLayout({
    required this.staffSpacing,
    required this.leftMargin,
    required this.barX,
    required this.notes,
    required this.stems,
    required this.beamGroups,
    required this.ties,
  });

  static const EngravedMeasureLayout empty = EngravedMeasureLayout(
    staffSpacing: 0.0,
    leftMargin: 0.0,
    barX: 0.0,
    notes: [],
    stems: [],
    beamGroups: [],
    ties: [],
  );
}

/// Registro de ejecución de una nota o silencio por el usuario para coloreado histórico.
class PlayedRecord {
  final String noteName;
  final double cents;
  final bool isCorrect;
  final bool isRest;
  final int? timingDeltaMs;
  final DateTime? timingObservedAt;

  const PlayedRecord(
    this.noteName,
    this.cents,
    this.isCorrect, {
    this.isRest = false,
    this.timingDeltaMs,
    this.timingObservedAt,
  });
}

/// Motor gráfico vectorial para el renderizado del pentagrama musical clásico,
/// figuras, silencios, armaduras, claves (Sol y Fa), playhead dinámico y retroalimentación de afinación en vivo
/// utilizando la especificación canónica tipográfica SMuFL (Standard Music Font Layout).
