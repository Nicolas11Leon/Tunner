import '../../../core/domain/theory/theory.dart';

class NoteEntity {
  final String name;
  final double frequency;
  final double cents; // Desviación precisa de -50 a +50
  final int midiNumber;

  NoteEntity({
    required this.name,
    required this.frequency,
    required this.cents,
    this.midiNumber = 69,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'englishName': toEnglishName(),
    'solfegeName': toSolfegeName(),
    'frequency': frequency,
    'cents': cents,
    'midiNumber': midiNumber,
  };

  factory NoteEntity.fromJson(Map<String, dynamic> json) => NoteEntity(
    name: json['name'] as String? ?? '--',
    frequency: (json['frequency'] as num?)?.toDouble() ?? 0.0,
    cents: (json['cents'] as num?)?.toDouble() ?? 0.0,
    midiNumber: (json['midiNumber'] as num?)?.toInt() ?? 69,
  );

  static NoteEntity fromFrequency(double freq, {double a4Ref = 440.0}) {
    if (freq <= 0 || freq.isNaN || freq.isInfinite) {
      return NoteEntity(name: "--", frequency: 0.0, cents: 0.0, midiNumber: 0);
    }

    final double safeRef = (a4Ref <= 0 || a4Ref.isNaN || a4Ref.isInfinite)
        ? 440.0
        : a4Ref;
    final double continuousMidi = PitchConverter.frequencyToContinuousMidi(
      freq,
      a4: safeRef,
    );
    final int roundedMidi = continuousMidi.round();
    final double centsDeviation =
        (continuousMidi - roundedMidi) * PitchConverter.centsPerSemitone;

    final String noteName;
    if (roundedMidi >= SpelledPitch.minMidi &&
        roundedMidi <= SpelledPitch.maxMidi) {
      noteName = PitchConverter.midiToSolfege(roundedMidi);
    } else {
      const notes = [
        'Do',
        'Do#',
        'Re',
        'Re#',
        'Mi',
        'Fa',
        'Fa#',
        'Sol',
        'Sol#',
        'La',
        'La#',
        'Si',
      ];
      final semitone = ((roundedMidi % 12) + 12) % 12;
      final octave = (roundedMidi / 12).floor() - 1;
      noteName = '${notes[semitone]}$octave';
    }

    return NoteEntity(
      name: noteName,
      frequency: freq,
      cents: centsDeviation,
      midiNumber: roundedMidi,
    );
  }

  /// Resolucion cromatica delegada en [PitchConverter] para solfeo, SPN y aleman.
  static int? parseNoteIndex(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return null;
    final parsed = PitchConverter.tryParse('${trimmed}4');
    return parsed?.pitchClass;
  }

  /// Retorna la representación anglosajona de la nota (ej: "A4", "C#3", "Bb5").
  String toEnglishName() {
    if (name == '--') return '--';
    final parsed = PitchConverter.tryParse(name);
    if (parsed == null) return name;
    const englishNotes = [
      'C',
      'C#',
      'D',
      'Eb',
      'E',
      'F',
      'F#',
      'G',
      'Ab',
      'A',
      'Bb',
      'B',
    ];
    return '${englishNotes[parsed.pitchClass]}${parsed.octave}';
  }

  /// Retorna la representación silábica latina de la nota (ej: "La4", "Do#3", "Sib5").
  String toSolfegeName() {
    if (name == '--') return '--';
    final parsed = PitchConverter.tryParse(name);
    if (parsed == null) return name;
    const solfegeNotes = [
      'Do',
      'Do#',
      'Re',
      'Mib',
      'Mi',
      'Fa',
      'Fa#',
      'Sol',
      'Sol#',
      'La',
      'Sib',
      'Si',
    ];
    return '${solfegeNotes[parsed.pitchClass]}${parsed.octave}';
  }

  /// Calcula la frecuencia matemática teórica (en Hz) para un nombre de nota dado
  /// delegando en [PitchConverter] y [SpelledPitch].
  static double frequencyForNote(
    String noteWithNameAndOctave, {
    double a4Ref = 440.0,
  }) {
    final parsed = PitchConverter.tryParse(
      noteWithNameAndOctave,
      defaultOctave: null,
    );
    if (parsed == null) return 0.0;
    final safeRef = (a4Ref <= 0 || a4Ref.isNaN || a4Ref.isInfinite)
        ? 440.0
        : a4Ref;
    return parsed.frequency(a4: safeRef);
  }
}
