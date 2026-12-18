/// Instrument string-tuning profile for synchronized guitar/bass tablature.
class TabInstrumentProfile {
  final String id;
  final String name;
  final List<int> openStringMidiNotes; // Ordered lowest string (0) to highest.
  final int maxFret;

  const TabInstrumentProfile({
    required this.id,
    required this.name,
    required this.openStringMidiNotes,
    this.maxFret = 24,
  });

  int get stringCount => openStringMidiNotes.length;

  static const TabInstrumentProfile guitarStandard = TabInstrumentProfile(
    id: 'guitar_standard',
    name: 'Guitarra 6c (E2-A2-D3-G3-B3-E4)',
    openStringMidiNotes: [40, 45, 50, 55, 59, 64],
  );

  static const TabInstrumentProfile guitarDropD = TabInstrumentProfile(
    id: 'guitar_drop_d',
    name: 'Guitarra Drop D (D2-A2-D3-G3-B3-E4)',
    openStringMidiNotes: [38, 45, 50, 55, 59, 64],
  );

  static const TabInstrumentProfile bass4Standard = TabInstrumentProfile(
    id: 'bass_4_standard',
    name: 'Bajo 4c (E1-A1-D2-G2)',
    openStringMidiNotes: [28, 33, 38, 43],
  );

  static const TabInstrumentProfile bass5Standard = TabInstrumentProfile(
    id: 'bass_5_standard',
    name: 'Bajo 5c (B0-E1-A1-D2-G2)',
    openStringMidiNotes: [23, 28, 33, 38, 43],
  );
}

/// A single playable (string, fret) assignment synchronized with a staff note.
class TablaturePosition {
  final String noteId;
  final int midiNote;
  final int stringIndex;
  final int fret;
  final bool isManuallyEdited;

  const TablaturePosition({
    required this.noteId,
    required this.midiNote,
    required this.stringIndex,
    required this.fret,
    this.isManuallyEdited = false,
  });

  TablaturePosition copyWith({
    int? stringIndex,
    int? fret,
    bool? isManuallyEdited,
  }) {
    return TablaturePosition(
      noteId: noteId,
      midiNote: midiNote,
      stringIndex: stringIndex ?? this.stringIndex,
      fret: fret ?? this.fret,
      isManuallyEdited: isManuallyEdited ?? this.isManuallyEdited,
    );
  }
}

/// Input note descriptor for ergonomic tablature calculation.
class TabNoteInput {
  final String noteId;
  final int midiNote;

  const TabNoteInput({required this.noteId, required this.midiNote});
}

/// Pure Viterbi / dynamic-programming ergonomic fingering solver for guitar and bass.
abstract final class TablatureErgonomicEngine {
  /// Returns all valid `(stringIndex, fret)` candidates for [midiNote].
  static List<({int stringIndex, int fret})> candidatesForMidi(
    int midiNote,
    TabInstrumentProfile profile,
  ) {
    final result = <({int stringIndex, int fret})>[];
    for (int s = 0; s < profile.stringCount; s++) {
      final fret = midiNote - profile.openStringMidiNotes[s];
      if (fret >= 0 && fret <= profile.maxFret) {
        result.add((stringIndex: s, fret: fret));
      }
    }
    return result;
  }

