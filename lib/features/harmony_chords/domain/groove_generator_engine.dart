import 'dart:math' as math;

import '../../../core/domain/theory/theory.dart' as theory;
import 'package:tunner/core/music_domain/score_tree.dart';

/// Estilos de groove rítmico-armónico soportados por [GrooveGeneratorEngine].
enum GrooveStyle {
  rootFifth('root_fifth'),
  walking('walking'),
  rock8('rock_8'),
  bossa('bossa'),
  waltz('waltz');

  final String wireName;
  const GrooveStyle(this.wireName);

  static GrooveStyle? tryParse(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in GrooveStyle.values) {
      if (value.wireName == normalized ||
          value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return null;
  }
}

/// Resultado de [GrooveGeneratorEngine.generate].
class GrooveResult {
  final GrooveStyle style;
  final List<MeasureEntity> bassMeasures;
  final List<MeasureEntity> drumMeasures;
  final List<String> chordProgression;
  final int drumMidiChannel;
  final int bassMidiProgram;

  const GrooveResult({
    required this.style,
    required this.bassMeasures,
    required this.drumMeasures,
    required this.chordProgression,
    this.drumMidiChannel = 10,
    this.bassMidiProgram = 33,
  });
}

/// Motor puro en Dart para generación de líneas de bajo y patrones de batería
/// General MIDI (canal 10).
class GrooveGeneratorEngine {
  // General MIDI Percussion Map (Channel 10 / 0-based 9)
  static const int gmKick = 36; // Bass Drum 1 (C2)
  static const int gmSideStick = 37; // Side Stick (C#2)
  static const int gmSnare = 38; // Acoustic Snare (D2)
  static const int gmClosedHiHat = 42; // Closed Hi-Hat (F#2)
  static const int gmPedalHiHat = 44; // Pedal Hi-Hat (G#2)
  static const int gmRide = 51; // Ride Cymbal 1 (D#3)

  static const int bassMinMidi = 36; // C2
  static const int bassMaxMidi = 55; // G3

  const GrooveGeneratorEngine();

  /// Genera pistas de bajo y batería GM para [measureCount] compases con
  /// [timeSignature] y progresión opcional [chords].
  GrooveResult generate({
    required GrooveStyle style,
    required List<MeasureEntity> templateMeasures,
    List<String>? chords,
    int bassStaff = 2,
    int drumStaff = 3,
  }) {
    final bassMeasures = <MeasureEntity>[];
    final drumMeasures = <MeasureEntity>[];
    final usedChords = <String>[];

    for (int i = 0; i < templateMeasures.length; i++) {
      final tm = templateMeasures[i];
      final rawChord = (chords != null && chords.isNotEmpty)
          ? chords[i % chords.length]
          : _defaultChordSymbol(tm.keySignatureFifths);
      usedChords.add(rawChord);

      final parsed = theory.ChordSymbol.parse(rawChord);
      final rootPc = parsed.root.pitchClass;
      final thirdPc = parsed.spelledNotes.length > 1
          ? parsed.spelledNotes[1].pitchClass
          : (rootPc + 4) % 12;
      final fifthPc = parsed.spelledNotes.length > 2
          ? parsed.spelledNotes[2].pitchClass
          : (rootPc + 7) % 12;

      final nextRawChord = (chords != null && chords.isNotEmpty)
          ? chords[(i + 1) % chords.length]
          : rawChord;
      final nextRootPc = theory.ChordSymbol.parse(nextRawChord).root.pitchClass;

      final bassNotes = _buildBassMeasure(
        style: style,
        timeSignature: tm.timeSignature,
        rootPc: rootPc,
        thirdPc: thirdPc,
        fifthPc: fifthPc,
        nextRootPc: nextRootPc,
        staff: bassStaff,
      );
      final drumNotes = _buildDrumMeasure(
        style: style,
        timeSignature: tm.timeSignature,
        staff: drumStaff,
      );

      bassMeasures.add(tm.copyWith(notes: bassNotes));
      drumMeasures.add(tm.copyWith(notes: drumNotes));
    }

    return GrooveResult(
      style: style,
      bassMeasures: bassMeasures,
      drumMeasures: drumMeasures,
      chordProgression: usedChords,
      drumMidiChannel: 10,
      bassMidiProgram: style == GrooveStyle.walking ? 32 : 33,
    );
  }

