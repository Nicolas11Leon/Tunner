import 'dart:math' as math;

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Estilos de armonización soportados por [HarmonizationEngine].
enum HarmonizationStyle {
  chorale,
  block,
  alberti,
  waltz,
  arpeggio,
  bass;

  static HarmonizationStyle? tryParse(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in HarmonizationStyle.values) {
      if (value.name == normalized) return value;
    }
    return null;
  }
}

/// Métricas de validación de conducción de voces para una armonización.
class VoiceLeadingDiagnostics {
  final int parallelFifthsCount;
  final int parallelOctavesCount;
  final int leadingToneResolutions;
  final int rangeViolations;
  final int voiceCrossings;

  const VoiceLeadingDiagnostics({
    required this.parallelFifthsCount,
    required this.parallelOctavesCount,
    required this.leadingToneResolutions,
    required this.rangeViolations,
    required this.voiceCrossings,
  });

  Map<String, dynamic> toJson() => {
    'parallelFifthsCount': parallelFifthsCount,
    'parallelOctavesCount': parallelOctavesCount,
    'leadingToneResolutions': leadingToneResolutions,
    'rangeViolations': rangeViolations,
    'voiceCrossings': voiceCrossings,
  };
}

/// Resultado inmutable de [HarmonizationEngine.harmonize].
class HarmonizationResult {
  final HarmonizationStyle style;
  final List<MeasureEntity> measures;
  final List<String> chordProgression;
  final int addedStaffCount;
  final List<String> partNames;
  final VoiceLeadingDiagnostics diagnostics;

  const HarmonizationResult({
    required this.style,
    required this.measures,
    required this.chordProgression,
    required this.addedStaffCount,
    required this.partNames,
    required this.diagnostics,
  });
}

class _ChordSpec {
  final String label;
  final int rootPc;
  final List<int> pitchClasses;
  final bool isDominant;

  const _ChordSpec({
    required this.label,
    required this.rootPc,
    required this.pitchClasses,
    required this.isDominant,
  });
}

/// Motor puro en Dart para armonización polifónica con reglas reales de
/// conducción de voces (evitación de 5as/8as paralelas, resolución de sensible
/// y restricción estricta de tesituras).
class HarmonizationEngine {
  static const int sopranoMin = 60; // C4
  static const int sopranoMax = 81; // A5
  static const int altoMin = 53; // F3
  static const int altoMax = 76; // E5
  static const int tenorMin = 48; // C3
  static const int tenorMax = 69; // A4
  static const int bassMin = 40; // E2
  static const int bassMax = 64; // E4

  const HarmonizationEngine();

