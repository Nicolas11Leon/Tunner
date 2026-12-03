import 'ear_training_exercise.dart';
import 'musical_interval.dart';

/// Configuración de la sesión de entrenamiento auditivo.
class EarTrainingConfig {
  /// Lista de intervalos habilitados en la práctica.
  final List<MusicalInterval> activeIntervals;

  /// Si es true, el ejercicio se genera únicamente en sentido ascendente.
  /// Si es false, se alterna aleatoriamente entre ascendente y descendente.
  final bool onlyAscending;

  /// Si es true, calcula las frecuencias según afinación justa en lugar de temperada.
  final bool useJustIntonation;

  /// Rango de frecuencias base permitidas en Hz (por defecto A3=220 Hz a A4=440 Hz).
  final double minBaseFrequencyHz;
  final double maxBaseFrequencyHz;

  const EarTrainingConfig({
    this.activeIntervals = const [
      MusicalInterval.unison,
      MusicalInterval.minorSecond,
      MusicalInterval.majorSecond,
      MusicalInterval.minorThird,
      MusicalInterval.majorThird,
      MusicalInterval.perfectFourth,
      MusicalInterval.tritone,
      MusicalInterval.perfectFifth,
      MusicalInterval.minorSixth,
      MusicalInterval.majorSixth,
      MusicalInterval.minorSeventh,
      MusicalInterval.majorSeventh,
      MusicalInterval.perfectOctave,
    ],
    this.onlyAscending = true,
    this.useJustIntonation = false,
    this.minBaseFrequencyHz = 220.0,
    this.maxBaseFrequencyHz = 440.0,
  });

  /// Configuración básica para principiantes (Unísono, 3ª Mayor, 4ª Justa, 5ª Justa, 8ª Justa).
  factory EarTrainingConfig.beginner() {
    return const EarTrainingConfig(
      activeIntervals: [
        MusicalInterval.unison,
        MusicalInterval.majorThird,
        MusicalInterval.perfectFourth,
        MusicalInterval.perfectFifth,
        MusicalInterval.perfectOctave,
      ],
      onlyAscending: true,
      useJustIntonation: false,
    );
  }
}

/// Contrato de dominio puro para motores de entrenamiento auditivo
/// y discriminación de intervalos a ciegas.
abstract class IEarTrainerEngine {
  EarTrainingConfig get config;
  set config(EarTrainingConfig value);

  EarTrainingQuestion? get currentQuestion;
  int get totalQuestionsAnswered;
  int get correctAnswersCount;
  int get currentStreak;
  int get bestStreak;
  int get totalScore;
  List<EarTrainingAnswerResult> get history;

  double get accuracyPercentage;
  double get averageCentsDeviation;
  double get averageResponseTimeMs;

  EarTrainingQuestion generateNextQuestion();

  EarTrainingAnswerResult submitIntervalChoice(
    MusicalInterval selected, {
    int responseTimeMs = 1200,
    double centsDeviation = 0.0,
    bool hasAcousticCents = true,
  });

  EarTrainingAnswerResult submitSungFrequency(
    double sungFrequencyHz, {
    int responseTimeMs = 1800,
  });

  void resetSession();
}