  int _computeBeatTicks(TimeSignature timeSignature, int totalTicks) {
    return (totalTicks ~/ timeSignature.numerator).clamp(1, totalTicks);
  }

  List<HierarchicalNote> _buildBassMeasure({
    required GrooveStyle style,
    required TimeSignature timeSignature,
    required int rootPc,
    required int thirdPc,
    required int fifthPc,
    required int nextRootPc,
    required int staff,
  }) {
    final totalTicks = timeSignature.totalTicks;
    final int beatTicks = _computeBeatTicks(timeSignature, totalTicks);
    final rootMidi = _toBassMidi(rootPc);
    final thirdMidi = _toBassMidi(thirdPc);
    final fifthMidi = _toBassMidi(fifthPc);
    final approachMidi = _toBassMidi((nextRootPc + 11) % 12);

    final notes = <HierarchicalNote>[];
    switch (style) {
      case GrooveStyle.rootFifth:
        final half = (totalTicks ~/ 2).clamp(1, totalTicks);
        notes.add(
          _bassNote(startTick: 0, dur: half, midi: rootMidi, staff: staff),
        );
        if (totalTicks - half > 0) {
          notes.add(
            _bassNote(
              startTick: half,
              dur: totalTicks - half,
              midi: fifthMidi,
              staff: staff,
            ),
          );
        }
      case GrooveStyle.walking:
        final pitches = [rootMidi, thirdMidi, fifthMidi, approachMidi];
        int idx = 0;
        for (int t = 0; t < totalTicks; t += beatTicks) {
          final dur = math.min(beatTicks, totalTicks - t);
          notes.add(
            _bassNote(
              startTick: t,
              dur: dur,
              midi: pitches[idx % pitches.length],
              staff: staff,
            ),
          );
          idx++;
        }
      case GrooveStyle.rock8:
        final eighth = (beatTicks ~/ 2).clamp(1, totalTicks);
        int idx = 0;
        for (int t = 0; t < totalTicks; t += eighth) {
          final dur = math.min(eighth, totalTicks - t);
          final midi = (idx % 4 == 2) ? fifthMidi : rootMidi;
          notes.add(
            _bassNote(startTick: t, dur: dur, midi: midi, staff: staff),
          );
          idx++;
        }
      case GrooveStyle.bossa:
        final dottedQuarter = (beatTicks + (beatTicks ~/ 2)).clamp(
          1,
          totalTicks,
        );
        final eighth = (beatTicks ~/ 2).clamp(1, totalTicks);
        notes.add(
          _bassNote(
            startTick: 0,
            dur: dottedQuarter,
            midi: rootMidi,
            staff: staff,
          ),
        );
        if (dottedQuarter < totalTicks) {
          final rem = totalTicks - dottedQuarter;
          final d2 = math.min(eighth, rem);
          notes.add(
            _bassNote(
              startTick: dottedQuarter,
              dur: d2,
              midi: fifthMidi,
              staff: staff,
            ),
          );
          final nextTick = dottedQuarter + d2;
          if (nextTick < totalTicks) {
            notes.add(
              _bassNote(
                startTick: nextTick,
                dur: totalTicks - nextTick,
                midi: fifthMidi,
                staff: staff,
              ),
            );
          }
        }
      case GrooveStyle.waltz:
        notes.add(
          _bassNote(startTick: 0, dur: beatTicks, midi: rootMidi, staff: staff),
        );
        for (int t = beatTicks; t < totalTicks; t += beatTicks) {
          final dur = math.min(beatTicks, totalTicks - t);
          notes.add(
            _bassNote(startTick: t, dur: dur, midi: fifthMidi, staff: staff),
          );
        }
    }
    return notes;
  }