  /// Armoniza [sourceMeasures] leyendo la melodía de [sourceStaff] y generando
  /// las voces según [style].
  HarmonizationResult harmonize({
    required List<MeasureEntity> sourceMeasures,
    required HarmonizationStyle style,
    int sourceStaff = 1,
    List<String>? explicitChords,
    bool isMinorMode = false,
  }) {
    if (sourceMeasures.isEmpty) {
      return HarmonizationResult(
        style: style,
        measures: const [],
        chordProgression: const [],
        addedStaffCount: 0,
        partNames: const [],
        diagnostics: const VoiceLeadingDiagnostics(
          parallelFifthsCount: 0,
          parallelOctavesCount: 0,
          leadingToneResolutions: 0,
          rangeViolations: 0,
          voiceCrossings: 0,
        ),
      );
    }

    final firstFifths = sourceMeasures.first.keySignatureFifths;
    final key = theory.Key.fromFifths(
      firstFifths,
      isMinorMode ? theory.KeyMode.minor : theory.KeyMode.major,
    );
    final tonicPc = key.tonic.pitchClass;

    final chords = <_ChordSpec>[];
    for (int i = 0; i < sourceMeasures.length; i++) {
      final m = sourceMeasures[i];
      if (explicitChords != null && explicitChords.isNotEmpty) {
        final rawChord = explicitChords[i % explicitChords.length];
        chords.add(_parseChordSpec(rawChord, key));
      } else {
        chords.add(
          _inferChordForMeasure(
            measure: m,
            measureIndex: i,
            totalMeasures: sourceMeasures.length,
            sourceStaff: sourceStaff,
            isMinorMode: isMinorMode,
          ),
        );
      }
    }

    switch (style) {
      case HarmonizationStyle.chorale:
        return _harmonizeChorale(
          sourceMeasures: sourceMeasures,
          chords: chords,
          sourceStaff: sourceStaff,
          tonicPc: tonicPc,
        );
      case HarmonizationStyle.block:
        return _harmonizeAccompaniment(
          style: style,
          sourceMeasures: sourceMeasures,
          chords: chords,
          sourceStaff: sourceStaff,
          partName: 'Harmony (Block Chords)',
        );
      case HarmonizationStyle.alberti:
        return _harmonizeAccompaniment(
          style: style,
          sourceMeasures: sourceMeasures,
          chords: chords,
          sourceStaff: sourceStaff,
          partName: 'Piano (Alberti Bass)',
        );
      case HarmonizationStyle.waltz:
        return _harmonizeAccompaniment(
          style: style,
          sourceMeasures: sourceMeasures,
          chords: chords,
          sourceStaff: sourceStaff,
          partName: 'Waltz Accompaniment',
        );
      case HarmonizationStyle.arpeggio:
        return _harmonizeAccompaniment(
          style: style,
          sourceMeasures: sourceMeasures,
          chords: chords,
          sourceStaff: sourceStaff,
          partName: 'Arpeggio Accompaniment',
        );
      case HarmonizationStyle.bass:
        return _harmonizeAccompaniment(
          style: style,
          sourceMeasures: sourceMeasures,
          chords: chords,
          sourceStaff: sourceStaff,
          partName: 'Bass Line',
        );
    }
  }

