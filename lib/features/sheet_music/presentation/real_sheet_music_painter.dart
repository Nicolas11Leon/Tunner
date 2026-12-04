import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import '../../../core/notation/engraving_rules.dart';
import '../../../core/notation/measure_accidental_resolver.dart';
import '../../../core/notation/smufl_font_metadata.dart';
import '../../../core/theme/tunner_theme.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'smufl/bravura_font_loader.dart';
import 'smufl/smufl_glyph_path_engine.dart';

/// Alias retrocompatible para la paleta cromática del pentagrama.
typedef SheetMusicColorPalette = TunnerThemePalette;

class _GlyphCacheKey {
  final String text;
  final String fontFamily;
  final double fontSize;
  final int colorValue;
  final FontWeight fontWeight;

  const _GlyphCacheKey(
    this.text,
    this.fontFamily,
    this.fontSize,
    this.colorValue,
    this.fontWeight,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _GlyphCacheKey &&
          runtimeType == other.runtimeType &&
          text == other.text &&
          fontFamily == other.fontFamily &&
          fontSize == other.fontSize &&
          colorValue == other.colorValue &&
          fontWeight == other.fontWeight;

  @override
  int get hashCode =>
      Object.hash(text, fontFamily, fontSize, colorValue, fontWeight);
}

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

  const PlayedRecord(
    this.noteName,
    this.cents,
    this.isCorrect, {
    this.isRest = false,
  });
}

/// Motor gráfico vectorial para el renderizado del pentagrama musical clásico,
/// figuras, silencios, armaduras, claves (Sol y Fa), playhead dinámico y retroalimentación de afinación en vivo
/// utilizando la especificación canónica tipográfica SMuFL (Standard Music Font Layout).
class RealSheetMusicPainter extends CustomPainter {
  final int currentSubTick;
  final List<HierarchicalNote> notes;
  final Map<int, Object?> history;
  final String liveNote;
  final double liveCents;
  final bool isCountingIn;
  final int countInBeat;
  final TimeSignature timeSignature;
  final int measureIndex;
  final int totalMeasures;
  final TunnerThemePalette palette;
  final InstrumentClef clef;
  final int? selectedNoteIndex;
  final int keySignatureFifths;
  final bool enableSemanticNoteColoring;
  final bool enableLivePitchTrail;
  final int? loopStartMeasure;
  final int? loopEndMeasure;
  final int? ghostHoverTick;
  final String? ghostHoverNoteName;
  final int ghostHoverDurationTicks;
  final bool ghostHoverIsRest;
  final int ticksPerQuarter;
  final List<HierarchicalNote> previousMeasureNotes;
  final List<HierarchicalNote> nextMeasureNotes;

  bool get hasGhostHoverPreview =>
      ghostHoverTick != null &&
      (ghostHoverIsRest ||
          (ghostHoverNoteName != null && ghostHoverNoteName!.isNotEmpty));

  final SmuflGlyphPathEngine _smuflEngine;

  /// Flag para cuando [RealSheetMusicPainter] se monta en una capa estática dedicada
  /// con un [ScoreDynamicOverlayPainter] encima; omite el overlay dinámico y excluye
  /// campos dinámicos (`liveNote`, `liveCents`, `currentSubTick`, `ghostHover*`) de [shouldRepaint].
  final bool paintDynamicLayer;

  static ui.Picture? _sharedCachedStaticPicture;
  static Size? _sharedCachedPictureSize;
  static int _sharedLastStaticHash = 0;
  static int sharedStaticRecordingsCount = 0;

  int get staticRecordingsCount => sharedStaticRecordingsCount;

  static void resetStaticCacheForTesting() {
    _sharedCachedStaticPicture?.dispose();
    _sharedCachedStaticPicture = null;
    _sharedCachedPictureSize = null;
    _sharedLastStaticHash = 0;
    sharedStaticRecordingsCount = 0;
  }