  List<HierarchicalNote> _buildDrumMeasure({
    required GrooveStyle style,
    required TimeSignature timeSignature,
    required int staff,
  }) {
    final totalTicks = timeSignature.totalTicks;
    final int beatTicks = _computeBeatTicks(timeSignature, totalTicks);
    final int eighth = (beatTicks ~/ 2).clamp(1, totalTicks);
    final notes = <HierarchicalNote>[];

    switch (style) {
      case GrooveStyle.rootFifth:
        int beat = 0;
        for (int t = 0; t < totalTicks; t += beatTicks) {
          final dur = math.min(beatTicks, totalTicks - t);
          notes.add(_drumNote(t, dur, gmClosedHiHat, staff));
          if (beat % 2 == 0) {
            notes.add(_drumNote(t, dur, gmKick, staff));
          } else {
            notes.add(_drumNote(t, dur, gmSnare, staff));
          }
          beat++;
        }
      case GrooveStyle.walking:
        int beat = 0;
        for (int t = 0; t < totalTicks; t += beatTicks) {
          final dur = math.min(beatTicks, totalTicks - t);
          notes.add(_drumNote(t, dur, gmRide, staff));
          if (beat % 2 == 1) {
            notes.add(_drumNote(t, dur, gmPedalHiHat, staff));
          } else {
            notes.add(_drumNote(t, dur, gmKick, staff));
          }
          beat++;
        }
      case GrooveStyle.rock8:
        for (int t = 0; t < totalTicks; t += eighth) {
          final dur = math.min(eighth, totalTicks - t);
          notes.add(_drumNote(t, dur, gmClosedHiHat, staff));
        }
        int beat = 0;
        for (int t = 0; t < totalTicks; t += beatTicks) {
          final dur = math.min(beatTicks, totalTicks - t);
          notes.add(_drumNote(t, dur, beat % 2 == 0 ? gmKick : gmSnare, staff));
          beat++;
        }
      case GrooveStyle.bossa:
        for (int t = 0; t < totalTicks; t += eighth) {
          final dur = math.min(eighth, totalTicks - t);
          notes.add(_drumNote(t, dur, gmClosedHiHat, staff));
        }
        // Bossa surdo (kick) on 1 & 3 and clave side-stick on 1, 2&, 4
        notes.add(_drumNote(0, beatTicks, gmKick, staff));
        notes.add(_drumNote(0, eighth, gmSideStick, staff));
        if (beatTicks + eighth < totalTicks) {
          notes.add(_drumNote(beatTicks + eighth, eighth, gmSideStick, staff));
        }
        if (beatTicks * 2 < totalTicks) {
          notes.add(_drumNote(beatTicks * 2, beatTicks, gmKick, staff));
        }
        if (beatTicks * 3 < totalTicks) {
          notes.add(_drumNote(beatTicks * 3, eighth, gmSideStick, staff));
        }
      case GrooveStyle.waltz:
        int beat = 0;
        for (int t = 0; t < totalTicks; t += beatTicks) {
          final dur = math.min(beatTicks, totalTicks - t);
          if (beat == 0) {
            notes.add(_drumNote(t, dur, gmKick, staff));
          } else {
            notes.add(_drumNote(t, dur, gmClosedHiHat, staff));
            notes.add(_drumNote(t, dur, gmSnare, staff));
          }
          beat++;
        }
    }
    return notes;
  }

  HierarchicalNote _bassNote({
    required int startTick,
    required int dur,
    required int midi,
    required int staff,
  }) {
    return HierarchicalNote.note(
      startTick: startTick,
      durationTicks: dur,
      noteName: theory.PitchConverter.midiToSpn(midi),
      staff: staff,
      voice: 1,
    );
  }

  HierarchicalNote _drumNote(int startTick, int dur, int gmMidi, int staff) {
    return HierarchicalNote.note(
      startTick: startTick,
      durationTicks: dur,
      noteName: theory.PitchConverter.midiToSpn(gmMidi),
      staff: staff,
      voice: 1,
    );
  }

  int _toBassMidi(int pitchClass) {
    var m = 36 + pitchClass;
    while (m < bassMinMidi) {
      m += 12;
    }
    while (m > bassMaxMidi) {
      m -= 12;
    }
    return m;
  }

  String _defaultChordSymbol(int fifths) {
    final key = theory.Key.fromFifths(fifths, theory.KeyMode.major);
    return key.tonic.spn.replaceAll(RegExp(r'-?\d+$'), '');
  }
}
