import 'dart:math' as math;
import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

import 'omr_accidental_kind.dart';
import 'omr_detected_accidental.dart';
import 'omr_models.dart';
import 'omr_rhythm_reconstructor.dart';

class OmrNoteReconstructor {
  const OmrNoteReconstructor();

  static const List<theory.PitchStep> _sharpOrder = [
    theory.PitchStep.f,
    theory.PitchStep.c,
    theory.PitchStep.g,
    theory.PitchStep.d,
    theory.PitchStep.a,
    theory.PitchStep.e,
    theory.PitchStep.b,
  ];

  static const List<theory.PitchStep> _flatOrder = [
    theory.PitchStep.b,
    theory.PitchStep.e,
    theory.PitchStep.a,
    theory.PitchStep.d,
    theory.PitchStep.g,
    theory.PitchStep.c,
    theory.PitchStep.f,
  ];

  List<HierarchicalNote> findNotesInStaffRegion({
    required List<OmrRect> rects,
    required List<OmrLine> lines,
    required StaffSystem staff,
    StaffSystem? aboveStaff,
    StaffSystem? belowStaff,
    required List<double> barlineXs,
    required double startX,
    required double endX,
    required int maxTicks,
    required theory.ClefType clef,
    required int keySignatureFifths,
    required List<OmrDetectedAccidental> accidentals,
    required Set<int> consumedLineIndices,
    required Set<int> consumedRectIndices,
    int staffNumber = 1,
    bool detectVoices = true,
  }) {
    final minDim = staff.staffSpace * 0.4;
    final maxDim = staff.staffSpace * 2.5;
    final maxVerticalReach = staff.staffSpace * 5.0;

    final lowerYLimit = belowStaff != null
        ? math.max(
            staff.bottomY - maxVerticalReach,
            (staff.bottomY + belowStaff.topY) / 2.0,
          )
        : staff.bottomY - maxVerticalReach;
    final upperYLimit = aboveStaff != null
        ? math.min(
            staff.topY + maxVerticalReach,
            (staff.topY + aboveStaff.bottomY) / 2.0,
          )
        : staff.topY + maxVerticalReach;

    final candidates = <OmrRect>[];
    for (int i = 0; i < rects.length; i++) {
      if (consumedRectIndices.contains(i)) continue;
      final r = rects[i];
      final inX = r.centerX >= startX && r.centerX < endX;
      final inY = r.centerY >= lowerYLimit && r.centerY <= upperYLimit;
      final hasSize =
          r.width >= minDim &&
          r.width <= maxDim &&
          r.height >= minDim &&
          r.height <= maxDim;
      // Filtrar barras planas de silencio (redonda/blanca) con relacion ancho/alto > 2.2
      final aspectRatio = r.height > 0 ? (r.width / r.height) : 99.0;
      final isNotFlatRest =
          aspectRatio <= 2.2 && r.height >= (staff.staffSpace * 0.45);
      if (inX && inY && hasSize && isNotFlatRest) {
        candidates.add(r);
      }
    }

    if (candidates.isEmpty) {
      return [HierarchicalNote.rest(startTick: 0, durationTicks: maxTicks)];
    }

    candidates.sort((a, b) => a.centerX.compareTo(b.centerX));

    // Pre-filtrar lineas candidatas a plicas y corchetes/barras en la vecindad del compas
    final marginX = staff.staffSpace * 2.5;
    final regionLines = <OmrLine>[];
    for (int i = 0; i < lines.length; i++) {
      if (consumedLineIndices.contains(i)) continue;
      final l = lines[i];
      if (l.maxX < startX - marginX || l.minX > endX + marginX) continue;
      if (l.maxY < lowerYLimit - staff.staffSpace * 5.0 ||
          l.minY > upperYLimit + staff.staffSpace * 5.0) {
        continue;
      }
      if (l.isHorizontal && l.length >= 40.0) {
        final onStaffLine = staff.lineY.any((ly) => (l.midY - ly).abs() <= 1.5);
        if (onStaffLine) continue;
      }
      if (l.isVertical) {
        final tol = math.max(2.0, staff.staffSpace * 0.25);
        final spansStaff =
            l.minY <= (staff.bottomY + tol) && l.maxY >= (staff.topY - tol);
        final atBarline =
            barlineXs.any((bx) => (l.midX - bx).abs() <= 2.5) ||
            (l.midX - staff.startX).abs() <= 2.5 ||
            (l.midX - staff.endX).abs() <= 2.5;
        if (spansStaff && atBarline) continue;
      }
      regionLines.add(l);
    }

    final stemLines = regionLines
        .where((l) => l.isVertical && l.length >= staff.staffSpace * 1.6)
        .toList();
    final flagOrBeamLines = regionLines
        .where((l) => !l.isVertical && l.length >= staff.staffSpace * 0.4)
        .toList();

    // Alteraciones vigentes en el compas segun la armadura de clave
    final measureStepAlters = _keySignatureAlterationsByStep(
      keySignatureFifths,
    );
    final measureAccidentals = accidentals
        .where((a) => a.centerX >= startX && a.centerX < endX)
        .toList();

    final notes = <HierarchicalNote>[];
    int currentTick = 0;
    final stemDirections = {
      for (final head in candidates)
        head: _stemDirectionForHead(head, stemLines, staff.staffSpace),
    };
    final hasOpposingVoices =
        detectVoices &&
        stemDirections.values.contains(1) &&
        stemDirections.values.contains(-1);

    for (int i = 0; i < candidates.length;) {
      if (currentTick >= maxTicks) break;

      final first = candidates[i];
      final xGroup = <OmrRect>[first];
      final chordTolerance = staff.staffSpace * 0.55;
      var next = i + 1;
      while (detectVoices &&
          next < candidates.length &&
          (candidates[next].centerX - first.centerX).abs() <= chordTolerance) {
        xGroup.add(candidates[next]);
        next++;
      }
      final voices = <int, List<OmrRect>>{};
      for (final head in xGroup) {
        final direction = hasOpposingVoices ? stemDirections[head] ?? 0 : 0;
        final voice = direction < 0 ? 2 : 1;
        (voices[voice] ??= <OmrRect>[]).add(head);
      }
      var tickAdvance = 0;
      for (final entry in voices.entries) {
        final heads = entry.value;
        var inferredDuration = maxTicks - currentTick;
        final noteNames = <String>[];
        for (final head in heads) {
          OmrAccidentalKind? inlineAcc;
          for (final acc in measureAccidentals) {
            final dx = head.centerX - acc.centerX;
            final dy = (head.centerY - acc.pitchY).abs();
            if (dx > staff.staffSpace * 0.2 &&
                dx <= staff.staffSpace * 2.5 &&
                dy <= staff.staffSpace * 0.55) {
              inlineAcc = acc.kind;
            }
          }
          inferredDuration = math.min(
            inferredDuration,
            const OmrRhythmReconstructor().inferNoteDurationTicks(
              notehead: head,
              stemLines: stemLines,
              flagOrBeamLines: flagOrBeamLines,
              staff: staff,
            ),
          );
          noteNames.add(
            _mapYToSolfegeNote(
              head.centerY,
              staff,
              clef: clef,
              measureStepAlters: measureStepAlters,
              inlineAccidental: inlineAcc,
            ),
          );
        }
        for (final noteName in noteNames) {
          notes.add(
            HierarchicalNote.note(
              startTick: currentTick,
              durationTicks: math.min(inferredDuration, maxTicks - currentTick),
              noteName: noteName,
              staff: staffNumber,
              voice: entry.key,
            ),
          );
        }
        tickAdvance = math.max(tickAdvance, inferredDuration);
      }

      currentTick += math.min(tickAdvance, maxTicks - currentTick);
      i = next;
    }

    if (currentTick < maxTicks) {
      notes.add(
        HierarchicalNote.rest(
          startTick: currentTick,
          durationTicks: maxTicks - currentTick,
        ),
      );
    }

    return notes;
  }