  RealSheetMusicPainter({
    required this.currentSubTick,
    required this.notes,
    required this.history,
    required this.liveNote,
    required this.liveCents,
    required this.isCountingIn,
    required this.countInBeat,
    this.timeSignature = TimeSignature.commonTime44,
    this.measureIndex = 0,
    this.totalMeasures = 1,
    this.palette = TunnerThemePalette.obsidianStudio,
    this.clef = InstrumentClef.treble,
    this.selectedNoteIndex,
    this.keySignatureFifths = 0,
    this.enableSemanticNoteColoring = true,
    this.enableLivePitchTrail = true,
    this.loopStartMeasure,
    this.loopEndMeasure,
    this.ghostHoverTick,
    this.ghostHoverNoteName,
    this.ghostHoverDurationTicks = 4,
    this.ghostHoverIsRest = false,
    this.ticksPerQuarter = legacyTicksPerQuarter,
    this.previousMeasureNotes = const [],
    this.nextMeasureNotes = const [],
    this.paintDynamicLayer = true,
    SmuflGlyphPathEngine? smuflEngine,
  }) : _smuflEngine = smuflEngine ?? const SmuflGlyphPathEngine();

  static int _hashHistoryEvaluations(Map<int, Object?> history) {
    if (history.isEmpty) return 0;
    var h = history.length;
    for (final entry in history.entries) {
      h = Object.hash(h, entry.key, _extractHistoryEvaluation(entry.value));
    }
    return h;
  }

  int _computeStaticHash() {
    return Object.hash(
      Object.hashAll(notes),
      Object.hashAll(previousMeasureNotes),
      Object.hashAll(nextMeasureNotes),
      _hashHistoryEvaluations(history),
      timeSignature,
      ticksPerQuarter,
      measureIndex,
      totalMeasures,
      palette,
      clef,
      selectedNoteIndex,
      keySignatureFifths,
      enableSemanticNoteColoring,
      loopStartMeasure,
      loopEndMeasure,
      _smuflEngine.fontFamily,
      BravuraFontLoader.fontLoadEpoch,
      SmuflMetadataRegistry.isLoadedFromAsset,
    );
  }

  static final Map<_GlyphCacheKey, TextPainter> _glyphCache = {};

  static TextPainter getCachedGlyphTextPainter(
    String text,
    String fontFamily,
    double size,
    Color color,
    FontWeight weight,
  ) {
    final key = _GlyphCacheKey(
      text,
      fontFamily,
      size,
      color.toARGB32(),
      weight,
    );
    var painter = _glyphCache[key];
    if (painter == null) {
      painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: size,
            fontWeight: weight,
            fontFamily: fontFamily,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (_glyphCache.length > 256) {
        _glyphCache.remove(_glyphCache.keys.first);
      }
      _glyphCache[key] = painter;
    }
    return painter;
  }

  static bool? _extractHistoryEvaluation(Object? entry) {
    if (entry is bool) return entry;
    if (entry is PlayedRecord) return entry.isCorrect;
    return null;
  }

  /// Resuelve determinísticamente el color semántico de evaluación para una cabeza de nota SMuFL.
  static Color resolveNoteEvaluationColor({
    required bool isSelected,
    required bool isRest,
    required int noteIndex,
    required int totalNotes,
    required Map<int, Object?> history,
    required SheetMusicColorPalette palette,
    bool enableSemanticColoring = true,
    int? noteStartSubTick,
    int? noteEndSubTick,
    int totalMeasureTicks = 16,
  }) {
    if (isSelected) return palette.secondaryAccent;
    if (!enableSemanticColoring || isRest || history.isEmpty) {
      return palette.musicalSymbolsColor;
    }

    final safeTotalNotes = math.max(1, totalNotes);
    final startTick =
        noteStartSubTick ?? ((noteIndex * totalMeasureTicks) ~/ safeTotalNotes);
    final endTick =
        noteEndSubTick ??
        math.max(
          startTick + 1,
          (((noteIndex + 1) * totalMeasureTicks) ~/ safeTotalNotes),
        );

    bool hasHit = false;
    bool hasMiss = false;

    for (final entry in history.entries) {
      final tick = entry.key;
      if ((tick >= startTick && tick < endTick) || tick == noteIndex) {
        final eval = _extractHistoryEvaluation(entry.value);
        if (eval == true) {
          hasHit = true;
        } else if (eval == false) {
          hasMiss = true;
        }
      }
    }

    if (hasHit && !hasMiss) return palette.correctPitchColor;
    if (hasMiss) return palette.errorPitchColor;
    return palette.musicalSymbolsColor;
  }

