import 'package:tunner/core/music_domain/score_tree.dart';

/// Quick rhythmic durations mapped to QWERTY keys (Dorico/MuseScore style).
enum QuickInputDuration {
  whole(16, '1', 'Redonda'),
  half(8, '2', 'Blanca'),
  quarter(4, '3', 'Negra'),
  eighth(2, '4', 'Corchea'),
  sixteenth(1, '5', 'Semicorchea');

  final int legacyTicks;
  final String shortcutKey;
  final String label;

  const QuickInputDuration(this.legacyTicks, this.shortcutKey, this.label);
}

/// Stateful pure-Dart session for rapid QWERTY + USB MIDI note entry.
class ScoreQuickNoteInputSession {
  QuickInputDuration activeDuration;
  bool dotted;
  int activeOctave;
  int accidentalOffset; // -1 flat, 0 natural, +1 sharp
  int cursorTick;

  ScoreQuickNoteInputSession({
    this.activeDuration = QuickInputDuration.quarter,
    this.dotted = false,
    this.activeOctave = 4,
    this.accidentalOffset = 0,
    this.cursorTick = 0,
  });

  int get effectiveTicks {
    final base = activeDuration.legacyTicks;
    if (!dotted) return base;
    return base + (base ~/ 2);
  }

  /// Processes a single-character QWERTY key label (case-insensitive) and returns
  /// a newly created [HierarchicalNote] if the key triggered note/rest insertion,
  /// or `null` if it updated duration/octave/accidental state.
  HierarchicalNote? handleQwertyKey(String keyLabel) {
    final key = keyLabel.trim().toLowerCase();
    if (key.isEmpty) return null;

    // 1. Duration shortcuts 1..5 & dot
    switch (key) {
      case '1':
        activeDuration = QuickInputDuration.whole;
        return null;
      case '2':
        activeDuration = QuickInputDuration.half;
        return null;
      case '3':
        activeDuration = QuickInputDuration.quarter;
        return null;
      case '4':
        activeDuration = QuickInputDuration.eighth;
        return null;
      case '5':
        activeDuration = QuickInputDuration.sixteenth;
        return null;
      case '.':
        dotted = !dotted;
        return null;
      case 'arrowup':
      case '+':
        activeOctave = (activeOctave + 1).clamp(1, 7);
        return null;
      case 'arrowdown':
      case '-':
        activeOctave = (activeOctave - 1).clamp(1, 7);
        return null;
      case '#':
      case 's':
        accidentalOffset = 1;
        return null;
      case 'n':
        accidentalOffset = 0;
        return null;
      case '0':
      case 'r':
        final rest = HierarchicalNote.rest(
          startTick: cursorTick,
          durationTicks: effectiveTicks,
        );
        cursorTick += effectiveTicks;
        return rest;
    }

    // 2. Pitch letter entry A..G (plus 'b' accidental toggle if uppercase B not specified?
    // Keep 'b' as pitch B4, 'f' as F4, and 'x' as flat toggle for unambiguous QWERTY entry).
    if (key == 'x') {
      accidentalOffset = -1;
      return null;
    }

    const letterToSemitone = <String, int>{
      'c': 0,
      'd': 2,
      'e': 4,
      'f': 5,
      'g': 7,
      'a': 9,
      'b': 11,
    };

    final semitone = letterToSemitone[key];
    if (semitone == null) return null;

    final midi = ((activeOctave + 1) * 12 + semitone + accidentalOffset).clamp(
      0,
      127,
    );
    return handleMidiNoteOn(midi);
  }

  static const List<String> _chromaticNames = [
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];

  /// Inserts a note directly from a connected MIDI keyboard controller at [cursorTick]
  /// and advances the cursor by [effectiveTicks].
  HierarchicalNote handleMidiNoteOn(int midiNote, {int velocity = 96}) {
    final safeMidi = midiNote.clamp(0, 127);
    final noteName = '${_chromaticNames[safeMidi % 12]}${(safeMidi ~/ 12) - 1}';
    final note = HierarchicalNote.note(
      startTick: cursorTick,
      durationTicks: effectiveTicks,
      noteName: noteName,
      velocity: velocity.clamp(1, 127),
      midiPitch: safeMidi,
    );
    cursorTick += effectiveTicks;
    return note;
  }
}