  /// Computes ergonomic `(stringIndex, fret)` assignments minimizing hand shifts
  /// and fret stretch across [notes]. Unplayable notes clamp to nearest string.
  static List<TablaturePosition> computeErgonomicTab(
    List<TabNoteInput> notes,
    TabInstrumentProfile profile,
  ) {
    if (notes.isEmpty) return const [];

    final allCandidates = <List<({int stringIndex, int fret})>>[];
    for (final note in notes) {
      final cands = candidatesForMidi(note.midiNote, profile);
      if (cands.isEmpty) {
        // Clamp to closest string if pitch is slightly out of instrument range.
        final s = note.midiNote < profile.openStringMidiNotes.first
            ? 0
            : profile.stringCount - 1;
        final clampedFret = (note.midiNote - profile.openStringMidiNotes[s])
            .clamp(0, profile.maxFret);
        allCandidates.add([(stringIndex: s, fret: clampedFret)]);
      } else {
        allCandidates.add(cands);
      }
    }

    final n = notes.length;
    final dpCost = List<List<double>>.generate(
      n,
      (i) => List<double>.filled(allCandidates[i].length, double.infinity),
    );
    final backPtr = List<List<int>>.generate(
      n,
      (i) => List<int>.filled(allCandidates[i].length, 0),
    );

    for (int k = 0; k < allCandidates[0].length; k++) {
      dpCost[0][k] = _unaryCost(allCandidates[0][k].fret);
    }

    for (int i = 1; i < n; i++) {
      for (int k = 0; k < allCandidates[i].length; k++) {
        final curr = allCandidates[i][k];
        final unary = _unaryCost(curr.fret);
        double best = double.infinity;
        int bestPrev = 0;
        for (int p = 0; p < allCandidates[i - 1].length; p++) {
          final prev = allCandidates[i - 1][p];
          final cost = dpCost[i - 1][p] + unary + _transitionCost(prev, curr);
          if (cost < best) {
            best = cost;
            bestPrev = p;
          }
        }
        dpCost[i][k] = best;
        backPtr[i][k] = bestPrev;
      }
    }

    int bestLast = 0;
    double bestTotal = double.infinity;
    for (int k = 0; k < allCandidates[n - 1].length; k++) {
      if (dpCost[n - 1][k] < bestTotal) {
        bestTotal = dpCost[n - 1][k];
        bestLast = k;
      }
    }

    final chosen = List<({int stringIndex, int fret})>.filled(
      n,
      allCandidates[n - 1][bestLast],
    );
    int idx = bestLast;
    for (int i = n - 1; i >= 0; i--) {
      chosen[i] = allCandidates[i][idx];
      idx = backPtr[i][idx];
    }

    return List<TablaturePosition>.generate(
      n,
      (i) => TablaturePosition(
        noteId: notes[i].noteId,
        midiNote: notes[i].midiNote,
        stringIndex: chosen[i].stringIndex,
        fret: chosen[i].fret,
      ),
      growable: false,
    );
  }

  /// Manually moves note at [noteIndex] to [targetStringIndex] if the pitch
  /// fits within `[0, profile.maxFret]`. Returns `null` if invalid.
  static List<TablaturePosition>? moveNoteToString(
    List<TablaturePosition> currentTab, {
    required int noteIndex,
    required int targetStringIndex,
    required TabInstrumentProfile profile,
  }) {
    if (noteIndex < 0 || noteIndex >= currentTab.length) return null;
    if (targetStringIndex < 0 || targetStringIndex >= profile.stringCount) {
      return null;
    }
    final pos = currentTab[noteIndex];
    final newFret =
        pos.midiNote - profile.openStringMidiNotes[targetStringIndex];
    if (newFret < 0 || newFret > profile.maxFret) {
      return null;
    }
    final updated = List<TablaturePosition>.from(currentTab);
    updated[noteIndex] = pos.copyWith(
      stringIndex: targetStringIndex,
      fret: newFret,
      isManuallyEdited: true,
    );
    return updated;
  }

  /// Cycles note at [noteIndex] to the next playable string for that pitch.
  static List<TablaturePosition> cycleNoteString(
    List<TablaturePosition> currentTab, {
    required int noteIndex,
    required TabInstrumentProfile profile,
  }) {
    if (noteIndex < 0 || noteIndex >= currentTab.length) return currentTab;
    final pos = currentTab[noteIndex];
    final cands = candidatesForMidi(pos.midiNote, profile);
    if (cands.length <= 1) return currentTab;
    final currentIdx = cands.indexWhere(
      (c) => c.stringIndex == pos.stringIndex,
    );
    final next = cands[(currentIdx + 1) % cands.length];
    return moveNoteToString(
          currentTab,
          noteIndex: noteIndex,
          targetStringIndex: next.stringIndex,
          profile: profile,
        ) ??
        currentTab;
  }

  static double _unaryCost(int fret) {
    if (fret == 0) return 0.1;
    return 0.5 + (fret * 0.35);
  }

  static double _transitionCost(
    ({int stringIndex, int fret}) prev,
    ({int stringIndex, int fret}) curr,
  ) {
    if (prev.fret == 0 || curr.fret == 0) {
      return (prev.stringIndex - curr.stringIndex).abs() * 0.4;
    }
    final fretDiff = (curr.fret - prev.fret).abs();
    final stretchPenalty = fretDiff > 4 ? (fretDiff - 4) * 5.0 : fretDiff * 1.1;
    final stringPenalty = (curr.stringIndex - prev.stringIndex).abs() * 0.5;
    return stretchPenalty + stringPenalty;
  }
}
