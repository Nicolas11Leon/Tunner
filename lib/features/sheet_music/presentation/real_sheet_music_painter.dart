import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import '../../../core/notation/engraving_rules.dart';
import '../../../core/notation/measure_accidental_resolver.dart';
import '../../../core/notation/smufl_font_metadata.dart';
import '../../../core/theme/tunner_theme.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import '../../practice_evaluator/domain/rhythm_timing_feedback.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'smufl/bravura_font_loader.dart';
import 'smufl/smufl_glyph_path_engine.dart';

part 'real_sheet_music_layout_models.dart';
part 'real_sheet_music_layout.dart';
part 'real_sheet_music_beams.dart';
part 'real_sheet_music_static_paint.dart';
part 'real_sheet_music_dynamic_paint.dart';
part 'real_sheet_music_glyph_cache.dart';

/// Alias retrocompatible para la paleta cromática del pentagrama.
typedef SheetMusicColorPalette = TunnerThemePalette;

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

  static TextPainter getCachedGlyphTextPainter(
    String text,
    String fontFamily,
    double size,
    Color color,
    FontWeight weight,
  ) => _glyphCache.get(text, fontFamily, size, color, weight);

  static final _glyphCache = _GlyphPainterCache();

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
      InstrumentClef.percussion => 30,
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
      InstrumentClef.percussion => 30,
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
          ticksPerQuarter: ticksPerQuarter,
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

  static void paintDynamicOverlay({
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
    _paintDynamicOverlay(
      canvas: canvas,
      size: size,
      currentSubTick: currentSubTick,
      playheadTick: playheadTick,
      ticksPerQuarter: ticksPerQuarter,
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
      smuflEngine: smuflEngine,
    );
  }

  EngravedMeasureLayout computeEngravingLayout(Size size) =>
      _computeEngravingLayout(size);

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
  final int ticksPerQuarter;
  final double Function()? playhead;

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
    this.ticksPerQuarter = legacyTicksPerQuarter,
    this.playhead,
    super.repaint,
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
  }) : _smuflEngine = smuflEngine ?? const SmuflGlyphPathEngine(),
       super();

  @override
  void paint(Canvas canvas, Size size) {
    RealSheetMusicPainter.paintDynamicOverlay(
      canvas: canvas,
      size: size,
      currentSubTick: currentSubTick,
      playheadTick: playhead?.call(),
      ticksPerQuarter: ticksPerQuarter,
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
    return oldDelegate.ticksPerQuarter != ticksPerQuarter ||
        oldDelegate.timeSignature != timeSignature ||
        oldDelegate.measureIndex != measureIndex ||
        oldDelegate.totalMeasures != totalMeasures ||
        oldDelegate.keySignatureFifths != keySignatureFifths ||
        oldDelegate.enableSemanticNoteColoring != enableSemanticNoteColoring ||
        oldDelegate.enableLivePitchTrail != enableLivePitchTrail ||
        oldDelegate.loopStartMeasure != loopStartMeasure ||
        oldDelegate.loopEndMeasure != loopEndMeasure ||
        oldDelegate.ghostHoverDurationTicks != ghostHoverDurationTicks ||
        oldDelegate.ghostHoverIsRest != ghostHoverIsRest ||
        oldDelegate.currentSubTick != currentSubTick ||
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