  /// Calcula el offset de semiespacio de la nota respecto a la linea 1 del pentagrama
  /// usando [SpelledPitch.diatonicStep] del nucleo canonico.
  static int computeNoteStepForClef(String note, InstrumentClef clef) {
    if (note.isEmpty || note == '--') return -100;
    final spelled = MeasureAccidentalResolver.tryParsePitch(note);
    final int absStep = spelled != null ? spelled.diatonicStep : (4 * 7);

    final refStep = switch (clef) {
      InstrumentClef.bass => 18,
      InstrumentClef.tenor => 22,
      InstrumentClef.alto => 24,
      InstrumentClef.treble => 30,
      InstrumentClef.treble8va => 37,
      InstrumentClef.grandStaff => absStep >= 28 ? 30 : 18,
    };
    return absStep - refStep;
  }

  int getNoteStep(String note) => computeNoteStepForClef(note, clef);

  static double computeStaffSpacing(
    Size size, {
    InstrumentClef clef = InstrumentClef.treble,
  }) {
    if (clef == InstrumentClef.grandStaff) {
      return (size.height / 24.0).clamp(5.0, 14.0);
    }
    return math.min(size.height / 14.0, 16.0);
  }

  double _computeStaffSpacing(Size size) =>
      computeStaffSpacing(size, clef: clef);

  double _computeLeftMargin() {
    final int keyCount = keySignatureFifths.abs().clamp(0, 7);
    return keyCount == 0 ? 75.0 : 75.0 + (keyCount * 7.5);
  }

  int resolveSubTickAtOffset(
    Offset localOffset,
    Size size, {
    int quantizeTicks = 1,
  }) => resolveTickAtOffset(localOffset, size, quantizeTicks: quantizeTicks);

  int resolveTickAtOffset(
    Offset localOffset,
    Size size, {
    int quantizeTicks = 1,
  }) {
    final double leftMargin = _computeLeftMargin();
    final double rightMargin = 20.0;
    final double playAreaWidth = math.max(
      1.0,
      size.width - leftMargin - rightMargin,
    );
    final int totalMeasureTicks = math.max(
      1,
      timeSignature.totalTicksForPpq(ticksPerQuarter),
    );
    final double relativeX = (localOffset.dx - leftMargin).clamp(
      0.0,
      playAreaWidth - 0.01,
    );
    final int rawTick = ((relativeX / playAreaWidth) * totalMeasureTicks)
        .floor();
    final int q = math.max(1, quantizeTicks);
    final int quantized = (rawTick ~/ q) * q;
    return quantized.clamp(0, totalMeasureTicks - 1);
  }

  String resolveNoteNameAtOffset(
    Offset localOffset,
    Size size, {
    String accidental = '',
  }) {
    final double staffSpacing = _computeStaffSpacing(size);
    if (staffSpacing <= 0) return 'Do4';
    final double staffCenterY = size.height / 2.0;
    final double line1Y = staffCenterY + (staffSpacing * 2.0);
    final int step = ((line1Y - localOffset.dy) / (staffSpacing / 2.0))
        .round()
        .clamp(-10, 18);

    final int refStep = switch (clef) {
      InstrumentClef.bass => 18,
      InstrumentClef.tenor => 22,
      InstrumentClef.alto => 24,
      InstrumentClef.treble => 30,
      InstrumentClef.treble8va => 37,
      InstrumentClef.grandStaff => 30,
    };

    final int absStep = (refStep + step).clamp(7, 55);
    final int octave = (absStep ~/ 7).clamp(0, 8);
    final String baseName = PitchStep.fromDiatonicIndex(absStep).solfegeName;
    return '$baseName$accidental$octave';
  }

