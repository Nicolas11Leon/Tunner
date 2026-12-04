import 'dart:math' as math;

import '../../../core/domain/theory/theory.dart' hide TimeSignature;
import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import '../../guided_lessons/domain/instrument_pedagogy_adapter_engine.dart';
import 'package:tunner/core/music_domain/note_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'ensemble_decomposition_entities.dart';
import 'ensemble_decomposition_helper.dart';
import 'i_song_decomposer_service.dart';
import 'melody_notation_parser.dart';

export 'i_song_decomposer_service.dart';

/// Servicio de datos / repositorio para la gestión de la biblioteca de canciones y descomposición de pistas.
class SongDecomposerService {
  const SongDecomposerService();

  /// Retorna las Partituras Pregrabadas (beats de bajo y ritmos básicos) precomputadas en O(1).
  static List<SongPackage> getPrerecordedRhythmBassLibrary() =>
      EnsembleDecompositionHelper.getPrerecordedRhythmBassLibrary();

  /// Descompone audio PCM polifónico de cualquier instrumento (A0 a C8) usando FFT.
  static SongPackage decomposeAudioSamplesWithFft({
    required String title,
    required String composer,
    required List<double> samples,
    double sampleRate = 44100.0,
    int bpm = 120,
    TimeSignature timeSignature = TimeSignature.commonTime44,
    List<EnsembleSlotEntity> slots = const [],
    double a4Ref = 440.0,
  }) => EnsembleDecompositionHelper.decomposeAudioSamplesWithFft(
    title: title,
    composer: composer,
    samples: samples,
    sampleRate: sampleRate,
    bpm: bpm,
    timeSignature: timeSignature,
    slots: slots,
    a4Ref: a4Ref,
  );

  /// Descompone una obra polifónica en [slots] de instrumentos configurados por el usuario.
  static SongPackage decomposeForInstruments({
    required String title,
    required String composer,
    required int bpm,
    required TimeSignature timeSignature,
    required List<MeasureEntity> measures,
    required List<EnsembleSlotEntity> slots,
    MusicGenre genre = MusicGenre.contemporary,
    SongDifficulty difficulty = SongDifficulty.intermediate,
    bool transposeWrittenParts = true,
  }) => EnsembleDecompositionHelper.decomposeForInstruments(
    title: title,
    composer: composer,
    bpm: bpm,
    timeSignature: timeSignature,
    measures: measures,
    slots: slots,
    genre: genre,
    difficulty: difficulty,
    transposeWrittenParts: transposeWrittenParts,
  );

  static final List<SongPackage> _curatedLibraryCache = _buildCuratedLibrary();

  /// Biblioteca canónica de canciones curadas y descompuestas por capas offline.
  static List<SongPackage> getCuratedLibrary() =>
      List<SongPackage>.from(_curatedLibraryCache);

