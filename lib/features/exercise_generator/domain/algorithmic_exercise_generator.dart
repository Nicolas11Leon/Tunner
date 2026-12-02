import '../../sheet_music/domain/score_tree.dart';
import '../../song_library/domain/song_package_entity.dart';
import '../../universal_importer/domain/canonical_pitch_notation_codec.dart';
import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import 'i_exercise_generator.dart';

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

/// Generador procedural determinista de material de estudio y escalas de conservatorio.
/// Pure Dart: Cero dependencias de Flutter UI.
class AlgorithmicExerciseGenerator implements IExerciseGenerator {
  const AlgorithmicExerciseGenerator();

  /// Genera un paquete de estudio pedagógico [SongPackage] en función de la tónica, tipo, rítmica y compás.
  @override
  SongPackage generate({
    required String
    rootNote, // e.g., "Do4", "Re4", "Mi4", "Fa4", "Sol4", "La4", "Si4"
    required ExerciseType type,
    ExerciseRhythm rhythm = ExerciseRhythm.quarter,
    int bpm = 80,
    TimeSignature timeSignature = TimeSignature.commonTime44,
  }) {
    final effectiveRhythm = type == ExerciseType.longTones
        ? ExerciseRhythm.whole
        : rhythm;
    final durationTicks = effectiveRhythm.ticks;

    final parsedRoot = CanonicalPitchNotationCodec.parseOrDefault(
      rootNote,
      fallbackStep: 'C',
      fallbackOctave: 4,
    );

    final spelledTonic = SpelledPitch.fromParts(
      step: parsedRoot.step,
      alter: parsedRoot.alter,
      octave: parsedRoot.octave,
    );

    final keyMode = _getKeyModeForExerciseType(type);
    final scale = Scale.fromTonic(spelledTonic, keyMode);
    final key = Key(spelledTonic, keyMode);
    final fifths = key.fifths;

    // Obtener secuencia de notas de la escala o patrón con deletreo diatónico estricto
    final generatedNoteNames = _getSpelledNotesForType(scale, type);

    // Medida de ticks por compás basada en el timeSignature (numerator * (16 / denominator))
    // Para 4/4 son 16 ticks, para 3/4 son 12 ticks, etc.
    final ticksPerMeasure =
        (timeSignature.numerator * 16) ~/ timeSignature.denominator;
    final safeTicksPerMeasure = ticksPerMeasure > 0 ? ticksPerMeasure : 16;

    // Empaquetar en compases
    final measures = <MeasureEntity>[];
    var currentMeasureNotes = <HierarchicalNote>[];
    int currentTick = 0;
    int measureIndex = 0;

    for (final noteName in generatedNoteNames) {
      currentMeasureNotes.add(
        HierarchicalNote(
          startTick: currentTick,
          durationTicks: durationTicks,
          noteName: noteName,
        ),
      );

      currentTick += durationTicks;
      if (currentTick >= safeTicksPerMeasure) {
        measures.add(
          MeasureEntity(
            index: measureIndex,
            timeSignature: timeSignature,
            keySignatureFifths: fifths,
            notes: List.unmodifiable(currentMeasureNotes),
          ),
        );
        measureIndex++;
        currentMeasureNotes = <HierarchicalNote>[];
        currentTick = 0;
      }
    }

    // Si el último compás quedó incompleto, rellenar con silencio
    if (currentTick > 0 && currentTick < safeTicksPerMeasure) {
      final remainingTicks = safeTicksPerMeasure - currentTick;
      currentMeasureNotes.add(
        HierarchicalNote(
          startTick: currentTick,
          durationTicks: remainingTicks,
          noteName: "--",
          isRest: true,
        ),
      );
      measures.add(
        MeasureEntity(
          index: measureIndex,
          timeSignature: timeSignature,
          keySignatureFifths: fifths,
          notes: List.unmodifiable(currentMeasureNotes),
        ),
      );
    }

    // Si no hubo notas, crear al menos un compás vacío
    if (measures.isEmpty) {
      measures.add(
        MeasureEntity(
          index: 0,
          timeSignature: timeSignature,
          keySignatureFifths: fifths,
          notes: const [
            HierarchicalNote(
              startTick: 0,
              durationTicks: 16,
              noteName: "--",
              isRest: true,
            ),
          ],
        ),
      );
    }

    final title = "$rootNote - ${type.displayName}";

    return SongPackage(
      id: "gen_${rootNote.toLowerCase()}_${type.name}",
      title: title,
      composer: "Tunner Algorithmic Studio",
      genre: MusicGenre.classical,
      difficulty: _getDifficultyForType(type),
      defaultBpm: bpm,
      tracks: const [],
      score: HierarchicalScore(title: title, baseBpm: bpm, measures: measures),
    );
  }