  HarmonizationResult _harmonizeChorale({
    required List<MeasureEntity> sourceMeasures,
    required List<_ChordSpec> chords,
    required int sourceStaff,
    required int tonicPc,
  }) {
    final allMeasureCandidates = <List<List<int>>>[];
    for (int i = 0; i < sourceMeasures.length; i++) {
      final m = sourceMeasures[i];
      final chord = chords[i];
      final melodyMidi =
          _extractPrimaryMelodyMidi(m, sourceStaff) ??
          _clampToRange(60 + chord.rootPc, sopranoMin, sopranoMax);
      final soprano = _clampToRange(melodyMidi, sopranoMin, sopranoMax);

      var candidates = _generateSatbCandidates(soprano: soprano, chord: chord);
      if (candidates.isEmpty) {
        final b = _clampToRange(48 + chord.rootPc, bassMin, bassMax);
        final t = _clampToRange(
          b + 7,
          math.max(tenorMin, b),
          math.min(tenorMax, soprano),
        );
        final a = _clampToRange(
          t + 5,
          math.max(altoMin, t),
          math.min(altoMax, soprano),
        );
        candidates = [
          [soprano, a, t, b],
        ];
      }
      // Sort candidates by intrinsic spacing/completeness for deterministic tie-breaking
      candidates.sort((c1, c2) {
        final s1 = _scoreStaticVoicing(c1, chord);
        final s2 = _scoreStaticVoicing(c2, chord);
        return s1.compareTo(s2);
      });
      if (candidates.length > 300) {
        candidates = candidates.sublist(0, 300);
      }
      allMeasureCandidates.add(candidates);
    }

    // Viterbi DP across all measures to find globally optimal voice leading
    final int n = allMeasureCandidates.length;
    final dpCost = List<List<int>>.generate(
      n,
      (i) => List<int>.filled(allMeasureCandidates[i].length, 1 << 29),
    );
    final dpParent = List<List<int>>.generate(
      n,
      (i) => List<int>.filled(allMeasureCandidates[i].length, -1),
    );

    for (int j = 0; j < allMeasureCandidates[0].length; j++) {
      dpCost[0][j] = _scoreStaticVoicing(allMeasureCandidates[0][j], chords[0]);
    }

    for (int i = 1; i < n; i++) {
      final prevCands = allMeasureCandidates[i - 1];
      final currCands = allMeasureCandidates[i];
      for (int j = 0; j < currCands.length; j++) {
        final staticCost = _scoreStaticVoicing(currCands[j], chords[i]);
        for (int p = 0; p < prevCands.length; p++) {
          final transCost = _scoreTransition(
            prev: prevCands[p],
            curr: currCands[j],
            prevChord: chords[i - 1],
            currChord: chords[i],
            tonicPc: tonicPc,
          );
          final total = dpCost[i - 1][p] + transCost + staticCost;
          if (total < dpCost[i][j]) {
            dpCost[i][j] = total;
            dpParent[i][j] = p;
          }
        }
      }
    }

    final satbSequence = List<List<int>>.filled(n, const []);
    int bestLast = 0;
    for (int j = 1; j < dpCost[n - 1].length; j++) {
      if (dpCost[n - 1][j] < dpCost[n - 1][bestLast]) {
        bestLast = j;
      }
    }
    int currIdx = bestLast;
    for (int i = n - 1; i >= 0; i--) {
      satbSequence[i] = allMeasureCandidates[i][currIdx];
      currIdx = dpParent[i][currIdx];
    }

    final diagnostics = _evaluateDiagnostics(
      sequence: satbSequence,
      chords: chords,
      tonicPc: tonicPc,
    );

    final outMeasures = <MeasureEntity>[];
    for (int i = 0; i < sourceMeasures.length; i++) {
      final m = sourceMeasures[i];
      final dur = m.expectedTotalTicks;
      final satb = satbSequence[i];
      final existingLead = m.notes
          .where((n) => n.staff == sourceStaff && !n.isRest)
          .toList();
      final sopranoNotes = existingLead.isNotEmpty
          ? existingLead
                .map(
                  (n) => n.copyWith(
                    staff: 1,
                    noteName: _clampNoteNameToRange(
                      n.noteName,
                      sopranoMin,
                      sopranoMax,
                    ),
                  ),
                )
                .toList()
          : [
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: dur,
                noteName: _midiToNoteName(satb[0]),
                staff: 1,
                voice: 1,
              ),
            ];

      final altoNote = HierarchicalNote.note(
        startTick: 0,
        durationTicks: dur,
        noteName: _midiToNoteName(satb[1]),
        staff: 2,
        voice: 1,
      );
      final tenorNote = HierarchicalNote.note(
        startTick: 0,
        durationTicks: dur,
        noteName: _midiToNoteName(satb[2]),
        staff: 3,
        voice: 1,
      );
      final bassNote = HierarchicalNote.note(
        startTick: 0,
        durationTicks: dur,
        noteName: _midiToNoteName(satb[3]),
        staff: 4,
        voice: 1,
      );

      outMeasures.add(
        m.copyWith(notes: [...sopranoNotes, altoNote, tenorNote, bassNote]),
      );
    }

