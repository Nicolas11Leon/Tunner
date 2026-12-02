import '../../../core/domain/theory/theory.dart';
import '../../instrument/domain/instrument_profile_entity.dart';
import 'guided_lesson_entity.dart';

/// Motor de Dominio Puro para adaptar el sistema pedagógico (lecciones guiadas,
/// ejercicios técnicos y canciones) a cualquier instrumento musical.
///
/// 100% Pure Dart: Sin dependencias de UI, Flutter ni plugins externos.
class InstrumentPedagogyAdapterEngine {
  const InstrumentPedagogyAdapterEngine();

  /// Adapta una lista completa de lecciones guiadas al instrumento especificado.
  List<GuidedLessonEntity> adaptLessons(
    List<GuidedLessonEntity> lessons,
    InstrumentProfileEntity instrument,
  ) {
    return lessons.map((lesson) => adaptLesson(lesson, instrument)).toList();
  }

  /// Adapta una lección guiada específica al instrumento.
  GuidedLessonEntity adaptLesson(
    GuidedLessonEntity lesson,
    InstrumentProfileEntity instrument,
  ) {
    final adaptedSteps = lesson.steps.map((step) {
      return adaptStep(step, instrument);
    }).toList();

    return GuidedLessonEntity(
      id: lesson.id,
      title: lesson.title,
      description:
          '${lesson.description} Adaptada a la tesitura y biomecánica de ${instrument.name}.',
      category: lesson.category,
      difficulty: lesson.difficulty,
      steps: adaptedSteps,
    );
  }

  /// Adapta un paso de lección al instrumento:
  /// 1. Desplaza la octava a la zona ergonómica del instrumento.
  /// 2. Calcula la nota escrita para instrumentos transpositores.
  /// 3. Genera consejos biomecánicos específicos para la familia acústica.
  GuidedLessonStepEntity adaptStep(
    GuidedLessonStepEntity step,
    InstrumentProfileEntity instrument,
  ) {
    final parsedMidi = noteNameToMidi(step.targetNoteName);
    if (parsedMidi == null) {
      return step;
    }

    // 1. Desplazar octava al rango cómodo del instrumento
    final targetMidi = shiftMidiToInstrumentRange(parsedMidi, instrument);
    final concertNoteName = midiToNoteName(targetMidi);
    final concertFrequencyHz = midiToFrequency(targetMidi);

    // 2. Calcular nota escrita para transposición
    // Si el instrumento suena en transposición T semitonos, la nota que lee es MIDI - T
    final writtenMidi = targetMidi - instrument.transpositionSemitones;
    final writtenNoteName = midiToNoteName(writtenMidi);

    // 3. Generar consejo biomecánico contextual
    final familyTip = generateFamilyBiomechanicsTip(
      instrument: instrument,
      stepIndex: step.stepIndex,
      isHighRegister: concertFrequencyHz > (instrument.minFrequencyHz * 2.5),
      isLowRegister: concertFrequencyHz < (instrument.minFrequencyHz * 1.5),
    );

    // 4. Redactar instrucción adaptada
    final instruction = _buildAdaptedInstruction(
      originalInstruction: step.instruction,
      concertNoteName: concertNoteName,
      writtenNoteName: writtenNoteName,
      isTransposing: instrument.isTransposing,
      instrumentName: instrument.name,
    );

    return step.copyWith(
      targetNoteName: concertNoteName,
      targetFrequencyHz: concertFrequencyHz,
      instruction: instruction,
      feedbackTip: familyTip,
      writtenNoteName: instrument.isTransposing ? writtenNoteName : null,
    );
  }

  /// Desplaza un valor MIDI por saltos de octava (+/- 12 semitonos) hasta
  /// ubicarlo en la zona ergonómica central de la tesitura del instrumento.
  int shiftMidiToInstrumentRange(
    int midiNote,
    InstrumentProfileEntity instrument,
  ) {
    final minMidi = frequencyToMidi(instrument.minFrequencyHz);
    final maxMidi = frequencyToMidi(instrument.maxFrequencyHz);

    int shifted = midiNote;

    // Si está por debajo del rango mínimo, subir octavas
    while (shifted < minMidi) {
      shifted += 12;
    }

    // Si está por encima del rango máximo, bajar octavas
    while (shifted > maxMidi) {
      shifted -= 12;
    }

    // Buscar la zona media confortable del instrumento (no los extremos de registro)
    final comfortableMin = minMidi + 3;
    final comfortableMax = maxMidi - 5;

    if (comfortableMax > comfortableMin) {
      // Intentar acercar a la zona media si aún cabe una octava
      if (shifted < comfortableMin && (shifted + 12) <= maxMidi) {
        shifted += 12;
      } else if (shifted > comfortableMax && (shifted - 12) >= minMidi) {
        shifted -= 12;
      }
    }

    return shifted;
  }