  static List<SongPackage> _buildCuratedLibrary() {
    return [
      SongPackage(
        id: "pachelbel_canon",
        title: "Canon en Re Mayor",
        composer: "Johann Pachelbel",
        genre: MusicGenre.baroque,
        difficulty: SongDifficulty.intermediate,
        defaultBpm: 68,
        tracks: const [
          AudioTrack(
            id: "violins",
            title: "Violín Principal",
            instrumentIcon: "music_note",
            volume: 0.9,
          ),
          AudioTrack(
            id: "continuo",
            title: "Bajo Continuo / Cello",
            instrumentIcon: "piano",
            volume: 0.75,
          ),
          AudioTrack(
            id: "harpsichord",
            title: "Clave / Armonía",
            instrumentIcon: "piano",
            volume: 0.70,
          ),
        ],
        score: HierarchicalScore(
          title: "Canon en Re Mayor",
          baseBpm: 68,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: "Fa#5",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: "Mi5",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: "Re5",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: "Do#5",
                ), // Negra
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: "Si4",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: "La4",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: "Si4",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: "Do#5",
                ), // Negra
              ],
            ),
          ],
        ),
      ),
      SongPackage(
        id: "beethoven_fur_elise",
        title: "Para Elisa (Für Elise)",
        composer: "Ludwig van Beethoven",
        genre: MusicGenre.romantic,
        difficulty: SongDifficulty.intermediate,
        defaultBpm: 126,
        tracks: const [
          AudioTrack(
            id: "melody",
            title: "Melodía Principal / Solista",
            instrumentIcon: "music_note",
            volume: 0.9,
          ),
          AudioTrack(
            id: "left_hand",
            title: "Piano Mano Izquierda",
            instrumentIcon: "piano",
            volume: 0.8,
          ),
          AudioTrack(
            id: "strings_pad",
            title: "Cuerdas de Acompañamiento",
            instrumentIcon: "piano",
            volume: 0.65,
          ),
        ],
        score: HierarchicalScore(
          title: "Para Elisa (Für Elise)",
          baseBpm: 126,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.waltzTime34,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 2,
                  noteName: "Mi5",
                ), // Corchea
                HierarchicalNote.note(
                  startTick: 2,
                  durationTicks: 2,
                  noteName: "Re#5",
                ), // Corchea
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 2,
                  noteName: "Mi5",
                ), // Corchea
                HierarchicalNote.note(
                  startTick: 6,
                  durationTicks: 2,
                  noteName: "Re#5",
                ), // Corchea
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 2,
                  noteName: "Mi5",
                ), // Corchea
                HierarchicalNote.note(
                  startTick: 10,
                  durationTicks: 2,
                  noteName: "Si4",
                ), // Corchea
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.waltzTime34,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 2,
                  noteName: "Re5",
                ), // Corchea
                HierarchicalNote.note(
                  startTick: 2,
                  durationTicks: 2,
                  noteName: "Do5",
                ), // Corchea
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: "La4",
                ), // Negra
                HierarchicalNote.rest(
                  startTick: 8,
                  durationTicks: 4,
                ), // Silencio negra
              ],
            ),
          ],
        ),
      ),
      SongPackage(
        id: "ode_to_joy",
        title: "Himno a la Alegría",
        composer: "Ludwig van Beethoven",
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.beginner,
        defaultBpm: 112,
        tracks: const [
          AudioTrack(
            id: "lead_vocal",
            title: "Voz Solista",
            instrumentIcon: "mic",
            volume: 0.85,
          ),
          AudioTrack(
            id: "orchestra_brass",
            title: "Metales & Maderas",
            instrumentIcon: "music_note",
            volume: 0.75,
          ),
          AudioTrack(
            id: "timpani_bass",
            title: "Bajo & Timbales",
            instrumentIcon: "piano",
            volume: 0.70,
          ),
        ],
        score: HierarchicalScore(
          title: "Himno a la Alegría",
          baseBpm: 112,
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: "Si4",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: "Si4",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: "Do5",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: "Re5",
                ), // Negra
              ],
            ),
            MeasureEntity(
              index: 1,
              timeSignature: TimeSignature.commonTime44,
              notes: [
                HierarchicalNote.note(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: "Re5",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: "Do5",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 8,
                  durationTicks: 4,
                  noteName: "Si4",
                ), // Negra
                HierarchicalNote.note(
                  startTick: 12,
                  durationTicks: 4,
                  noteName: "La4",
                ), // Negra
              ],
            ),
          ],
        ),
      ),
      EnsembleDecompositionHelper.buildCuratedPackageFromNotation(
        id: "bach_minuet_g_major",
        title: "Minueto en Sol Mayor (BWV Anh. 114)",
        composer: "Johann Sebastian Bach",
        genre: MusicGenre.baroque,
        difficulty: SongDifficulty.intermediate,
        bpm: 116,
        timeSignature: TimeSignature.waltzTime34,
        notation:
            "Re5:4 Sol4:2 La4:2 Si4:2 Do5:2 & Sol3:8 La3:4 | Re5:4 Sol4:4 Sol4:4 & Si3:12 | Mi5:4 Do5:2 Re5:2 Mi5:2 Fa#5:2 & Do4:8 Do3:4 | Sol5:4 Sol4:4 Sol4:4 & Si2:12",
        slots: EnsemblePresetEntity.standardPresets[0].slots,
      ),
      EnsembleDecompositionHelper.buildCuratedPackageFromNotation(
        id: "beethoven_moonlight_sonata",
        title: "Sonata Claro de Luna (Op. 27 No. 2)",
        composer: "Ludwig van Beethoven",
        genre: MusicGenre.romantic,
        difficulty: SongDifficulty.advanced,
        bpm: 56,
        timeSignature: TimeSignature.commonTime44,
        notation:
            "Sol#4:4 Do#5:4 Mi5:4 Sol#4:4 & Do#2:16 | Sol#4:4 Do#5:4 Mi5:4 Sol#4:4 & Si1:16 | La4:4 Re5:4 Fa#5:4 La4:4 & La1:16 | La4:4 Do#5:4 Mi5:4 Sol#4:4 & Sol#1:16",
        slots: EnsemblePresetEntity.standardPresets[0].slots,
      ),
      EnsembleDecompositionHelper.buildCuratedPackageFromNotation(
        id: "satie_gymnopedie_1",
        title: "Gymnopedie No. 1",
        composer: "Erik Satie",
        genre: MusicGenre.contemporary,
        difficulty: SongDifficulty.intermediate,
        bpm: 76,
        timeSignature: TimeSignature.waltzTime34,
        notation:
            "[Si3,Re4,Fa#4]:8 _:4 & Sol2:12 | [La3,Do#4,Fa#4]:8 _:4 & Re2:12 | Fa#5:4 La5:4 Sol5:4 & [Sol2,Si3,Re4]:12 | Fa#5:4 Do#5:4 Si4:4 & [Re2,La3,Do#4]:12",
        slots: EnsemblePresetEntity.standardPresets[1].slots,
      ),
    ];
  }

  /// Colección de obras populares y ejercicios listos para descomponer interactivamente.
  static List<SongDecompositionTemplate> getDecompositionTemplates() {
    return const [
      SongDecompositionTemplate(
        title: "Estrellita, ¿Dónde Estás?",
        composer: "W. A. Mozart / Tradicional",
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.beginner,
        bpm: 100,
        timeSignature: TimeSignature.commonTime44,
        melodyNotation:
            "Do4:4 Do4:4 Sol4:4 Sol4:4 | La4:4 La4:4 Sol4:8 | Fa4:4 Fa4:4 Mi4:4 Mi4:4 | Re4:4 Re4:4 Do4:8",
      ),
      SongDecompositionTemplate(
        title: "Greensleeves (Fantasía Tradicional)",
        composer: "Anónimo Inglés (Siglo XVI)",
        genre: MusicGenre.traditional,
        difficulty: SongDifficulty.intermediate,
        bpm: 96,
        timeSignature: TimeSignature.waltzTime34,
        melodyNotation:
            "La4:4 Do5:4 Re5:4 | Mi5:6 Fa5:2 Mi5:4 | Re5:4 Si4:4 Sol4:4 | Mi4:6 Fa#4:2 Sol#4:4",
      ),
      SongDecompositionTemplate(
        title: "Minuet en Sol Mayor (BWV Anh. 114)",
        composer: "Johann Sebastian Bach",
        genre: MusicGenre.baroque,
        difficulty: SongDifficulty.intermediate,
        bpm: 116,
        timeSignature: TimeSignature.waltzTime34,
        melodyNotation:
            "Re5:4 Sol4:2 La4:2 Si4:2 Do5:2 | Re5:4 Sol4:4 Sol4:4 | Mi5:4 Do5:2 Re5:2 Mi5:2 Fa#5:2 | Sol5:4 Sol4:4 Sol4:4",
      ),
      SongDecompositionTemplate(
        title: "Escala Mayor Didáctica (Do Mayor)",
        composer: "Conservatorio / Ejercicio Técnico",
        genre: MusicGenre.contemporary,
        difficulty: SongDifficulty.beginner,
        bpm: 80,
        timeSignature: TimeSignature.commonTime44,
        melodyNotation:
            "Do4:4 Re4:4 Mi4:4 Fa4:4 | Sol4:4 La4:4 Si4:4 Do5:4 | Do5:4 Si4:4 La4:4 Sol4:4 | Fa4:4 Mi4:4 Re4:4 Do4:4",
      ),
      SongDecompositionTemplate(
        title: "Las Cuatro Estaciones: Otoño",
        composer: "Antonio Vivaldi",
        genre: MusicGenre.baroque,
        difficulty: SongDifficulty.intermediate,
        bpm: 108,
        timeSignature: TimeSignature.commonTime44,
        melodyNotation:
            "Fa4:4 Fa4:2 Sol4:2 Fa4:4 Do5:4 | Fa4:4 Fa4:2 Sol4:2 Fa4:4 Do5:4 | Sib4:4 La4:4 Sol4:4 Fa4:4 | Do5:8 Fa4:8",
      ),
      SongDecompositionTemplate(
        title: "Riff Pentatónico y Blues (Guitarra & Bajo)",
        composer: "Tradicional Blues / Rock",
        genre: MusicGenre.contemporary,
        difficulty: SongDifficulty.beginner,
        bpm: 110,
        timeSignature: TimeSignature.commonTime44,
        melodyNotation:
            "Mi3:4 Sol3:4 La3:4 Si3:4 | Re4:4 Si3:4 La3:4 Sol3:4 | Mi3:8 Mi3:8",
      ),
      SongDecompositionTemplate(
        title: "Fanfarria Clásica (Trompeta & Metales)",
        composer: "Tema Heroico de Conservatorio",
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.intermediate,
        bpm: 120,
        timeSignature: TimeSignature.commonTime44,
        melodyNotation:
            "Do4:4 Mi4:4 Sol4:4 Do5:4 | Sol4:4 Mi4:4 Do4:8 | Do4:4 Sol4:4 Do5:8",
      ),
      SongDecompositionTemplate(
        title: "Elegía Grave en Clave de Fa (Cello & Trombón)",
        composer: "Lírica Instrumental",
        genre: MusicGenre.romantic,
        difficulty: SongDifficulty.intermediate,
        bpm: 76,
        timeSignature: TimeSignature.commonTime44,
        melodyNotation:
            "Do3:4 Re3:4 Mi3:4 Fa3:4 | Sol3:6 Fa3:2 Mi3:4 Re3:4 | Do3:8 Sol2:8",
      ),
    ];
  }

  /// Normaliza nombres de notas internacionales (C, D, E...) o solfeo (Do, Re, Mi...) a formato canónico.
  static String normalizeNoteName(String raw) =>
      MelodyNotationParser.normalizeNoteName(raw);

  /// Parsea una cadena de texto melódico libre y la estructura en compases matemáticamente válidos.
  static List<MeasureEntity> parseMelodyText(
    String input,
    TimeSignature timeSignature,
  ) => MelodyNotationParser.parseMelodyText(input, timeSignature);

  static String _transposeNoteBySemitones(String noteName, int semitones) {
    final parsed = PitchConverter.tryParse(noteName);
    if (parsed == null) return noteName;
    final targetMidi = parsed.midi + semitones;
    if (targetMidi < SpelledPitch.minMidi ||
        targetMidi > SpelledPitch.maxMidi) {
      return noteName;
    }
    return PitchConverter.midiToSolfege(targetMidi);
  }

  static String _toBassRegister(String noteName) {
    final parsed = PitchConverter.tryParse(noteName);
    if (parsed == null) return 'Do2';
    int midi = parsed.midi;
    while (midi > 47) {
      midi -= 12;
    }
    while (midi < 36) {
      midi += 12;
    }
    return PitchConverter.midiToSolfege(midi);
  }

  /// Calcula los intervalos diatónicos (tercera y quinta en semitonos) de la tríada
  /// correspondiente a [rootMidi] dentro de la escala definida por [keySignatureFifths] y [isMinorMode].
  static (int thirdInterval, int fifthInterval) _resolveDiatonicTriadIntervals({
    required int rootMidi,
    required int keySignatureFifths,
    required bool isMinorMode,
  }) {
    final clampedFifths = keySignatureFifths.clamp(-7, 7);
    final majorTonicPc = ((clampedFifths * 7) % 12 + 12) % 12;
    final tonicPc = isMinorMode ? (majorTonicPc + 9) % 12 : majorTonicPc;
    const majorIntervals = <int>[0, 2, 4, 5, 7, 9, 11];
    const minorIntervals = <int>[0, 2, 3, 5, 7, 8, 10];
    final scaleOffsets = isMinorMode ? minorIntervals : majorIntervals;
    final scalePcs = scaleOffsets
        .map((offset) => (tonicPc + offset) % 12)
        .toList();

    final rootPc = ((rootMidi % 12) + 12) % 12;
    final degreeIdx = scalePcs.indexOf(rootPc);
    if (degreeIdx == -1) {
      // Nota cromática fuera de la armadura: respetar el modo general
      return isMinorMode ? (3, 7) : (4, 7);
    }

    final thirdPc = scalePcs[(degreeIdx + 2) % 7];
    final fifthPc = scalePcs[(degreeIdx + 4) % 7];
    final thirdInterval = ((thirdPc - rootPc) % 12 + 12) % 12;
    final fifthInterval = ((fifthPc - rootPc) % 12 + 12) % 12;
    return (thirdInterval, fifthInterval);
  }

  /// Infiere si la obra está en modo menor a partir de pistas en el título o de la
  /// coincidencia de la tónica inicial/final con la relativa menor de la armadura.
  static bool _inferMinorMode(String title, List<MeasureEntity> leadMeasures) {
    final lowerTitle = title.toLowerCase();
    if (lowerTitle.contains('menor') ||
        lowerTitle.contains('minor') ||
        lowerTitle.contains('greensleeves') ||
        lowerTitle.contains('elisa') ||
        lowerTitle.contains('elise') ||
        lowerTitle.contains('elegía') ||
        lowerTitle.contains('elegia')) {
      return true;
    }
    if (lowerTitle.contains('mayor') || lowerTitle.contains('major')) {
      return false;
    }

    final pitched = leadMeasures
        .expand((m) => m.notes)
        .where((n) => !n.isRest && n.noteName.isNotEmpty && n.noteName != '--')
        .toList();
    if (pitched.isEmpty || leadMeasures.isEmpty) return false;

    final fifths = leadMeasures.first.keySignatureFifths.clamp(-7, 7);
    final majorTonicPc = ((fifths * 7) % 12 + 12) % 12;
    final minorTonicPc = (majorTonicPc + 9) % 12;

    final firstFreq = NoteEntity.frequencyForNote(pitched.first.noteName);
    final lastFreq = NoteEntity.frequencyForNote(pitched.last.noteName);
    if (firstFreq <= 20.0 || lastFreq <= 20.0) return false;

    final firstPc = NoteEntity.fromFrequency(firstFreq).midiNumber % 12;
    final lastPc = NoteEntity.fromFrequency(lastFreq).midiNumber % 12;
    return (firstPc == minorTonicPc || lastPc == minorTonicPc) &&
        firstPc != majorTonicPc &&
        lastPc != majorTonicPc;
  }

  static List<MeasureEntity> _buildHarmonyMeasures(
    List<MeasureEntity> leadMeasures, {
    bool isMinorMode = false,
  }) {
    return leadMeasures.map((m) {
      final firstPitched = m.notes
          .where(
            (n) => !n.isRest && n.noteName.isNotEmpty && n.noteName != '--',
          )
          .toList();
      if (firstPitched.isEmpty) {
        return MeasureEntity(
          index: m.index,
          timeSignature: m.timeSignature,
          keySignatureFifths: m.keySignatureFifths,
          notes: [
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: m.timeSignature.totalTicks,
            ),
          ],
        );
      }
      final melodyName = firstPitched.first.noteName;
      final melodySp = SpelledPitch.tryParse(melodyName);
      final key = Key.fromFifths(
        m.keySignatureFifths,
        isMinorMode ? KeyMode.minor : KeyMode.major,
      );
      final scale = Scale.fromKey(key);
      // Seleccionar grado diatonico (I, IV, V, vi, ii) cuya triada contenga la nota melodica
      var rootSp = melodySp ?? key.tonic;
      if (melodySp != null) {
        const candidateDegrees = [1, 5, 4, 6, 2, 3];
        for (final deg in candidateDegrees) {
          final triadNotes = [
            scale.degree(deg),
            scale.degree(deg + 2),
            scale.degree(deg + 4),
          ];
          if (triadNotes.any((t) => t.pitchClass == melodySp.pitchClass)) {
            rootSp = triadNotes.first;
            break;
          }
        }
      }
      final rootNote = rootSp.toSolfege();
      final rootMidi = rootSp.midi;
      final (thirdSemitones, fifthSemitones) = _resolveDiatonicTriadIntervals(
        rootMidi: rootMidi,
        keySignatureFifths: m.keySignatureFifths,
        isMinorMode: isMinorMode,
      );
      final thirdNote = _transposeNoteBySemitones(rootNote, thirdSemitones);
      final fifthNote = _transposeNoteBySemitones(rootNote, fifthSemitones);
      final totalTicks = m.timeSignature.totalTicks;
      return MeasureEntity(
        index: m.index,
        timeSignature: m.timeSignature,
        keySignatureFifths: m.keySignatureFifths,
        notes: [
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: totalTicks,
            noteName: rootNote,
          ),
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: totalTicks,
            noteName: thirdNote,
          ),
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: totalTicks,
            noteName: fifthNote,
          ),
        ],
      );
    }).toList();
  }

  static List<MeasureEntity> _buildBassMeasures(
    List<MeasureEntity> leadMeasures,
  ) {
    return leadMeasures.map((m) {
      final firstPitched = m.notes
          .where(
            (n) => !n.isRest && n.noteName.isNotEmpty && n.noteName != '--',
          )
          .toList();
      if (firstPitched.isEmpty) {
        return MeasureEntity(
          index: m.index,
          timeSignature: m.timeSignature,
          notes: [
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: m.timeSignature.totalTicks,
            ),
          ],
        );
      }
      final bassRoot = _toBassRegister(firstPitched.first.noteName);
      final totalTicks = m.timeSignature.totalTicks;
      return MeasureEntity(
        index: m.index,
        timeSignature: m.timeSignature,
        notes: [
          HierarchicalNote.note(
            startTick: 0,
            durationTicks: totalTicks,
            noteName: bassRoot,
          ),
        ],
      );
    }).toList();
  }

  static List<MeasureEntity> _buildRhythmMeasures(
    List<MeasureEntity> leadMeasures,
  ) {
    return leadMeasures.map((m) {
      final totalTicks = m.timeSignature.totalTicks;
      final beatTicks = (16 ~/ m.timeSignature.denominator).clamp(
        1,
        totalTicks,
      );
      final pulseNotes = <HierarchicalNote>[];
      for (int tick = 0; tick < totalTicks; tick += beatTicks) {
        final dur = math.min(beatTicks, totalTicks - tick);
        pulseNotes.add(
          HierarchicalNote.note(
            startTick: tick,
            durationTicks: dur,
            noteName: tick == 0 ? 'Do3' : 'Sol2',
          ),
        );
      }
      return MeasureEntity(
        index: m.index,
        timeSignature: m.timeSignature,
        notes: pulseNotes,
      );
    }).toList();
  }

  /// Descompone una partitura importada o creada por el usuario en un paquete completo de canción.
  static SongPackage decomposeCustomScore({
    required String title,
    required String composer,
    required int bpm,
    required TimeSignature timeSignature,
    required List<MeasureEntity> measures,
    List<AudioTrack>? customTracks,
    bool includeLead = true,
    bool includePiano = true,
    bool includeBass = true,
    bool includeRhythm = true,
    bool? isMinorMode,
  }) {
    final safeBpm = bpm.clamp(20, 300);
    final safeTitle = title.trim().isEmpty
        ? "Obra Personalizada"
        : title.trim();
    final resolvedMinorMode =
        isMinorMode ?? _inferMinorMode(safeTitle, measures);
    final stems = <AudioTrack>[];
    final stemScores = <String, HierarchicalScore>{};

    if (includeLead) {
      stems.add(
        const AudioTrack(
          id: "lead_stem",
          title: "Pista Melódica Solista",
          instrumentIcon: "music_note",
          volume: 0.90,
        ),
      );
      stemScores["lead_stem"] = HierarchicalScore(
        title: "$safeTitle (Melodia)",
        baseBpm: safeBpm,
        measures: measures,
      );
    }
    if (includePiano) {
      stems.add(
        const AudioTrack(
          id: "harmony_stem",
          title: "Acompañamiento Armónico (Piano)",
          instrumentIcon: "piano",
          volume: 0.75,
        ),
      );
      stemScores["harmony_stem"] = HierarchicalScore(
        title: "$safeTitle (Armonia)",
        baseBpm: safeBpm,
        measures: _buildHarmonyMeasures(
          measures,
          isMinorMode: resolvedMinorMode,
        ),
      );
    }
    if (includeBass) {
      stems.add(
        const AudioTrack(
          id: "bass_stem",
          title: "Línea de Bajo / Cello",
          instrumentIcon: "music_note",
          volume: 0.70,
        ),
      );
      stemScores["bass_stem"] = HierarchicalScore(
        title: "$safeTitle (Bajo)",
        baseBpm: safeBpm,
        measures: _buildBassMeasures(measures),
      );
    }
    if (includeRhythm) {
      stems.add(
        const AudioTrack(
          id: "rhythm_stem",
          title: "Capa Rítmica & Percusión",
          instrumentIcon: "drums",
          volume: 0.80,
          midiChannel: 10,
          isPercussion: true,
        ),
      );
      stemScores["rhythm_stem"] = HierarchicalScore(
        title: "$safeTitle (Ritmo)",
        baseBpm: safeBpm,
        measures: _buildRhythmMeasures(measures),
      );
    }

    final finalStems =
        customTracks ??
        (stems.isNotEmpty
            ? stems
            : [
                const AudioTrack(
                  id: "user_lead",
                  title: "Melodía Principal",
                  instrumentIcon: "music_note",
                  volume: 0.9,
                ),
                const AudioTrack(
                  id: "user_piano",
                  title: "Acompañamiento",
                  instrumentIcon: "piano",
                  volume: 0.75,
                ),
              ]);

    return SongPackage(
      id: "custom_${DateTime.now().millisecondsSinceEpoch}",
      title: safeTitle,
      composer: composer.trim().isEmpty ? "Compositor Local" : composer.trim(),
      genre: MusicGenre.contemporary,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: safeBpm,
      tracks: finalStems,
      score: HierarchicalScore(
        title: safeTitle,
        baseBpm: safeBpm,
        measures: measures,
      ),
      stemScores: stemScores,
    );
  }

  /// Fusiona los stems de [package.stemScores] en un único [HierarchicalScore]
  /// multi-pentagrama (`staff = 1..N`) compatible con `ScoreSession` y exportación
  /// MusicXML / MIDI Format 1 / ABC / PDF.
  static HierarchicalScore mergeStemsIntoScore(SongPackage package) {
    if (package.stemScores.isEmpty) {
      return package.score;
    }

    final orderedStemIds = <String>[];
    for (final track in package.tracks) {
      if (package.stemScores.containsKey(track.id) &&
          !orderedStemIds.contains(track.id)) {
        orderedStemIds.add(track.id);
      }
    }
    for (final key in package.stemScores.keys) {
      if (!orderedStemIds.contains(key)) {
        orderedStemIds.add(key);
      }
    }

    if (orderedStemIds.isEmpty) {
      return package.score;
    }

    int maxMeasures = package.score.measures.length;
    for (final id in orderedStemIds) {
      final len = package.stemScores[id]!.measures.length;
      if (len > maxMeasures) maxMeasures = len;
    }
    if (maxMeasures == 0) {
      return package.score.copyWith(staffCount: orderedStemIds.length);
    }

    final mergedMeasures = <MeasureEntity>[];
    for (int mIdx = 0; mIdx < maxMeasures; mIdx++) {
      final baseMeasure = mIdx < package.score.measures.length
          ? package.score.measures[mIdx]
          : package.stemScores[orderedStemIds.first]!.measures[mIdx];
      final combinedNotes = <HierarchicalNote>[];

      for (int sIdx = 0; sIdx < orderedStemIds.length; sIdx++) {
        final staffNumber = sIdx + 1;
        final stemScore = package.stemScores[orderedStemIds[sIdx]]!;
        if (mIdx < stemScore.measures.length) {
          final stemMeasure = stemScore.measures[mIdx];
          for (final note in stemMeasure.notes) {
            combinedNotes.add(note.copyWith(staff: staffNumber));
          }
        } else {
          combinedNotes.add(
            HierarchicalNote.rest(
              startTick: 0,
              durationTicks: baseMeasure.expectedTotalTicks,
              voice: 1,
              staff: staffNumber,
            ),
          );
        }
      }

      mergedMeasures.add(baseMeasure.copyWith(notes: combinedNotes));
    }

    return HierarchicalScore(
      title: package.title,
      baseBpm: package.defaultBpm,
      measures: mergedMeasures,
      staffCount: orderedStemIds.length,
      schemaVersion: package.score.schemaVersion,
      ticksPerQuarter: package.score.ticksPerQuarter,
      tempoMap: package.score.tempoMap,
    );
  }

  /// Adapta un paquete de canción y su partitura a cualquier instrumento musical,
  /// reubicando las notas en la tesitura cómoda del instrumento, renombrando
  /// las pistas melódicas solistas y preservando `stemScores`.
  static SongPackage adaptSongPackageToInstrument(
    SongPackage package,
    InstrumentProfileEntity instrument,
  ) {
    // 1. Adaptar títulos de pistas solistas
    final adaptedTracks = package.tracks.map((track) {
      if (track.id == 'melody' ||
          track.id == 'violins' ||
          track.id == 'lead_vocal' ||
          track.id == 'lead_stem') {
        return AudioTrack(
          id: track.id,
          title: "Melodía de ${instrument.name}",
          instrumentIcon: track.instrumentIcon,
          volume: track.volume,
        );
      }
      return track;
    }).toList();

    // 2. Adaptar la partitura principal a la tesitura del instrumento
    final adaptedScore = adaptScoreToInstrument(package.score, instrument);

    // 3. Preservar stemScores (adaptando los stems melódicos solistas a la tesitura objetivo)
    final adaptedStemScores = <String, HierarchicalScore>{};
    package.stemScores.forEach((stemId, stemScore) {
      final isLeadStem =
          stemId == 'melody' ||
          stemId == 'violins' ||
          stemId == 'lead_vocal' ||
          stemId == 'lead_stem';
      adaptedStemScores[stemId] = isLeadStem
          ? adaptScoreToInstrument(stemScore, instrument)
          : stemScore;
    });

    return SongPackage(
      id: "${package.id}_${instrument.id}",
      title: package.title,
      composer: package.composer,
      genre: package.genre,
      difficulty: package.difficulty,
      defaultBpm: package.defaultBpm,
      tracks: adaptedTracks,
      score: adaptedScore,
      stemScores: adaptedStemScores,
    );
  }

  /// Adapta una partitura jerárquica a la tesitura natural de un instrumento
  /// desplazando por frase según la mediana del rango para preservar el contorno melódico.
  static HierarchicalScore adaptScoreToInstrument(
    HierarchicalScore score,
    InstrumentProfileEntity instrument,
  ) {
    const adapter = InstrumentPedagogyAdapterEngine();

    final phraseMidis = <int>[];
    for (final measure in score.measures) {
      for (final note in measure.notes) {
        if (note.isRest || note.noteName.isEmpty) continue;
        final midi = adapter.noteNameToMidi(note.noteName);
        if (midi != null) phraseMidis.add(midi);
      }
    }

    int phraseShiftSemitones = 0;
    if (phraseMidis.isNotEmpty) {
      phraseMidis.sort();
      final medianMidi = phraseMidis[phraseMidis.length ~/ 2];
      final targetMedian = adapter.shiftMidiToInstrumentRange(
        medianMidi,
        instrument,
      );
      phraseShiftSemitones = ((targetMedian - medianMidi) / 12.0).round() * 12;
    }

    final adaptedMeasures = score.measures.map((measure) {
      final adaptedNotes = measure.notes.map((note) {
        if (note.isRest || note.noteName.isEmpty) {
          return note;
        }

        final parsedMidi = adapter.noteNameToMidi(note.noteName);
        if (parsedMidi == null) return note;

        final shiftedMidi = (parsedMidi + phraseShiftSemitones).clamp(0, 127);
        final shiftedNoteName = adapter.midiToNoteName(shiftedMidi);

        return note.copyWith(noteName: shiftedNoteName);
      }).toList();

      return MeasureEntity(
        index: measure.index,
        timeSignature: measure.timeSignature,
        notes: adaptedNotes,
        keySignatureFifths: measure.keySignatureFifths,
      );
    }).toList();

    return HierarchicalScore(
      title: "${score.title} (${instrument.name})",
      baseBpm: score.baseBpm,
      measures: adaptedMeasures,
      staffCount: score.staffCount,
    );
  }
}

