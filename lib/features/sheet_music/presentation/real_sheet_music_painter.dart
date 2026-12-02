import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/theme/tunner_theme.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import '../domain/score_tree.dart';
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

  bool get hasGhostHoverPreview =>
      ghostHoverTick != null &&
      (ghostHoverIsRest ||
          (ghostHoverNoteName != null && ghostHoverNoteName!.isNotEmpty));

  static final RegExp _digitsRegExp = RegExp(r'[-+]?\d+');
  static final RegExp _accidentalSuffixRegExp = RegExp(r'[#♭♯♮n]+$');
  static final RegExp _flatNoteRegExp = RegExp(
    r'^([A-Ga-g]|Do|Re|Mi|Fa|Sol|La|Si)b',
    caseSensitive: false,
  );
  static final RegExp _naturalNoteRegExp = RegExp(
    r'^([A-Ga-g]|Do|Re|Mi|Fa|Sol|La|Si)n',
    caseSensitive: false,
  );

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
      _hashHistoryEvaluations(history),
      timeSignature,
      measureIndex,
      totalMeasures,
      palette,
      clef,
      selectedNoteIndex,
      keySignatureFifths,
      enableSemanticNoteColoring,
      loopStartMeasure,
      loopEndMeasure,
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

  static int? _absStepOf(String note) {
    if (note.isEmpty || note == "--") return null;
    String raw = note
        .replaceAll(_digitsRegExp, '')
        .replaceAll(_accidentalSuffixRegExp, '')
        .toLowerCase();
    if (raw.length > 1 && raw.endsWith('b')) {
      raw = raw.substring(0, raw.length - 1);
    }
    int octave = 4;
    final octaveMatch = _digitsRegExp.firstMatch(note);
    if (octaveMatch != null) {
      octave = int.tryParse(octaveMatch.group(0)!) ?? 4;
    }

    int diatonic = 0;
    switch (raw) {
      case "do":
      case "c":
        diatonic = 0;
        break;
      case "re":
      case "d":
        diatonic = 1;
        break;
      case "mi":
      case "e":
        diatonic = 2;
        break;
      case "fa":
      case "f":
        diatonic = 3;
        break;
      case "sol":
      case "g":
        diatonic = 4;
        break;
      case "la":
      case "a":
        diatonic = 5;
        break;
      case "si":
      case "b":
        diatonic = 6;
        break;
      default:
        diatonic = 0;
    }
    return (octave * 7) + diatonic;
  }

  /// Calcula el offset de semiespacio de la nota respecto a la línea 1 del pentagrama.
  /// Línea 1 = 0, Línea 2 = 2, Línea 3 (centro) = 4, Línea 4 = 6, Línea 5 = 8.
  static int computeNoteStepForClef(String note, InstrumentClef clef) {
    final absStep = _absStepOf(note);
    if (absStep == null) return -100;

    final refStep = switch (clef) {
      InstrumentClef.bass => 18,
      InstrumentClef.alto => 24,
      InstrumentClef.treble => 30,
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
    final int totalMeasureTicks = math.max(1, timeSignature.totalTicks);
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
      InstrumentClef.alto => 24,
      InstrumentClef.treble => 30,
      InstrumentClef.grandStaff => 30,
    };

    final int absStep = (refStep + step).clamp(7, 55);
    final int octave = (absStep ~/ 7).clamp(0, 8);
    final int diatonic = absStep % 7;
    const solfegeNames = ['Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Si'];
    final String baseName = solfegeNames[diatonic];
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
    final int totalMeasureTicks = math.max(1, timeSignature.totalTicks);
    final double stepWidth = playAreaWidth / totalMeasureTicks;

    final double staffCenterY = size.height / 2.0;
    final double staffSpacing = _computeStaffSpacing(size);
    final double line1Y = staffCenterY + (staffSpacing * 2.0);
    final double grandSystemHeight = 11.5 * staffSpacing;
    final double grandTrebleLine1Y =
        ((size.height - grandSystemHeight) / 2.0) + (4.0 * staffSpacing);
    final double grandBassLine1Y = grandTrebleLine1Y + (7.5 * staffSpacing);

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
      double noteY;
      if (note.isRest) {
        noteY = clef == InstrumentClef.grandStaff
            ? grandTrebleLine1Y - (2.0 * staffSpacing)
            : staffCenterY;
      } else if (clef == InstrumentClef.grandStaff) {
        final absStep = _absStepOf(note.noteName) ?? 28;
        final isTreble = absStep >= 28;
        final refLine1Y = isTreble ? grandTrebleLine1Y : grandBassLine1Y;
        noteY = refLine1Y - (getNoteStep(note.noteName) * (staffSpacing / 2.0));
      } else {
        noteY = line1Y - (getNoteStep(note.noteName) * (staffSpacing / 2.0));
      }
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

<<<<<<< HEAD
  void _paintGrandStaffScore(Canvas canvas, Size size) {
    final double staffSpacing = _computeStaffSpacing(size);
    final double leftMargin = _computeLeftMargin() + 7.0;
    const double rightMargin = 20.0;
    final double playAreaWidth =
        math.max(40.0, size.width - leftMargin - rightMargin);
    final int totalMeasureTicks = math.max(1, timeSignature.totalTicks);
    final double stepWidth = playAreaWidth / totalMeasureTicks;

    final double systemHeight = 11.5 * staffSpacing;
    final double trebleTopY = (size.height - systemHeight) / 2.0;
    final double trebleLine1Y = trebleTopY + (4.0 * staffSpacing);
    final double bassTopY = trebleLine1Y + (3.5 * staffSpacing);
    final double bassLine1Y = bassTopY + (4.0 * staffSpacing);

    final linePaint = Paint()
      ..color = palette.staffLinesColor
      ..strokeWidth = (staffSpacing * 0.13).clamp(1.1, 2.0);
    const double staffStartX = 14.0;

    for (int i = 0; i < 5; i++) {
      canvas.drawLine(
        Offset(staffStartX, trebleLine1Y - (i * staffSpacing)),
        Offset(size.width, trebleLine1Y - (i * staffSpacing)),
        linePaint,
      );
      canvas.drawLine(
        Offset(staffStartX, bassLine1Y - (i * staffSpacing)),
        Offset(size.width, bassLine1Y - (i * staffSpacing)),
        linePaint,
      );
    }

    final systemBarPaint = Paint()
      ..color = palette.musicalSymbolsColor
      ..strokeWidth = math.max(1.5, staffSpacing * 0.16);
    canvas.drawLine(
      Offset(staffStartX, trebleTopY),
      Offset(staffStartX, bassLine1Y),
      systemBarPaint,
    );

    _smuflEngine.drawBrace(
      canvas,
      topLeft: Offset(staffStartX - 2.0, trebleTopY),
      totalHeight: bassLine1Y - trebleTopY,
      staffSpace: staffSpacing,
      color: palette.musicalSymbolsColor,
    );

    _smuflEngine.drawGClef(
      canvas,
      anchorLine2: Offset(staffStartX + 20.0, trebleLine1Y - staffSpacing),
      staffSpace: staffSpacing,
      color: palette.musicalSymbolsColor,
    );
    _smuflEngine.drawFClef(
      canvas,
      anchorLine4: Offset(staffStartX + 20.0, bassLine1Y - (3.0 * staffSpacing)),
      staffSpace: staffSpacing,
      color: palette.musicalSymbolsColor,
    );

    final double timeSigX =
        staffStartX + 46.0 + (keySignatureFifths.abs().clamp(0, 7) * 7.5);
    final double timeFontSize = (staffSpacing * 1.65).clamp(11.0, 22.0);
    for (final baseLine in [trebleLine1Y, bassLine1Y]) {
      final centerStaffY = baseLine - (2.0 * staffSpacing);
      _drawUnicodeText(
        canvas,
        "${timeSignature.numerator}",
        timeSigX,
        centerStaffY - (staffSpacing * 0.85),
        timeFontSize,
        palette.musicalSymbolsColor,
        weight: FontWeight.w800,
      );
      _drawUnicodeText(
        canvas,
        "${timeSignature.denominator}",
        timeSigX,
        centerStaffY + (staffSpacing * 0.85),
        timeFontSize,
        palette.musicalSymbolsColor,
        weight: FontWeight.w800,
      );
    }

    final double barX = size.width - rightMargin;
    final barPaint = Paint()..color = palette.staffLinesColor;
    if (measureIndex == totalMeasures - 1) {
      barPaint.strokeWidth = 2.0;
      canvas.drawLine(
        Offset(barX - 6.0, trebleTopY),
        Offset(barX - 6.0, bassLine1Y),
        barPaint,
      );
      barPaint.strokeWidth = 5.0;
      canvas.drawLine(
        Offset(barX, trebleTopY),
        Offset(barX, bassLine1Y),
        barPaint,
      );
    } else {
      barPaint.strokeWidth = 3.0;
      canvas.drawLine(
        Offset(barX, trebleTopY),
        Offset(barX, bassLine1Y),
        barPaint,
      );
    }

    _drawUnicodeText(
      canvas,
      "${measureIndex + 1}",
      leftMargin - 14.0,
      math.max(10.0, trebleTopY - 12.0),
      13.0,
      palette.textMutedColor,
    );

    if (isCountingIn) {
      final textPainter = TextPainter(
        text: TextSpan(
          text: "$countInBeat",
          style: TextStyle(
            color: palette.secondaryAccent,
            fontSize: 110,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(
        canvas,
        Offset(
          (size.width - textPainter.width) / 2.0,
          (size.height - textPainter.height) / 2.0,
        ),
      );
      return;
    }

    final trebleEntries = <({int idx, HierarchicalNote note, int step, String? acc})>[];
    final bassEntries = <({int idx, HierarchicalNote note, int step, String? acc})>[];

    for (int idx = 0; idx < notes.length; idx++) {
      final note = notes[idx];
      if (note.isRest) {
        final double noteCenterX =
            leftMargin + (note.startTick * stepWidth) + (stepWidth / 2.0);
        final noteColor = resolveNoteEvaluationColor(
          isSelected: selectedNoteIndex == idx,
          isRest: true,
          noteIndex: idx,
          totalNotes: math.max(1, notes.length),
          history: history,
          palette: palette,
          enableSemanticColoring: enableSemanticNoteColoring,
        );
        _smuflEngine.drawRest(
          canvas,
          centerLine3: Offset(noteCenterX, trebleLine1Y - (2.0 * staffSpacing)),
          staffSpace: staffSpacing,
          durationTicks: note.durationTicks,
          color: noteColor,
        );
        continue;
      }

      final absStep = _absStepOf(note.noteName) ?? 28;
      final isTreble = absStep >= 28;
      final step = absStep - (isTreble ? 30 : 18);
      final clean = note.noteName.trim();
      String? acc;
      if (clean.contains('#') || clean.contains('♯')) {
        acc = '#';
      } else if (clean.contains('♭') || _flatNoteRegExp.hasMatch(clean)) {
        acc = 'b';
      } else if (clean.contains('♮') || _naturalNoteRegExp.hasMatch(clean)) {
        acc = 'n';
      }

      final entry = (idx: idx, note: note, step: step, acc: acc);
      if (isTreble) {
        trebleEntries.add(entry);
      } else {
        bassEntries.add(entry);
      }
    }

    void paintStaffGroups(
      List<({int idx, HierarchicalNote note, int step, String? acc})> entries,
      double baseLine1Y,
    ) {
      final Map<(int, int), List<({int idx, HierarchicalNote note, int step, String? acc})>> groups = {};
      for (final e in entries) {
        groups.putIfAbsent((e.note.startTick, e.note.durationTicks), () => []).add(e);
      }
      final double headShift = staffSpacing * 1.08;

      for (final chord in groups.values) {
        chord.sort((a, b) => a.step.compareTo(b.step));
        final first = chord.first.note;
        final double baseCenterX =
            leftMargin + (first.startTick * stepWidth) + (stepWidth / 2.0);
        final int minStep = chord.first.step;
        final int maxStep = chord.last.step;
        final int distLow = (4 - minStep).abs();
        final int distHigh = (maxStep - 4).abs();
        final bool stemGoesDown =
            distHigh != distLow ? (distHigh > distLow) : (maxStep >= 4);
        final bool isUp = !stemGoesDown;

        final displaced = List<bool>.filled(chord.length, false);
        if (isUp) {
          for (int i = 1; i < chord.length; i++) {
            if ((chord[i].step - chord[i - 1].step).abs() == 1 && !displaced[i - 1]) {
              displaced[i] = true;
            }
          }
        } else {
          for (int i = chord.length - 2; i >= 0; i--) {
            if ((chord[i + 1].step - chord[i].step).abs() == 1 && !displaced[i + 1]) {
              displaced[i] = true;
            }
          }
        }

        final accCols = List<int>.filled(chord.length, 0);
        final List<List<int>> colSteps = [];
        for (int i = chord.length - 1; i >= 0; i--) {
          if (chord[i].acc == null) continue;
          int col = 0;
          while (true) {
            if (col >= colSteps.length) {
              colSteps.add([chord[i].step]);
              break;
            }
            if (!colSteps[col].any((s) => (s - chord[i].step).abs() < 6)) {
              colSteps[col].add(chord[i].step);
              break;
            }
            col++;
          }
          accCols[i] = col;
        }

        bool anySelected = false;
        for (int i = 0; i < chord.length; i++) {
          final e = chord[i];
          final isSel = selectedNoteIndex == e.idx;
          if (isSel) anySelected = true;

          final double noteY = baseLine1Y - (e.step * (staffSpacing / 2.0));
          final double headX = baseCenterX +
              (displaced[i] ? (isUp ? headShift : -headShift) : 0.0);
          final color = resolveNoteEvaluationColor(
            isSelected: isSel,
            isRest: false,
            noteIndex: e.idx,
            totalNotes: math.max(1, notes.length),
            history: history,
            palette: palette,
            enableSemanticColoring: enableSemanticNoteColoring,
            noteStartSubTick: e.note.startTick,
            noteEndSubTick: e.note.endTick,
            totalMeasureTicks: totalMeasureTicks,
          );

          if (e.acc != null) {
            final leftMost =
                (!isUp && displaced.any((d) => d)) ? (baseCenterX - headShift) : baseCenterX;
            final accX =
                leftMost - (staffSpacing * 1.05) - (accCols[i] * staffSpacing * 0.82);
            _smuflEngine.drawAccidental(
              canvas,
              center: Offset(accX, noteY),
              staffSpace: staffSpacing,
              accidental: e.acc!,
              color: color,
            );
          }

          _smuflEngine.drawLedgerLines(
            canvas,
            noteCenter: Offset(headX, noteY),
            staffSpace: staffSpacing,
            stepFromLine1: e.step,
            color: color,
          );
          _smuflEngine.drawNotehead(
            canvas,
            center: Offset(headX, noteY),
            staffSpace: staffSpacing,
            color: color,
            isWhole: first.durationTicks >= 16,
            isHalf: first.durationTicks >= 8 && first.durationTicks < 16,
          );
        }

        if (first.durationTicks < 16) {
          final stemColor =
              anySelected ? palette.secondaryAccent : palette.musicalSymbolsColor;
          final double stemThickness = math.max(1.2, staffSpacing * 0.12);
          final double stemX = isUp
              ? (baseCenterX + staffSpacing * 0.60 - stemThickness / 2.0)
              : (baseCenterX - staffSpacing * 0.60 + stemThickness / 2.0);
          final double bottomY = baseLine1Y - (minStep * (staffSpacing / 2.0));
          final double topY = baseLine1Y - (maxStep * (staffSpacing / 2.0));
          final double stemStartY = isUp ? bottomY : topY;
          final double stemEndY = isUp
              ? (topY - 3.5 * staffSpacing)
              : (bottomY + 3.5 * staffSpacing);

          canvas.drawLine(
            Offset(stemX, stemStartY),
            Offset(stemX, stemEndY),
            Paint()
              ..color = stemColor
              ..strokeWidth = stemThickness
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round,
          );

          if (first.durationTicks <= 2) {
            _smuflEngine.drawFlag(
              canvas,
              stemTip: Offset(stemX, stemEndY),
              staffSpace: staffSpacing,
              isUp: isUp,
              flagCount: first.durationTicks == 1 ? 2 : 1,
              color: stemColor,
            );
          }
        }
      }
    }

    paintStaffGroups(trebleEntries, trebleLine1Y);
    paintStaffGroups(bassEntries, bassLine1Y);

    if (currentSubTick >= 0 && currentSubTick < totalMeasureTicks) {
      final double playheadX = leftMargin + (currentSubTick * stepWidth);
      canvas.drawLine(
        Offset(playheadX, trebleTopY - staffSpacing),
        Offset(playheadX, bassLine1Y + staffSpacing),
        Paint()
          ..color = palette.primaryAccent.withValues(alpha: 0.75)
          ..strokeWidth = 2.0,
      );
    }
  }

  void _paintStaticScore(Canvas canvas, Size size) {
    if (clef == InstrumentClef.grandStaff) {
      _paintGrandStaffScore(canvas, size);
      return;
    }
    final linePaint = Paint()
      ..color = palette.staffLinesColor
      ..strokeWidth = 2.0;

    final double leftMargin = _computeLeftMargin();
    final double rightMargin = 20.0;
    final double playAreaWidth = math.max(
      1.0,
      size.width - leftMargin - rightMargin,
    );
    final int totalMeasureTicks = math.max(1, timeSignature.totalTicks);
    final double stepWidth = playAreaWidth / totalMeasureTicks;
    final double staffSpacing = _computeStaffSpacing(size);
    final double centerY = size.height / 2;

    double baseLine1Y = centerY + (staffSpacing * 2);
    double topStaffY = baseLine1Y - (4 * staffSpacing);
    double centerLine3Y = baseLine1Y - (2 * staffSpacing);

    for (int i = 0; i < 5; i++) {
      double y = baseLine1Y - (i * staffSpacing);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    final int ticksPerBeat = math.max(
      1,
      totalMeasureTicks ~/ math.max(1, timeSignature.numerator),
    );
    final beatGuidePaint = Paint()
      ..color = palette.staffLinesColor.withValues(alpha: 0.25)
      ..strokeWidth = 1.0;
    for (int t = 0; t < totalMeasureTicks; t += ticksPerBeat) {
      final double beatX = leftMargin + (t * stepWidth);
      canvas.drawLine(
        Offset(beatX, topStaffY - (staffSpacing * 0.6)),
        Offset(beatX, baseLine1Y + (staffSpacing * 0.6)),
        beatGuidePaint,
      );
    }

    final double barX = size.width - rightMargin;
    if (measureIndex == totalMeasures - 1) {
      canvas.drawLine(
        Offset(barX - 6, topStaffY),
        Offset(barX - 6, baseLine1Y),
        linePaint..strokeWidth = 2.0,
      );
      canvas.drawLine(
        Offset(barX, topStaffY),
        Offset(barX, baseLine1Y),
        linePaint..strokeWidth = 5.0,
      );
    } else {
      canvas.drawLine(
        Offset(barX, topStaffY),
        Offset(barX, baseLine1Y),
        linePaint..strokeWidth = 3.0,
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

    if (clef == InstrumentClef.bass) {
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
        final double accX = 38.0 + (i * 7.5);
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

    final double timeSigX = 52.0 + (keySignatureFifths.abs().clamp(0, 7) * 7.5);
    _drawUnicodeText(
      canvas,
      "${timeSignature.numerator}",
      timeSigX,
      centerY - (staffSpacing * 0.8),
      22,
      palette.musicalSymbolsColor,
      weight: FontWeight.w800,
    );
    _drawUnicodeText(
      canvas,
      "${timeSignature.denominator}",
      timeSigX,
      centerY + (staffSpacing * 0.8),
      22,
      palette.musicalSymbolsColor,
      weight: FontWeight.w800,
    );

    final beamedGroups = <List<int>>[];
    final Set<int> beamedIndices = {};
    List<int> currentGroup = [];

    for (int i = 0; i < notes.length; i++) {
      final n = notes[i];
      if (!n.isRest && n.durationTicks <= 2) {
        if (currentGroup.isEmpty) {
          currentGroup.add(i);
        } else {
          final prev = notes[currentGroup.last];
          final prevBeat = prev.startTick ~/ 4;
          final curBeat = n.startTick ~/ 4;
          if (curBeat == prevBeat &&
              n.startTick == prev.startTick + prev.durationTicks) {
            currentGroup.add(i);
          } else {
            if (currentGroup.length >= 2) {
              beamedGroups.add(List.from(currentGroup));
            }
            currentGroup = [i];
          }
        }
      } else {
        if (currentGroup.length >= 2) {
          beamedGroups.add(List.from(currentGroup));
        }
        currentGroup = [];
      }
    }
    if (currentGroup.length >= 2) {
      beamedGroups.add(List.from(currentGroup));
    }
    for (final g in beamedGroups) {
      beamedIndices.addAll(g);
    }

    final Map<int, bool> groupStemDown = {};
    for (final g in beamedGroups) {
      double avgStep = 0;
      for (final idx in g) {
        avgStep += getNoteStep(notes[idx].noteName);
      }
      avgStep /= g.length;
      final bool isDown = avgStep >= 4.0;
      for (final idx in g) {
        groupStemDown[idx] = isDown;
      }
    }

    for (int idx = 0; idx < notes.length; idx++) {
      final note = notes[idx];
      double startX = leftMargin + (note.startTick * stepWidth);
      double noteCenterX = startX + (stepWidth / 2);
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

      if (note.isRest) {
        _smuflEngine.drawRest(
          canvas,
          centerLine3: Offset(noteCenterX, centerLine3Y),
          staffSpace: staffSpacing,
          durationTicks: note.durationTicks,
          color: noteColor,
        );
      } else {
        int step = getNoteStep(note.noteName);
        double noteY = baseLine1Y - (step * (staffSpacing / 2));

        bool isWhole = note.durationTicks >= 16;
        bool isHalf = note.durationTicks >= 8 && note.durationTicks < 16;
        bool hasStem = note.durationTicks < 16;
        bool stemGoesDown = groupStemDown[idx] ?? (step >= 4);

        final cleanNote = note.noteName.trim();
        final isSharp = cleanNote.contains('#') || cleanNote.contains('♯');
        final isFlat =
            !isSharp &&
            (cleanNote.contains('♭') || _flatNoteRegExp.hasMatch(cleanNote));
        final isNatural =
            !isSharp &&
            !isFlat &&
            (cleanNote.contains('♮') || _naturalNoteRegExp.hasMatch(cleanNote));

        final double accidentalOffsetX = stemGoesDown
            ? (staffSpacing * 1.35)
            : (staffSpacing * 1.15);

        if (isSharp) {
          _smuflEngine.drawAccidental(
            canvas,
            center: Offset(noteCenterX - accidentalOffsetX, noteY),
            staffSpace: staffSpacing,
            accidental: '#',
            color: noteColor,
          );
        } else if (isFlat) {
          _smuflEngine.drawAccidental(
            canvas,
            center: Offset(noteCenterX - accidentalOffsetX, noteY),
            staffSpace: staffSpacing,
            accidental: 'b',
            color: noteColor,
          );
        } else if (isNatural) {
          _smuflEngine.drawAccidental(
            canvas,
            center: Offset(noteCenterX - accidentalOffsetX, noteY),
            staffSpace: staffSpacing,
            accidental: 'n',
            color: noteColor,
          );
        }

        _smuflEngine.drawNotehead(
          canvas,
          center: Offset(noteCenterX, noteY),
          staffSpace: staffSpacing,
          color: noteColor,
          isWhole: isWhole,
          isHalf: isHalf,
        );

        final isDotted =
            note.durationTicks == 12 ||
            note.durationTicks == 6 ||
            note.durationTicks == 3;
        if (isDotted) {
          final dotY = (step % 2 == 0) ? noteY - (staffSpacing * 0.28) : noteY;
          _smuflEngine.drawAugmentationDot(
            canvas,
            center: Offset(noteCenterX + (staffSpacing * 0.95), dotY),
            staffSpace: staffSpacing,
            color: noteColor,
          );
        }

        if (hasStem) {
          _smuflEngine.drawStem(
            canvas,
            noteCenter: Offset(noteCenterX, noteY),
            staffSpace: staffSpacing,
            isUp: !stemGoesDown,
            color: noteColor,
          );

          if (note.durationTicks <= 2 && !beamedIndices.contains(idx)) {
            final stemLength = staffSpacing * 3.5;
            final noteWidth = staffSpacing * 0.60;
            final stemTipX = !stemGoesDown
                ? (noteCenterX + noteWidth)
                : (noteCenterX - noteWidth);
            final stemTipY = !stemGoesDown
                ? (noteY - stemLength)
                : (noteY + stemLength);

            final flagCount = (note.durationTicks == 1) ? 2 : 1;
            _smuflEngine.drawFlag(
              canvas,
              stemTip: Offset(stemTipX, stemTipY),
              staffSpace: staffSpacing,
              isUp: !stemGoesDown,
              flagCount: flagCount,
              color: noteColor,
            );
          }
        }

        if (note.isTied && idx + 1 < notes.length) {
          final nextNote = notes[idx + 1];
          final nextStartX = leftMargin + (nextNote.startTick * stepWidth);
          final nextCenterX = nextStartX + (stepWidth / 2);
          final nextStep = getNoteStep(nextNote.noteName);
          final nextY = baseLine1Y - (nextStep * (staffSpacing / 2));

          final tiePaint = Paint()
            ..color = noteColor
            ..strokeWidth = 2.0
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round;

          final tiePath = Path();
          final p1 = Offset(
            noteCenterX + staffSpacing * 0.45,
            noteY + staffSpacing * 0.4,
          );
          final p2 = Offset(
            nextCenterX - staffSpacing * 0.45,
            nextY + staffSpacing * 0.4,
          );
          final control = Offset(
            (p1.dx + p2.dx) / 2.0,
            math.max(p1.dy, p2.dy) + staffSpacing * 0.8,
          );

          tiePath.moveTo(p1.dx, p1.dy);
          tiePath.quadraticBezierTo(control.dx, control.dy, p2.dx, p2.dy);
          canvas.drawPath(tiePath, tiePaint);
        }

        _smuflEngine.drawLedgerLines(
          canvas,
          noteCenter: Offset(noteCenterX, noteY),
          staffSpace: staffSpacing,
          stepFromLine1: step,
          color: noteColor,
        );
      }
    }

    for (final group in beamedGroups) {
      if (group.isEmpty) continue;
      final firstIdx = group.first;
      final lastIdx = group.last;

      final firstNote = notes[firstIdx];
      final lastNote = notes[lastIdx];

      final firstStep = getNoteStep(firstNote.noteName);
      final lastStep = getNoteStep(lastNote.noteName);

      final firstNoteY = baseLine1Y - (firstStep * (staffSpacing / 2));
      final lastNoteY = baseLine1Y - (lastStep * (staffSpacing / 2));

      final firstCenterX =
          leftMargin + (firstNote.startTick * stepWidth) + (stepWidth / 2);
      final lastCenterX =
          leftMargin + (lastNote.startTick * stepWidth) + (stepWidth / 2);

      final firstStemGoesDown = groupStemDown[firstIdx] ?? (firstStep >= 4);
      final stemLength = staffSpacing * 3.5;
      final noteWidth = staffSpacing * 0.60;

      final firstStemTipX = !firstStemGoesDown
          ? (firstCenterX + noteWidth)
          : (firstCenterX - noteWidth);
      final firstStemTipY = !firstStemGoesDown
          ? (firstNoteY - stemLength)
          : (firstNoteY + stemLength);

      final lastStemTipX = !firstStemGoesDown
          ? (lastCenterX + noteWidth)
          : (lastCenterX - noteWidth);
      final lastStemTipY = !firstStemGoesDown
          ? (lastNoteY - stemLength)
          : (lastNoteY + stemLength);

      final beamPaint = Paint()
        ..color = palette.musicalSymbolsColor
        ..strokeWidth = math.max(3.2, staffSpacing * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.butt;

      canvas.drawLine(
        Offset(firstStemTipX, firstStemTipY),
        Offset(lastStemTipX, lastStemTipY),
        beamPaint,
      );

      final has16th = group.any((i) => notes[i].durationTicks <= 1);
      if (has16th) {
        final subOffset = !firstStemGoesDown
            ? (staffSpacing * 0.45)
            : (-staffSpacing * 0.45);
        canvas.drawLine(
          Offset(firstStemTipX, firstStemTipY + subOffset),
          Offset(lastStemTipX, lastStemTipY + subOffset),
          beamPaint,
        );
      }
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
      final int clampedGhostTick = ghostHoverTick.clamp(0, 15);
      final double ghostStartX = leftMargin + (clampedGhostTick * stepWidth);
      final double ghostCenterX = ghostStartX + (stepWidth / 2);
      final Color ghostColor = palette.primaryAccent.withValues(alpha: 0.38);

      double ghostPillTargetY = centerLine3Y;

      if (ghostHoverIsRest) {
        smuflEngine.drawRest(
          canvas,
          centerLine3: Offset(ghostCenterX, centerLine3Y),
          staffSpace: staffSpacing,
          durationTicks: ghostHoverDurationTicks,
          color: ghostColor,
        );
      } else {
        final String ghostNote = ghostHoverNoteName!;
        final int step = computeNoteStepForClef(ghostNote, clef);
        final double noteY = baseLine1Y - (step * (staffSpacing / 2));
        ghostPillTargetY = noteY;

        final bool isWhole = ghostHoverDurationTicks >= 16;
        final bool isHalf =
            ghostHoverDurationTicks >= 8 && ghostHoverDurationTicks < 16;
        final bool hasStem = ghostHoverDurationTicks < 16;
        final bool stemGoesDown = step >= 4;

        final cleanNote = ghostNote.trim();
        final isSharp = cleanNote.contains('#') || cleanNote.contains('♯');
        final isFlat =
            !isSharp &&
            (cleanNote.contains('♭') || _flatNoteRegExp.hasMatch(cleanNote));
        final isNatural =
            !isSharp &&
            !isFlat &&
            (cleanNote.contains('♮') || _naturalNoteRegExp.hasMatch(cleanNote));

        final double accidentalOffsetX = stemGoesDown
            ? (staffSpacing * 1.35)
            : (staffSpacing * 1.15);

        if (isSharp) {
          smuflEngine.drawAccidental(
            canvas,
            center: Offset(ghostCenterX - accidentalOffsetX, noteY),
            staffSpace: staffSpacing,
            accidental: '#',
            color: ghostColor,
          );
        } else if (isFlat) {
          smuflEngine.drawAccidental(
            canvas,
            center: Offset(ghostCenterX - accidentalOffsetX, noteY),
            staffSpace: staffSpacing,
            accidental: 'b',
            color: ghostColor,
          );
        } else if (isNatural) {
          smuflEngine.drawAccidental(
            canvas,
            center: Offset(ghostCenterX - accidentalOffsetX, noteY),
            staffSpace: staffSpacing,
            accidental: 'n',
            color: ghostColor,
          );
        }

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
          );
        }

        smuflEngine.drawLedgerLines(
          canvas,
          noteCenter: Offset(ghostCenterX, noteY),
          staffSpace: staffSpacing,
          stepFromLine1: step,
          color: ghostColor,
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
