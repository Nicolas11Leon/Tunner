import '../../../core/music_domain/song_package_entity.dart';

/// Tipo de estudio técnico o patrón interválico a generar.
enum ExerciseType {
  majorScale("Escala Mayor"),
  naturalMinorScale("Escala Menor Natural"),
  harmonicMinorScale("Escala Menor Armónica"),
  melodicMinorScale("Escala Menor Melódica"),
  pentatonicScale("Escala Pentatónica"),
  majorArpeggio("Arpegio Mayor"),
  minorArpeggio("Arpegio Menor"),
  thirdsIntervals("Intervalos de Terceras"),
  longTones("Notas Largas (Afinación)");

  final String displayName;
  const ExerciseType(this.displayName);
}

/// Figura rítmica base para el ejercicio.
enum ExerciseRhythm {
  quarter("Negras (1 pulso)", 4),
  eighth("Corcheas (1/2 pulso)", 2),
  sixteenth("Semicorcheas (1/4 pulso)", 1),
  half("Blancas (2 pulsos)", 8),
  whole("Redondas (4 pulsos)", 16);

  final String displayName;
  final int ticks;
  const ExerciseRhythm(this.displayName, this.ticks);
}

/// Contrato de dominio puro para generadores algorítmicos de ejercicios
/// técnicos, escalas, arpegios y estudios de afinación.
abstract class IExerciseGenerator {
  SongPackage generate({
    required String rootNote,
    required ExerciseType type,
    ExerciseRhythm rhythm = ExerciseRhythm.quarter,
    int bpm = 80,
  });
}