/// Implementacion canónica basada en instancia de [ISongDecomposerService].
class DefaultSongDecomposerService implements ISongDecomposerService {
  const DefaultSongDecomposerService();

  @override
  List<SongPackage> getCuratedLibrary() =>
      SongDecomposerService.getCuratedLibrary();

  @override
  List<SongDecompositionTemplate> getDecompositionTemplates() =>
      SongDecomposerService.getDecompositionTemplates();

  @override
  SongPackage decomposeCustomScore({
    required String title,
    required String composer,
    required int bpm,
    required TimeSignature timeSignature,
    required List<MeasureEntity> measures,
    List<AudioTrack>? customTracks,
    bool includeLead = true,
    bool includePiano = true,
    bool includeBass = true,
    bool includeRhythm = true,
  }) => SongDecomposerService.decomposeCustomScore(
    title: title,
    composer: composer,
    bpm: bpm,
    timeSignature: timeSignature,
    measures: measures,
    customTracks: customTracks,
    includeLead: includeLead,
    includePiano: includePiano,
    includeBass: includeBass,
    includeRhythm: includeRhythm,
  );

  @override
  SongPackage adaptSongPackageToInstrument(
    SongPackage package,
    InstrumentProfileEntity instrument,
  ) => SongDecomposerService.adaptSongPackageToInstrument(package, instrument);
}