  /// Genera un estudio correctivo determinista de [measuresCount] compases en 4/4
  /// enfocado en las [criticalNotes] que presentaron menor precisión en la sesión.
  static SongPackage generateRemedialDrillFromCriticalNotes({
    required List<String> criticalNotes,
    int bpm = 80,
    int measuresCount = 4,
  }) {
    const fallbackNotes = ['La4', 'Si4', 'Do5', 'Re5'];
    final sourceNotes = criticalNotes.isEmpty ? fallbackNotes : criticalNotes;

    final normalizedNotes = <String>[];
    for (final rawNote in sourceNotes) {
      final parsed = CanonicalPitchNotationCodec.parse(
        rawNote,
        defaultOctave: 4,
      );
      if (parsed != null) {
        normalizedNotes.add(parsed.solfegeName);
      }
    }

    final effectiveNotes = normalizedNotes.isEmpty
        ? fallbackNotes
        : normalizedNotes;
    final safeMeasuresCount = measuresCount < 1 ? 1 : measuresCount;
    final safeBpm = bpm.clamp(20, 300);

    final measures = <MeasureEntity>[];
    for (int m = 0; m < safeMeasuresCount; m++) {
      final notes = <HierarchicalNote>[];
      for (int beat = 0; beat < 4; beat++) {
        final noteName = effectiveNotes[(m * 4 + beat) % effectiveNotes.length];
        notes.add(
          HierarchicalNote.note(
            startTick: beat * 4,
            durationTicks: 4,
            noteName: noteName,
          ),
        );
      }
      measures.add(
        MeasureEntity(
          index: m,
          timeSignature: TimeSignature.commonTime44,
          keySignatureFifths: 0,
          notes: List.unmodifiable(notes),
        ),
      );
    }

    final titleNotes = effectiveNotes.take(3).join(', ');
    final title = 'Estudio Correctivo: $titleNotes';
    final slug = effectiveNotes
        .take(3)
        .map((n) => n.toLowerCase().replaceAll('#', 's'))
        .join('_');

    return SongPackage(
      id: 'remedial_drill_$slug',
      title: title,
      composer: 'Tunner Algorithmic Studio',
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: safeBpm,
      tracks: const [],
      score: HierarchicalScore(
        title: title,
        baseBpm: safeBpm,
        measures: List.unmodifiable(measures),
      ),
    );
  }

  static KeyMode _getKeyModeForExerciseType(ExerciseType type) {
    switch (type) {
      case ExerciseType.majorScale:
      case ExerciseType.majorArpeggio:
      case ExerciseType.thirdsIntervals:
      case ExerciseType.longTones:
        return KeyMode.major;
      case ExerciseType.naturalMinorScale:
      case ExerciseType.minorArpeggio:
        return KeyMode.minor;
      case ExerciseType.harmonicMinorScale:
        return KeyMode.harmonicMinor;
      case ExerciseType.melodicMinorScale:
        return KeyMode.melodicMinor;
      case ExerciseType.pentatonicScale:
        return KeyMode.major;
    }
  }

  static List<String> _getSpelledNotesForType(Scale scale, ExerciseType type) {
    switch (type) {
      case ExerciseType.majorScale:
      case ExerciseType.naturalMinorScale:
      case ExerciseType.harmonicMinorScale:
      case ExerciseType.melodicMinorScale:
        // Ascendente y descendente (7 grados + octava + descendente)
        final up = scale.ascending(octaves: 1, includeOctaveTop: true);
        final down = scale.descending(octaves: 1, includeOctaveTop: false);
        final full = [...up, ...down];
        return full.map((p) => p.solfege).toList();

      case ExerciseType.pentatonicScale:
        // Grados pentatónicos: 1, 2, 3, 5, 6, 8 (octava) y vuelta
        final degrees = [1, 2, 3, 5, 6, 8, 6, 5, 3, 2, 1];
        return degrees.map((d) => scale.degree(d).solfege).toList();

      case ExerciseType.majorArpeggio:
      case ExerciseType.minorArpeggio:
        // Arpegio: 1, 3, 5, 8, 5, 3, 1
        final degrees = [1, 3, 5, 8, 5, 3, 1];
        return degrees.map((d) => scale.degree(d).solfege).toList();

      case ExerciseType.thirdsIntervals:
        // Terceras diatónicas: 1-3, 2-4, 3-5, etc.
        final seq = <String>[];
        for (int i = 1; i <= 7; i++) {
          seq.add(scale.degree(i).solfege);
          seq.add(scale.degree(i + 2).solfege);
        }
        for (int i = 8; i >= 2; i--) {
          seq.add(scale.degree(i).solfege);
          seq.add(scale.degree(i - 2).solfege);
        }
        return seq;

      case ExerciseType.longTones:
        final degrees = [1, 3, 5, 8];
        return degrees.map((d) => scale.degree(d).solfege).toList();
    }
  }

  static SongDifficulty _getDifficultyForType(ExerciseType type) {
    switch (type) {
      case ExerciseType.longTones:
      case ExerciseType.majorScale:
      case ExerciseType.pentatonicScale:
        return SongDifficulty.beginner;
      case ExerciseType.naturalMinorScale:
      case ExerciseType.majorArpeggio:
      case ExerciseType.minorArpeggio:
        return SongDifficulty.intermediate;
      case ExerciseType.harmonicMinorScale:
      case ExerciseType.melodicMinorScale:
      case ExerciseType.thirdsIntervals:
        return SongDifficulty.advanced;
    }
  }
}