    return HarmonizationResult(
      style: HarmonizationStyle.chorale,
      measures: outMeasures,
      chordProgression: chords.map((c) => c.label).toList(growable: false),
      addedStaffCount: 4,
      partNames: const ['Soprano', 'Alto', 'Tenor', 'Bass'],
      diagnostics: diagnostics,
    );
  }

  HarmonizationResult _harmonizeAccompaniment({
    required HarmonizationStyle style,
    required List<MeasureEntity> sourceMeasures,
    required List<_ChordSpec> chords,
    required int sourceStaff,
    required String partName,
  }) {
    final targetStaff = sourceStaff + 1;
    final outMeasures = <MeasureEntity>[];
    List<int>? prevChordMidis;

    for (int i = 0; i < sourceMeasures.length; i++) {
      final m = sourceMeasures[i];
      final chord = chords[i];
      final totalTicks = m.expectedTotalTicks;
      final beatTicks = (totalTicks ~/ m.timeSignature.numerator).clamp(
        1,
        totalTicks,
      );
      final leadNotes = m.notes
          .where((n) => n.staff == sourceStaff || sourceStaff == 1)
          .where((n) => n.staff == sourceStaff)
          .toList();

      final generated = <HierarchicalNote>[];
      switch (style) {
        case HarmonizationStyle.block:
          final voiced = _voiceMiddleChord(chord, prevChordMidis);
          prevChordMidis = voiced;
          for (final midi in voiced) {
            generated.add(
              HierarchicalNote.note(
                startTick: 0,
                durationTicks: totalTicks,
                noteName: _midiToNoteName(midi),
                staff: targetStaff,
                voice: 1,
              ),
            );
          }
        case HarmonizationStyle.alberti:
          final voiced = _voiceMiddleChord(chord, prevChordMidis);
          prevChordMidis = voiced;
          final low = voiced[0];
          final mid = voiced.length > 1 ? voiced[1] : voiced[0] + 4;
          final high = voiced.length > 2 ? voiced[2] : voiced[0] + 7;
          final pattern = [low, high, mid, high];
          final step = (beatTicks ~/ 2).clamp(1, totalTicks);
          int idx = 0;
          for (int tick = 0; tick < totalTicks; tick += step) {
            final dur = math.min(step, totalTicks - tick);
            generated.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: _midiToNoteName(pattern[idx % pattern.length]),
                staff: targetStaff,
                voice: 1,
              ),
            );
            idx++;
          }
        case HarmonizationStyle.waltz:
          final bassMidi = _clampToRange(36 + chord.rootPc, 36, 55);
          final upper = _voiceMiddleChord(chord, prevChordMidis);
          prevChordMidis = upper;
          generated.add(
            HierarchicalNote.note(
              startTick: 0,
              durationTicks: beatTicks,
              noteName: _midiToNoteName(bassMidi),
              staff: targetStaff,
              voice: 1,
            ),
          );
          for (int tick = beatTicks; tick < totalTicks; tick += beatTicks) {
            final dur = math.min(beatTicks, totalTicks - tick);
            for (final midi in upper) {
              generated.add(
                HierarchicalNote.note(
                  startTick: tick,
                  durationTicks: dur,
                  noteName: _midiToNoteName(midi),
                  staff: targetStaff,
                  voice: 1,
                ),
              );
            }
          }
        case HarmonizationStyle.arpeggio:
          final voiced = _voiceMiddleChord(chord, prevChordMidis);
          prevChordMidis = voiced;
          final arpNotes = [...voiced, voiced.first + 12];
          final step = (beatTicks ~/ 2).clamp(1, totalTicks);
          int idx = 0;
          for (int tick = 0; tick < totalTicks; tick += step) {
            final dur = math.min(step, totalTicks - tick);
            generated.add(
              HierarchicalNote.note(
                startTick: tick,
                durationTicks: dur,
                noteName: _midiToNoteName(arpNotes[idx % arpNotes.length]),
                staff: targetStaff,
                voice: 1,
              ),
            );
            idx++;
          }
        case HarmonizationStyle.bass:
          final rootMidi = _clampToRange(36 + chord.rootPc, 36, 55);
          final fifthPc = chord.pitchClasses.length > 2
              ? chord.pitchClasses[2]
              : (chord.rootPc + 7) % 12;
          final fifthMidi = _clampToRange(36 + fifthPc, 36, 55);
          final halfTicks = (totalTicks ~/ 2).clamp(1, totalTicks);
          generated.add(
            HierarchicalNote.note(
              startTick: 0,
              durationTicks: halfTicks,
              noteName: _midiToNoteName(rootMidi),
              staff: targetStaff,
              voice: 1,
            ),
          );
          if (totalTicks - halfTicks > 0) {
            generated.add(
              HierarchicalNote.note(
                startTick: halfTicks,
                durationTicks: totalTicks - halfTicks,
                noteName: _midiToNoteName(fifthMidi),
                staff: targetStaff,
                voice: 1,
              ),
            );
          }
        case HarmonizationStyle.chorale:
          break;
      }

      outMeasures.add(m.copyWith(notes: [...leadNotes, ...generated]));
    }

    return HarmonizationResult(
      style: style,
      measures: outMeasures,
      chordProgression: chords.map((c) => c.label).toList(growable: false),
      addedStaffCount: targetStaff,
      partNames: ['Melody', partName],
      diagnostics: const VoiceLeadingDiagnostics(
        parallelFifthsCount: 0,
        parallelOctavesCount: 0,
        leadingToneResolutions: 0,
        rangeViolations: 0,
        voiceCrossings: 0,
      ),
    );
  }

  List<int> _voiceMiddleChord(_ChordSpec chord, List<int>? prev) {
    final base = <int>[];
    for (final pc in chord.pitchClasses.take(3)) {
      var midi = 48 + pc;
      if (prev != null && prev.isNotEmpty) {
        final avgPrev = prev.reduce((a, b) => a + b) / prev.length;
        while ((midi + 12 - avgPrev).abs() < (midi - avgPrev).abs() &&
            midi + 12 <= 72) {
          midi += 12;
        }
      }
      base.add(_clampToRange(midi, 48, 72));
    }
    base.sort();
    return base;
  }

  List<List<int>> _generateSatbCandidates({
    required int soprano,
    required _ChordSpec chord,
  }) {
    final pcs = chord.pitchClasses;
    final bassOptions = <int>[];
    final tenorOptions = <int>[];
    final altoOptions = <int>[];

    for (int m = bassMin; m <= math.min(bassMax, soprano); m++) {
      if (pcs.contains(m % 12)) bassOptions.add(m);
    }
    for (int m = tenorMin; m <= math.min(tenorMax, soprano); m++) {
      if (pcs.contains(m % 12)) tenorOptions.add(m);
    }
    for (int m = altoMin; m <= math.min(altoMax, soprano); m++) {
      if (pcs.contains(m % 12)) altoOptions.add(m);
    }

    final results = <List<int>>[];
    final requiredPcs = pcs.take(2).toSet();

    for (final b in bassOptions) {
      for (final t in tenorOptions) {
        if (t < b) continue;
        for (final a in altoOptions) {
          if (a < t || a > soprano) continue;
          if ((soprano - a) > 12 || (a - t) > 12) continue;
          final presentPcs = {soprano % 12, a % 12, t % 12, b % 12};
          if (!presentPcs.containsAll(requiredPcs)) continue;
          results.add([soprano, a, t, b]);
        }
      }
    }
    return results;
  }

  int _scoreStaticVoicing(List<int> v, _ChordSpec chord) {
    int cost = 0;
    if (v[3] % 12 != chord.rootPc) cost += 25;
    final presentPcs = {v[0] % 12, v[1] % 12, v[2] % 12, v[3] % 12};
    if (chord.pitchClasses.length > 2 &&
        !presentPcs.contains(chord.pitchClasses[2])) {
      cost += 12;
    }
    cost += ((v[0] - v[1]) - (v[1] - v[2])).abs();
    return cost;
  }

  int _scoreTransition({
    required List<int> prev,
    required List<int> curr,
    required _ChordSpec prevChord,
    required _ChordSpec currChord,
    required int tonicPc,
  }) {
    int score = 0;

    // 1. Check all 6 voice pairs for parallel 5ths and parallel 8ves/unisons
    for (int i = 0; i < 4; i++) {
      for (int j = i + 1; j < 4; j++) {
        final d1 = curr[i] - prev[i];
        final d2 = curr[j] - prev[j];
        if (d1 != 0 && d2 != 0 && ((d1 > 0 && d2 > 0) || (d1 < 0 && d2 < 0))) {
          final intPrev = ((prev[i] - prev[j]) % 12 + 12) % 12;
          final intCurr = ((curr[i] - curr[j]) % 12 + 12) % 12;
          if (intPrev == 7 && intCurr == 7) score += 10000;
          if (intPrev == 0 && intCurr == 0) score += 10000;
        }
      }
    }

    // 2. Leading-tone resolution (V / vii° -> I)
    final leadingTonePc = (tonicPc + 11) % 12;
    if (prevChord.isDominant && currChord.rootPc == tonicPc) {
      for (int v = 0; v < 4; v++) {
        if (prev[v] % 12 == leadingTonePc) {
          if (curr[v] - prev[v] == 1) {
            score -= 60;
          } else if (v == 0 || v == 3) {
            score += 200;
          }
        }
      }
    }

    // 3. Contrary motion between Soprano and Bass
    final ds = curr[0] - prev[0];
    final db = curr[3] - prev[3];
    if (ds * db < 0) score -= 10;

    // 4. Smooth voice-leading distance in inner voices + bass
    score += (curr[1] - prev[1]).abs() * 2;
    score += (curr[2] - prev[2]).abs() * 2;
    score += (curr[3] - prev[3]).abs();

    // 5. Prefer root in bass
    if (curr[3] % 12 != currChord.rootPc) score += 15;

    return score;
  }

  VoiceLeadingDiagnostics _evaluateDiagnostics({
    required List<List<int>> sequence,
    required List<_ChordSpec> chords,
    required int tonicPc,
  }) {
    int p5 = 0;
    int p8 = 0;
    int ltRes = 0;
    int rangeViolations = 0;
    int crossings = 0;
    final leadingTonePc = (tonicPc + 11) % 12;

    for (int k = 0; k < sequence.length; k++) {
      final v = sequence[k];
      if (v[0] < sopranoMin || v[0] > sopranoMax) rangeViolations++;
      if (v[1] < altoMin || v[1] > altoMax) rangeViolations++;
      if (v[2] < tenorMin || v[2] > tenorMax) rangeViolations++;
      if (v[3] < bassMin || v[3] > bassMax) rangeViolations++;
      if (!(v[3] <= v[2] && v[2] <= v[1] && v[1] <= v[0])) crossings++;

      if (k > 0) {
        final prev = sequence[k - 1];
        for (int i = 0; i < 4; i++) {
          for (int j = i + 1; j < 4; j++) {
            final d1 = v[i] - prev[i];
            final d2 = v[j] - prev[j];
            if (d1 != 0 &&
                d2 != 0 &&
                ((d1 > 0 && d2 > 0) || (d1 < 0 && d2 < 0))) {
              final intPrev = ((prev[i] - prev[j]) % 12 + 12) % 12;
              final intCurr = ((v[i] - v[j]) % 12 + 12) % 12;
              if (intPrev == 7 && intCurr == 7) p5++;
              if (intPrev == 0 && intCurr == 0) p8++;
            }
          }
        }
        if (chords[k - 1].isDominant && chords[k].rootPc == tonicPc) {
          for (int voice = 0; voice < 4; voice++) {
            if (prev[voice] % 12 == leadingTonePc &&
                v[voice] - prev[voice] == 1) {
              ltRes++;
            }
          }
        }
      }
    }

    return VoiceLeadingDiagnostics(
      parallelFifthsCount: p5,
      parallelOctavesCount: p8,
      leadingToneResolutions: ltRes,
      rangeViolations: rangeViolations,
      voiceCrossings: crossings,
    );
  }

  _ChordSpec _inferChordForMeasure({
    required MeasureEntity measure,
    required int measureIndex,
    required int totalMeasures,
    required int sourceStaff,
    required bool isMinorMode,
  }) {
    final key = theory.Key.fromFifths(
      measure.keySignatureFifths,
      isMinorMode ? theory.KeyMode.minor : theory.KeyMode.major,
    );
    final scale = theory.Scale.fromKey(key);
    final melodyMidi = _extractPrimaryMelodyMidi(measure, sourceStaff);
    final melodyPc = melodyMidi != null
        ? melodyMidi % 12
        : key.tonic.pitchClass;

    final candidateDegrees =
        (totalMeasures >= 2 && measureIndex == totalMeasures - 2)
        ? const [5, 4, 2, 1, 6, 3]
        : const [1, 4, 5, 6, 2, 3];

    int chosenDeg = 1;
    for (final deg in candidateDegrees) {
      final triadPcs = [
        scale.degree(deg).pitchClass,
        scale.degree(deg + 2).pitchClass,
        scale.degree(deg + 4).pitchClass,
      ];
      if (triadPcs.contains(melodyPc)) {
        chosenDeg = deg;
        break;
      }
    }

    final root = scale.degree(chosenDeg);
    final third = scale.degree(chosenDeg + 2);
    final fifth = scale.degree(chosenDeg + 4);
    return _ChordSpec(
      label: root.spn.replaceAll(RegExp(r'-?\d+$'), ''),
      rootPc: root.pitchClass,
      pitchClasses: [root.pitchClass, third.pitchClass, fifth.pitchClass],
      isDominant: chosenDeg == 5 || chosenDeg == 7,
    );
  }

  _ChordSpec _parseChordSpec(String raw, theory.Key key) {
    final trimmed = raw.trim();
    final parsed = theory.ChordSymbol.parse(trimmed);
    final rootPc = parsed.root.pitchClass;
    final pcs = <int>[rootPc];

    switch (parsed.quality) {
      case theory.ChordQuality.major:
        pcs.addAll([(rootPc + 4) % 12, (rootPc + 7) % 12]);
      case theory.ChordQuality.minor:
        pcs.addAll([(rootPc + 3) % 12, (rootPc + 7) % 12]);
      case theory.ChordQuality.diminished:
      case theory.ChordQuality.halfDiminished:
      case theory.ChordQuality.fullyDiminished:
        pcs.addAll([(rootPc + 3) % 12, (rootPc + 6) % 12]);
      case theory.ChordQuality.augmented:
        pcs.addAll([(rootPc + 4) % 12, (rootPc + 8) % 12]);
      case theory.ChordQuality.dominant:
        pcs.addAll([(rootPc + 4) % 12, (rootPc + 7) % 12, (rootPc + 10) % 12]);
      case theory.ChordQuality.minorMajor:
        pcs.addAll([(rootPc + 3) % 12, (rootPc + 7) % 12, (rootPc + 11) % 12]);
      case theory.ChordQuality.suspended4:
        pcs.addAll([(rootPc + 5) % 12, (rootPc + 7) % 12]);
      case theory.ChordQuality.power:
        pcs.add((rootPc + 7) % 12);
    }

    for (final s in parsed.spelledNotes) {
      if (!pcs.contains(s.pitchClass)) {
        pcs.add(s.pitchClass);
      }
    }

    final tonicPc = key.tonic.pitchClass;
    final domPc = (tonicPc + 7) % 12;
    final ltPc = (tonicPc + 11) % 12;
    return _ChordSpec(
      label: trimmed,
      rootPc: rootPc,
      pitchClasses: pcs,
      isDominant:
          rootPc == domPc ||
          rootPc == ltPc ||
          parsed.quality == theory.ChordQuality.dominant,
    );
  }

  int? _extractPrimaryMelodyMidi(MeasureEntity measure, int staff) {
    for (final n in measure.notes) {
      if (n.staff == staff && !n.isRest && n.noteName.isNotEmpty) {
        final midi = theory.PitchConverter.tryNoteNameToMidi(n.noteName);
        if (midi != null && midi >= 0) return midi;
      }
    }
    return null;
  }

  int _clampToRange(int midi, int minMidi, int maxMidi) {
    var m = midi;
    while (m < minMidi) {
      m += 12;
    }
    while (m > maxMidi) {
      m -= 12;
    }
    return m.clamp(minMidi, maxMidi);
  }

  String _clampNoteNameToRange(String noteName, int minMidi, int maxMidi) {
    final midi = theory.PitchConverter.tryNoteNameToMidi(noteName);
    if (midi == null) return noteName;
    final clamped = _clampToRange(midi, minMidi, maxMidi);
    if (clamped == midi) return noteName;
    return _midiToNoteName(clamped);
  }

  String _midiToNoteName(int midi) {
    return theory.PitchConverter.midiToSpn(midi);
  }
}