  int? findNoteIndexAtOffset(Offset localOffset, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return null;
    }
    final double leftMargin = _computeLeftMargin();
    final double rightMargin = 20.0;
    final double playAreaWidth = size.width - leftMargin - rightMargin;
    if (playAreaWidth <= 0) return null;
    final int totalMeasureTicks = math.max(
      1,
      timeSignature.totalTicksForPpq(ticksPerQuarter),
    );
    final double stepWidth = playAreaWidth / totalMeasureTicks;

    final double staffCenterY = size.height / 2.0;
    final double staffSpacing = _computeStaffSpacing(size);
    final double grandSystemHeight = 11.5 * staffSpacing;
    final double grandTrebleLine1Y =
        ((size.height - grandSystemHeight) / 2.0) + (4.0 * staffSpacing);
    final double grandBassLine1Y = grandTrebleLine1Y + (7.5 * staffSpacing);
    final double line1Y = clef == InstrumentClef.grandStaff
        ? grandTrebleLine1Y
        : staffCenterY + (staffSpacing * 2.0);

    final matchingXIndices = <int>[];
    for (int i = 0; i < notes.length; i++) {
      final note = notes[i];
      final double startX = leftMargin + (note.startTick * stepWidth);
      final double endX = startX + (note.durationTicks * stepWidth);

      if (localOffset.dx >= startX - 4.0 && localOffset.dx <= endX + 4.0) {
        matchingXIndices.add(i);
      }
    }

    if (matchingXIndices.isEmpty) return null;
    if (matchingXIndices.length == 1) return matchingXIndices.first;

    int? closestIndex;
    double minDistance = double.infinity;

