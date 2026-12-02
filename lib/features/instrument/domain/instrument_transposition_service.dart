import '../../../core/domain/theory/theory.dart';
import 'i_instrument_transposition_service.dart';
import 'instrument_profile_entity.dart';

/// Implementación canónica del servicio de transposición musical por instrumento.
/// Delega la conversion nota-MIDI-frecuencia en [PitchConverter].
class InstrumentTranspositionService
    implements IInstrumentTranspositionService {
  const InstrumentTranspositionService();

  /// Convierte un nombre de nota en notacion solfeo, anglosajona o alemana
  /// a su numero MIDI [0, 127].
  int? noteNameToMidi(String note) => _noteNameToMidi(note);

  int? _noteNameToMidi(String note) => PitchConverter.tryNoteNameToMidi(note);

  String _midiToNoteName(int midi, {bool useScientificNotation = false}) {
    if (midi >= SpelledPitch.minMidi && midi <= SpelledPitch.maxMidi) {
      return useScientificNotation
          ? PitchConverter.midiToSpn(midi)
          : PitchConverter.midiToSolfege(midi);
    }
    const solfegeScale = [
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
    const scientificScale = [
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
    final noteIndex = ((midi % 12) + 12) % 12;
    final octave = (midi / 12.0).floor() - 1;
    final scale = useScientificNotation ? scientificScale : solfegeScale;
    return '${scale[noteIndex]}$octave';
  }

  static Interval _intervalFromSemitones(int semitones) {
    if (semitones == 0) return Interval.unison;
    final sign = semitones < 0 ? -1 : 1;
    final absSemi = semitones.abs();
    final octaves = absSemi ~/ 12;
    final rem = absSemi % 12;
    const baseSteps = <int, int>{
      0: 0,
      1: 1,
      2: 1,
      3: 2,
      4: 2,
      5: 3,
      6: 3,
      7: 4,
      8: 5,
      9: 5,
      10: 6,
      11: 6,
    };
    final steps = (octaves * 7) + (baseSteps[rem] ?? 0);
    return Interval(sign * steps, semitones);
  }

  @override
  String getSoundingNote(
    String writtenNote,
    InstrumentProfileEntity instrument, {
    bool useScientificNotation = false,
  }) {
    final sp = SpelledPitch.tryParse(writtenNote);
    if (sp != null) {
      if (instrument.transpositionSemitones == 0 &&
          ((sp.step == PitchStep.c && sp.alter == -1) ||
              (sp.step == PitchStep.b && sp.alter == 1) ||
              (sp.step == PitchStep.e && sp.alter == 1) ||
              (sp.step == PitchStep.f && sp.alter == -1))) {
        return _midiToNoteName(
          sp.midi,
          useScientificNotation: useScientificNotation,
        );
      }
      final interval = _intervalFromSemitones(
        instrument.transpositionSemitones,
      );
      final transposed = sp.transpose(interval);
      return useScientificNotation ? transposed.spn : transposed.toSolfege();
    }
    final midi = _noteNameToMidi(writtenNote);
    if (midi == null) return writtenNote;

    final soundingMidi = midi + instrument.transpositionSemitones;
    return _midiToNoteName(
      soundingMidi,
      useScientificNotation: useScientificNotation,
    );
  }

  @override
  double getSoundingFrequency(
    String writtenNote,
    InstrumentProfileEntity instrument, {
    double a4Ref = 440.0,
  }) {
    final midi = _noteNameToMidi(writtenNote);
    if (midi == null) return 0.0;

    final soundingMidi = midi + instrument.transpositionSemitones;
    return PitchConverter.midiToFrequency(soundingMidi, a4: a4Ref);
  }

  @override
  String getWrittenNote(
    String soundingNote,
    InstrumentProfileEntity instrument, {
    bool useScientificNotation = false,
  }) {
    final midi = _noteNameToMidi(soundingNote);
    if (midi == null) return soundingNote;

    final writtenMidi = midi - instrument.transpositionSemitones;
    return _midiToNoteName(
      writtenMidi,
      useScientificNotation: useScientificNotation,
    );
  }
}