  int _stemDirectionForHead(
    OmrRect head,
    List<OmrLine> stems,
    double staffSpace,
  ) {
    OmrLine? nearest;
    var nearestDistance = double.infinity;
    for (final stem in stems) {
      if (stem.maxY < head.y || stem.minY > head.maxY) {
        continue;
      }
      final distance = math.min(
        (stem.midX - head.x).abs(),
        (stem.midX - head.maxX).abs(),
      );
      if (distance <= staffSpace * 0.45 && distance < nearestDistance) {
        nearest = stem;
        nearestDistance = distance;
      }
    }
    if (nearest == null) return 0;
    return (nearest.midX - head.centerX).abs() < staffSpace * 0.05
        ? 0
        : nearest.midX > head.centerX
        ? 1
        : -1;
  }

  /// Mapea la coordenada Y al nombre silabico de nota segun la clave activa
  /// (`treble`, `bass`, `alto`, `tenor`), la armadura y la alteracion incidental.
  String _mapYToSolfegeNote(
    double y,
    StaffSystem staff, {
    required theory.ClefType clef,
    required Map<theory.PitchStep, int> measureStepAlters,
    OmrAccidentalKind? inlineAccidental,
  }) {
    final deltaHalfSpaces = ((y - staff.bottomY) / (staff.staffSpace / 2.0))
        .round();
    // Paso diatonico absoluto de la Linea 1 por clave:
    // - treble: Mi4 (4*7 + 2 = 30)
    // - bass:   Sol2 (2*7 + 4 = 18)
    // - alto:   Fa3 (3*7 + 3 = 24)
    // - tenor:  Re3 (3*7 + 1 = 22)
    final int refAbsStep = switch (clef) {
      theory.ClefType.bass => 18,
      theory.ClefType.tenor => 22,
      theory.ClefType.alto => 24,
      _ => 30,
    };

    final int noteAbsStep = refAbsStep + deltaHalfSpaces;
    final int octave = (noteAbsStep / 7).floor();
    final int stepInOctave = noteAbsStep - (octave * 7);
    final step = theory.PitchStep.fromDiatonicIndex(stepInOctave);

    if (inlineAccidental != null) {
      measureStepAlters[step] = switch (inlineAccidental) {
        OmrAccidentalKind.sharp => 1,
        OmrAccidentalKind.flat => -1,
        OmrAccidentalKind.natural => 0,
      };
    }

    final alter = measureStepAlters[step] ?? 0;
    final accStr = alter > 0
        ? '#' * alter
        : (alter < 0 ? 'b' * alter.abs() : '');

    return '${step.solfegeName}$accStr$octave';
  }

  Map<theory.PitchStep, int> _keySignatureAlterationsByStep(int fifths) {
    final clamped = fifths.clamp(-7, 7);
    final map = <theory.PitchStep, int>{
      for (final step in theory.PitchStep.values) step: 0,
    };
    if (clamped > 0) {
      for (int i = 0; i < clamped; i++) {
        map[_sharpOrder[i]] = 1;
      }
    } else if (clamped < 0) {
      for (int i = 0; i < -clamped; i++) {
        map[_flatOrder[i]] = -1;
      }
    }
    return map;
  }

  // ---------------------------------------------------------------------------
  // 6. Clasificador de Digitos (Vector Stroke y Bitmap 15x21)
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // 7. Preprocesador Raster (OmrBitmap -> Bandas, Componentes, Claves, Notas)
  // ---------------------------------------------------------------------------
}