    for (final i in matchingXIndices) {
      final note = notes[i];
      double effectiveLine1Y = line1Y;
      if (clef == InstrumentClef.grandStaff && !note.isRest) {
        final spelled = MeasureAccidentalResolver.tryParsePitch(note.noteName);
        final absStep = spelled != null ? spelled.diatonicStep : 28;
        effectiveLine1Y = absStep >= 28 ? grandTrebleLine1Y : grandBassLine1Y;
      }
      final noteY = note.isRest
          ? staffCenterY
          : effectiveLine1Y -
                (getNoteStep(note.noteName) * (staffSpacing / 2.0));
      final dy = (localOffset.dy - noteY).abs();

      if (dy < minDistance) {
        minDistance = dy;
        closestIndex = i;
      }
    }
    return closestIndex;
  }

  void _drawUnicodeText(
    Canvas canvas,
    String text,
    double x,
    double y,
    double size,
    Color color, {
    FontWeight weight = FontWeight.w600,
  }) {
    final textPainter = getCachedGlyphTextPainter(
      text,
      'monospace',
      size,
      color,
      weight,
    );
    textPainter.paint(
      canvas,
      Offset(x - (textPainter.width / 2), y - (textPainter.height / 2)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      final staticHash = _computeStaticHash();
      if (_sharedCachedStaticPicture == null ||
          _sharedCachedPictureSize != size ||
          _sharedLastStaticHash != staticHash) {
        _sharedCachedStaticPicture?.dispose();
        final recorder = ui.PictureRecorder();
        final staticCanvas = Canvas(recorder);
        _paintStaticScore(staticCanvas, size);
        _sharedCachedStaticPicture = recorder.endRecording();
        _sharedCachedPictureSize = size;
        _sharedLastStaticHash = staticHash;
        sharedStaticRecordingsCount++;
      }

      canvas.drawPicture(_sharedCachedStaticPicture!);
      if (paintDynamicLayer) {
        paintDynamicOverlay(
          canvas: canvas,
          size: size,
          currentSubTick: currentSubTick,
          notes: notes,
          history: history,
          liveNote: liveNote,
          liveCents: liveCents,
          isCountingIn: isCountingIn,
          countInBeat: countInBeat,
          timeSignature: timeSignature,
          measureIndex: measureIndex,
          totalMeasures: totalMeasures,
          palette: palette,
          clef: clef,
          selectedNoteIndex: selectedNoteIndex,
          keySignatureFifths: keySignatureFifths,
          enableSemanticNoteColoring: enableSemanticNoteColoring,
          enableLivePitchTrail: enableLivePitchTrail,
          loopStartMeasure: loopStartMeasure,
          loopEndMeasure: loopEndMeasure,
          ghostHoverTick: ghostHoverTick,
          ghostHoverNoteName: ghostHoverNoteName,
          ghostHoverDurationTicks: ghostHoverDurationTicks,
          ghostHoverIsRest: ghostHoverIsRest,
          smuflEngine: _smuflEngine,
        );
      }
    } finally {
      canvas.restore();
    }
  }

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
  EngravedMeasureLayout computeEngravingLayout(Size size) {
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

  void _paintStaticScore(Canvas canvas, Size size) {
    final engraving = _smuflEngine.engravingDefaults;
    final double staffSpacing = _computeStaffSpacing(size);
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

      final noteColor = resolveNoteEvaluationColor(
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
      final badgeTextPainter = getCachedGlyphTextPainter(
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

  static void paintDynamicOverlay({
    required Canvas canvas,
    required Size size,
    required int currentSubTick,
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
    final int totalMeasureTicks = math.max(1, timeSignature.totalTicks);
    final double stepWidth = playAreaWidth / totalMeasureTicks;
    final double staffSpacing = math.min(size.height / 14.0, 16.0);
    final double centerY = size.height / 2;
    double baseLine1Y = centerY + (staffSpacing * 2);
    double topStaffY = baseLine1Y - (4 * staffSpacing);
    double centerLine3Y = baseLine1Y - (2 * staffSpacing);

    if (isCountingIn) {
      final textPainter = getCachedGlyphTextPainter(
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
        final int step = computeNoteStepForClef(ghostNote, clef);
        final double noteY = baseLine1Y - (step * (staffSpacing / 2));
        ghostPillTargetY = noteY;

        final bool isWhole = ghostFigure.isWhole;
        final bool isHalf = ghostFigure.isHalf;
        final bool hasStem = ghostFigure.hasStem;
        final bool stemGoesDown = step >= 4;

        final parsedGhost = MeasureAccidentalResolver.tryParsePitch(ghostNote);
        final String? ghostAccidental =
            (parsedGhost != null && parsedGhost.alter != 0)
            ? MeasureAccidentalResolver.alterToAccidentalSymbol(
                parsedGhost.alter,
              )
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

      final String pillLabel =
          '${ghostHoverIsRest ? "Silencio" : ghostHoverNoteName} • T${ghostHoverTick + 1}';
      final pillTextPainter = getCachedGlyphTextPainter(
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
      final double pillY = (ghostPillTargetY - staffSpacing * 1.8 - pillH)
          .clamp(4.0, math.max(4.0, size.height - pillH - 4.0));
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
          leftMargin + (currentSubTick * stepWidth),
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
        Offset(leftMargin + (currentSubTick * stepWidth), 0),
        Offset(leftMargin + (currentSubTick * stepWidth), size.height),
        playheadLinePaint,
      );
    }

    final List<Offset> pitchTrailPoints = [];
    final sortedHistoryKeys = history.keys.toList()..sort();

    for (final tick in sortedHistoryKeys) {
      final entry = history[tick];
      final bool isCorrect = _extractHistoryEvaluation(entry) ?? false;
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
        final step = computeNoteStepForClef(entry.noteName, clef);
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
          final step = computeNoteStepForClef(matchingNote.noteName, clef);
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
          leftMargin + (currentSubTick * stepWidth) + (stepWidth / 2);
      int liveStep = computeNoteStepForClef(liveNote, clef);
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
  }

  @override
  bool shouldRepaint(covariant RealSheetMusicPainter oldDelegate) {
    final staticChanged =
        oldDelegate._computeStaticHash() != _computeStaticHash() ||
        oldDelegate.paintDynamicLayer != paintDynamicLayer;
    if (!paintDynamicLayer) {
      return staticChanged;
    }
    return staticChanged ||
        oldDelegate.currentSubTick != currentSubTick ||
        oldDelegate.liveNote != liveNote ||
        oldDelegate.liveCents != liveCents ||
        oldDelegate.isCountingIn != isCountingIn ||
        oldDelegate.countInBeat != countInBeat ||
        oldDelegate.history != history ||
        oldDelegate.enableLivePitchTrail != enableLivePitchTrail ||
        oldDelegate.ghostHoverTick != ghostHoverTick ||
        oldDelegate.ghostHoverNoteName != ghostHoverNoteName ||
        oldDelegate.ghostHoverDurationTicks != ghostHoverDurationTicks ||
        oldDelegate.ghostHoverIsRest != ghostHoverIsRest;
  }
}

class ScoreDynamicOverlayPainter extends CustomPainter {
  final int currentSubTick;
  final List<HierarchicalNote> notes;
  final Map<int, Object?> history;
  final String liveNote;
  final double liveCents;
  final bool isCountingIn;
  final int countInBeat;
  final TimeSignature timeSignature;
  final int measureIndex;
  final int totalMeasures;
  final TunnerThemePalette palette;
  final InstrumentClef clef;
  final int? selectedNoteIndex;
  final int keySignatureFifths;
  final bool enableSemanticNoteColoring;
  final bool enableLivePitchTrail;
  final int? loopStartMeasure;
  final int? loopEndMeasure;
  final int? ghostHoverTick;
  final String? ghostHoverNoteName;
  final int ghostHoverDurationTicks;
  final bool ghostHoverIsRest;
  final SmuflGlyphPathEngine _smuflEngine;

  ScoreDynamicOverlayPainter({
    required this.currentSubTick,
    required this.notes,
    required this.history,
    required this.liveNote,
    required this.liveCents,
    required this.isCountingIn,
    required this.countInBeat,
    this.timeSignature = TimeSignature.commonTime44,
    this.measureIndex = 0,
    this.totalMeasures = 1,
    this.palette = TunnerThemePalette.obsidianStudio,
    this.clef = InstrumentClef.treble,
    this.selectedNoteIndex,
    this.keySignatureFifths = 0,
    this.enableSemanticNoteColoring = true,
    this.enableLivePitchTrail = true,
    this.loopStartMeasure,
    this.loopEndMeasure,
    this.ghostHoverTick,
    this.ghostHoverNoteName,
    this.ghostHoverDurationTicks = 4,
    this.ghostHoverIsRest = false,
    SmuflGlyphPathEngine? smuflEngine,
  }) : _smuflEngine = smuflEngine ?? const SmuflGlyphPathEngine();

  @override
  void paint(Canvas canvas, Size size) {
    RealSheetMusicPainter.paintDynamicOverlay(
      canvas: canvas,
      size: size,
      currentSubTick: currentSubTick,
      notes: notes,
      history: history,
      liveNote: liveNote,
      liveCents: liveCents,
      isCountingIn: isCountingIn,
      countInBeat: countInBeat,
      timeSignature: timeSignature,
      measureIndex: measureIndex,
      totalMeasures: totalMeasures,
      palette: palette,
      clef: clef,
      selectedNoteIndex: selectedNoteIndex,
      keySignatureFifths: keySignatureFifths,
      enableSemanticNoteColoring: enableSemanticNoteColoring,
      enableLivePitchTrail: enableLivePitchTrail,
      loopStartMeasure: loopStartMeasure,
      loopEndMeasure: loopEndMeasure,
      ghostHoverTick: ghostHoverTick,
      ghostHoverNoteName: ghostHoverNoteName,
      ghostHoverDurationTicks: ghostHoverDurationTicks,
      ghostHoverIsRest: ghostHoverIsRest,
      smuflEngine: _smuflEngine,
    );
  }

  @override
  bool shouldRepaint(covariant ScoreDynamicOverlayPainter oldDelegate) {
    return oldDelegate.currentSubTick != currentSubTick ||
        oldDelegate.liveNote != liveNote ||
        oldDelegate.liveCents != liveCents ||
        oldDelegate.isCountingIn != isCountingIn ||
        oldDelegate.countInBeat != countInBeat ||
        oldDelegate.ghostHoverTick != ghostHoverTick ||
        oldDelegate.ghostHoverNoteName != ghostHoverNoteName ||
        oldDelegate.history != history ||
        oldDelegate.notes != notes ||
        oldDelegate.palette != palette ||
        oldDelegate.clef != clef ||
        oldDelegate.selectedNoteIndex != selectedNoteIndex;
  }
}