  /// Convierte un numero de nota MIDI a frecuencia en Hertz (A4 = 69 = 440 Hz).
  double midiToFrequency(int midiNote) {
    return PitchConverter.midiToFrequency(midiNote);
  }

  /// Convierte una frecuencia en Hertz a numero de nota MIDI redondeado.
  int frequencyToMidi(double frequencyHz) {
    return PitchConverter.tryFrequencyToMidi(
          frequencyHz,
          clampToMidiRange: true,
        ) ??
        60;
  }

  /// Convierte nombre de nota en solfeo, cifrado o aleman a numero MIDI.
  int? noteNameToMidi(String noteName) {
    return PitchConverter.tryNoteNameToMidi(noteName);
  }

  /// Convierte un numero MIDI a nombre de nota canonico en Solfeo (ej. 60 -> "Do4").
  String midiToNoteName(int midiNote) {
    return PitchConverter.midiToSolfege(
      midiNote.clamp(SpelledPitch.minMidi, SpelledPitch.maxMidi),
    );
  }

  /// Genera un consejo biomecánico según la familia del instrumento y registro.
  String generateFamilyBiomechanicsTip({
    required InstrumentProfileEntity instrument,
    required int stepIndex,
    required bool isHighRegister,
    required bool isLowRegister,
  }) {
    switch (instrument.family) {
      case InstrumentFamily.strings:
        if (instrument.id.contains('guitar') ||
            instrument.id.contains('bass')) {
          if (isHighRegister) {
            return 'En trastes agudos, usa la yema del dedo perpendicular al diapasón justo antes del traste para evitar zumbido (fret buzz).';
          }
          if (isLowRegister) {
            return 'En cuerdas graves, pulsa con el pulgar o dedos índice/medio firmes sin estirar la cuerda hacia los lados para no provocar micro-bending.';
          }
          return 'Presiona justo detrás de la barra del traste con la muñeca relajada. Controla la fuerza de pulsación para mantener la afinación estable.';
        } else {
          // Violín, Cello, Contrabajo
          if (isHighRegister) {
            return 'En posiciones altas del diapasón, acerca el punto de contacto del arco hacia el puente (sul ponticello) con menor peso y mayor velocidad.';
          }
          if (isLowRegister) {
            return 'En registros graves, permite que el peso natural del brazo se transfiera a las cerdas del arco sin apretar los dedos izquierdos.';
          }
          return 'Mantén el arco perpendicular a las cuerdas. Verifica la afinación sin trastes ajustando sutilmente la posición del dedo sobre el diapasón.';
        }

      case InstrumentFamily.brass:
        if (isHighRegister) {
          return 'Para notas agudas, incrementa la velocidad del flujo de aire y contrae sutilmente las comisuras sin clavar la boquilla contra los labios.';
        }
        if (isLowRegister) {
          return 'Para notas graves, relaja la abertura labial manteniendo soporte abdominal firme para una vibración amplia y redonda.';
        }
        return 'Inicia con un ataque limpio de lengua ("Ta"). Mantén el soporte diafragmático firme y los hombros completamente relajados.';

      case InstrumentFamily.woodwinds:
        if (isHighRegister) {
          return 'En el registro agudo, proyecta la columna de aire con mayor velocidad y estrecha levemente la embocadura sin morder.';
        }
        if (isLowRegister) {
          return 'En el registro grave, mantén la cavidad bucal amplia como si pronunciaras "O" para evitar que la nota salte al armónico superior.';
        }
        return 'Sostén un flujo de aire constante y homogéneo. Asegúrate de sellar completamente los orificios o llaves sin ejercer fuerza excesiva.';

      case InstrumentFamily.vocals:
        if (isHighRegister) {
          return 'Eleva el velo del paladar y proyecta la resonancia hacia los senos paranasales (máscara) manteniendo la mandíbula caída y relajada.';
        }
        if (isLowRegister) {
          return 'Conecta con la resonancia pectoral sin empujar la laringe hacia abajo. El aire diafragmático sostiene el tono con suavidad.';
        }
        return 'Mantén una postura erguida y respira expandiendo la caja costal inferior. Emite la nota con vocal abierta y articulación relajada.';

      case InstrumentFamily.percussion:
        return 'Controla el punto de ataque y el rebote natural para permitir que el instrumento vibre libremente en su tono fundamental.';
    }
  }

  /// Construye la instrucción pedagógica adaptada.
  String _buildAdaptedInstruction({
    required String originalInstruction,
    required String concertNoteName,
    required String writtenNoteName,
    required bool isTransposing,
    required String instrumentName,
  }) {
    if (isTransposing) {
      return 'Toca la nota escrita $writtenNoteName en tu partitura de $instrumentName (sonará $concertNoteName en tono de concierto) de forma estable.';
    }
    return 'Sostén la nota $concertNoteName en tu $instrumentName de manera continua y centrada en el afinador.';
  }
}
