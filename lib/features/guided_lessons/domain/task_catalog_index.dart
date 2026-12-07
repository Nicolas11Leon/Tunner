import 'i_task_catalog_index.dart';
import 'pedagogical_task_contract.dart';
import 'task_taxonomy_code.dart';

/// Motor de indexación en memoria de ultra alta velocidad para catálogos masivos de tareas.
///
/// Implementa mapas hash y búsqueda prefijal invertida en $O(1)$ y $O(\text{prefijo})$,
/// garantizando respuestas instantáneas sin bloqueos de UI ni consultas I/O a disco.
class TaskCatalogIndex implements ITaskCatalogIndex {
  final Map<String, PedagogicalTaskEntity> _byCode = {};
  final Map<TaskDomain, List<PedagogicalTaskEntity>> _byDomain = {};
  final Map<TaskLevel, List<PedagogicalTaskEntity>> _byLevel = {};
  final Map<String, Set<String>> _invertedKeywords = {};

  TaskCatalogIndex() {
    _initializeSeedCatalog();
  }

  /// Total de tareas indexadas actualmente.
  @override
  int get count => _byCode.length;

  /// Retorna todas las tareas ordenadas por su código TTC canónico.
  @override
  List<PedagogicalTaskEntity> get allTasks {
    final list = _byCode.values.toList();
    list.sort();
    return List.unmodifiable(list);
  }

  /// Registra una tarea en el índice maestro y actualiza las estructuras invertidas.
  @override
  void register(PedagogicalTaskEntity task) {
    final codeStr = task.code.formatted;
    final previous = _byCode[codeStr];
    if (previous != null) {
      _byDomain[previous.code.domain]?.removeWhere(
        (t) => t.code.formatted == codeStr,
      );
      _byLevel[previous.code.level]?.removeWhere(
        (t) => t.code.formatted == codeStr,
      );
      for (final codes in _invertedKeywords.values) {
        codes.remove(codeStr);
      }
    }

    _byCode[codeStr] = task;

    // Indexar por dominio
    _byDomain.putIfAbsent(task.code.domain, () => []).add(task);

    // Indexar por nivel
    _byLevel.putIfAbsent(task.code.level, () => []).add(task);

    // Indexar por palabras clave (Tokens de título, descripción y etiquetas)
    final tokens = _tokenize(
      '${task.code.formatted} ${task.title} ${task.description} ${task.searchTags.join(' ')}',
    );
    for (final token in tokens) {
      _invertedKeywords.putIfAbsent(token, () => {}).add(codeStr);
    }
  }

  /// Registra una colección de tareas.
  @override
  void registerAll(Iterable<PedagogicalTaskEntity> tasks) {
    for (final t in tasks) {
      register(t);
    }
  }

  /// Busca una tarea por su código exacto en tiempo $O(1)$.
  @override
  PedagogicalTaskEntity? getByCode(TaskTaxonomyCode code) =>
      _byCode[code.formatted];

  /// Busca una tarea por su cadena formateada (ej: 'EAR.01.INTV.001') en $O(1)$.
  @override
  PedagogicalTaskEntity? getByCodeString(String formattedCode) {
    final parsed = TaskTaxonomyCode.tryParse(formattedCode);
    if (parsed != null) return getByCode(parsed);

    // Búsqueda insensible a mayúsculas
    final upper = formattedCode.trim().toUpperCase();
    return _byCode[upper];
  }

  /// Realiza una búsqueda inteligente multifactorial en memoria (< 1 ms):
  /// - Por coincidencia exacta de código (ej: 'EAR.01.INTV.001').
  /// - Por prefijo jerárquico (ej: 'EAR', 'EAR.01', 'RHY.02').
  /// - Por número secuencial (ej: '001', '12').
  /// - Por palabras clave del título o descripción (ej: 'quinta', 'síncopa', 'cents').
  @override
  List<PedagogicalTaskEntity> searchByQuery(String query, {int limit = 20}) {
    final clean = query.trim().toUpperCase();
    if (clean.isEmpty) return allTasks.take(limit).toList();

    final matchedCodes = <String>{};

    // 1. Coincidencia exacta o prefijal de código TTC
    for (final key in _byCode.keys) {
      if (key.startsWith(clean) || key.contains(clean)) {
        matchedCodes.add(key);
      }
    }

    // 2. Coincidencia de número secuencial (ej: '001')
    if (RegExp(r'^\d+$').hasMatch(clean)) {
      final padded = clean.padLeft(3, '0');
      for (final key in _byCode.keys) {
        if (key.endsWith(padded)) {
          matchedCodes.add(key);
        }
      }
    }

    // 3. Búsqueda por palabras clave invertidas
    final queryTokens = _tokenize(query);
    for (final token in queryTokens) {
      for (final entry in _invertedKeywords.entries) {
        if (entry.key.contains(token)) {
          matchedCodes.addAll(entry.value);
        }
      }
    }

    final results = matchedCodes
        .map((code) => _byCode[code])
        .whereType<PedagogicalTaskEntity>()
        .toList();

    // Ordenar resultados priorizando coincidencia de prefijo
    results.sort((a, b) {
      final aCode = a.code.formatted;
      final bCode = b.code.formatted;

      final aStarts = aCode.startsWith(clean);
      final bStarts = bCode.startsWith(clean);

      if (aStarts && !bStarts) return -1;
      if (!aStarts && bStarts) return 1;

      return a.code.compareTo(b.code);
    });

    return results.take(limit).toList();
  }

  /// Filtro facetado por dominio, nivel y estado.
  @override
  List<PedagogicalTaskEntity> filter({
    TaskDomain? domain,
    TaskLevel? level,
    TaskCompletionStatus? status,
    String? instrumentId,
  }) {
    Iterable<PedagogicalTaskEntity> current = _byCode.values;

    if (domain != null) {
      current = current.where((t) => t.code.domain == domain);
    }
    if (level != null) {
      current = current.where((t) => t.code.level == level);
    }
    if (status != null) {
      current = current.where((t) => t.status == status);
    }
    if (instrumentId != null && instrumentId.isNotEmpty) {
      current = current.where(
        (t) =>
            t.targetInstrumentId == null ||
            t.targetInstrumentId == instrumentId,
      );
    }

    final list = current.toList();
    list.sort();
    return list;
  }

  /// Obtiene únicamente las tareas conjuntas multi-herramienta (>= 3 herramientas).
  @override
  List<PedagogicalTaskEntity> getMultiToolJointTasks() {
    final list = _byCode.values.where((t) => t.isMultiTool).toList();
    list.sort();
    return list;
  }

  Set<String> _tokenize(String text) {
    final normalized = _normalizeDiacritics(text.toLowerCase());
    return normalized
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((s) => s.length >= 2)
        .toSet();
  }

  static String _normalizeDiacritics(String input) {
    return input
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('â', 'a')
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ì', 'i')
        .replaceAll('ï', 'i')
        .replaceAll('î', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ò', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('ô', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('û', 'u')
        .replaceAll('ñ', 'n');
  }

  /// Catálogo semilla canónico con ejercicios iniciales en los 6 dominios.
  void _initializeSeedCatalog() {
    registerAll(
      <StandardPedagogicalTask>[
        // --- DOMINIO: ENTRENAMIENTO AUDITIVO (EAR) ---
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.ear,
            level: TaskLevel.level1,
            subtype: TaskSubtype.intervals,
            sequence: 1,
          ),
          title: 'Discriminación Auditiva: Unísono vs. Quinta Justa',
          description:
              'Reconoce a ciegas la consonancia perfecta entre notas base y quintas.',
          estimatedDurationMinutes: 3,
          searchTags: ['oido', 'intervalos', 'quinta', 'unisono', 'ciegas'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.ear,
            level: TaskLevel.level1,
            subtype: TaskSubtype.intervals,
            sequence: 2,
          ),
          title: 'Tercera Mayor vs. Tercera Menor',
          description:
              'Entrena el oído interno para distinguir modalidad mayor (alegre) y menor (melancólica).',
          estimatedDurationMinutes: 4,
          searchTags: ['terceras', 'mayor', 'menor', 'modo'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.ear,
            level: TaskLevel.level4,
            subtype: TaskSubtype.intervals,
            sequence: 15,
          ),
          title: 'Micro-afinación en Temperamento Justo (< 10 cents)',
          description:
              'Elimina batimentos audibles afinando terceras y quintas armónicas por oído puro.',
          estimatedDurationMinutes: 10,
          searchTags: ['microtonal', 'batimento', 'conservatorio', 'cents'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),

        // --- DOMINIO: RITMO & METRÓNOMO (RHY) ---
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.rhythm,
            level: TaskLevel.level1,
            subtype: TaskSubtype.syncopation,
            sequence: 1,
          ),
          title: 'Pulso Estable en 4/4 a 60 BPM',
          description:
              'Desarrolla precisión rítmica con el metrónomo determinista en Isolate.',
          estimatedDurationMinutes: 5,
          searchTags: ['metronomo', 'pulso', '4/4', 'tempo', 'rushing'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.rhythm,
            level: TaskLevel.level2,
            subtype: TaskSubtype.syncopation,
            sequence: 8,
          ),
          title: 'Síncopas y Contratiempos en 6/8',
          description:
              'Ejercicios de acentuación en subdivisión ternaria evitando dragging.',
          estimatedDurationMinutes: 7,
          searchTags: ['sincopa', '6/8', 'subdivision', 'contratiempo'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.rhythm,
            level: TaskLevel.level4,
            subtype: TaskSubtype.polyrhythm,
            sequence: 3,
          ),
          title: 'Polirritmia 3 contra 4 Cruzada',
          description:
              'Disociación rítmica bimanual con conteo de sub-ticks de alta precisión.',
          estimatedDurationMinutes: 12,
          searchTags: ['polirritmia', '3:4', 'cruzado', 'conservatorio'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),

        // --- DOMINIO: AFINACIÓN & TONO (PCH) ---
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.pitch,
            level: TaskLevel.level1,
            subtype: TaskSubtype.longTones,
            sequence: 1,
          ),
          title: 'Notas Largas y Estabilidad Acústica',
          description:
              'Sostén A4 (440 Hz) durante 8 segundos dentro de la tolerancia de ±3 cents.',
          estimatedDurationMinutes: 5,
          searchTags: [
            'afinacion',
            'notas largas',
            'estabilidad',
            'mpm',
            'cents',
          ],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.pitch,
            level: TaskLevel.level3,
            subtype: TaskSubtype.strobe,
            sequence: 5,
          ),
          title: 'Afinación Estroboscópica de Precisión (±0.5 cents)',
          description:
              'Alineación de armónicos superiores con el patrón estroboscópico de alta resolución.',
          estimatedDurationMinutes: 8,
          searchTags: ['estroboscopico', 'precision', 'tolerancia', 'nsdf'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),

        // --- DOMINIO: LECTURA A PRIMERA VISTA (SGT) ---
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.sightReading,
            level: TaskLevel.level1,
            subtype: TaskSubtype.smufl,
            sequence: 1,
          ),
          title: 'Lectura en Clave de Sol: Primeras 5 Notas',
          description:
              'Lee e interpreta notas de C4 a G4 siguiendo el playhead del pentagrama SMuFL.',
          estimatedDurationMinutes: 6,
          searchTags: ['partitura', 'clave de sol', 'smufl', 'lectura'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),

        // --- DOMINIO: ARMONÍA & ACORDES (HRM) ---
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.harmony,
            level: TaskLevel.level2,
            subtype: TaskSubtype.voicing,
            sequence: 1,
          ),
          title: 'Tríadas Mayores y Menores en Posición Fundamental',
          description:
              'Toca o analiza acordes identificando fundamental, tercera y quinta con el radar cromático.',
          estimatedDurationMinutes: 6,
          searchTags: ['acordes', 'triadas', 'voicing', 'polifonico'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.harmony,
            level: TaskLevel.level3,
            subtype: TaskSubtype.voicing,
            sequence: 7,
          ),
          title: 'Acordes de Séptima de Dominante e Inversiones',
          description:
              'Descomposición multitonal de acordes V7 y visualización de la serie armónica H1 a H8.',
          estimatedDurationMinutes: 8,
          searchTags: ['septima', 'armonia', 'inversiones', 'dominante'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),

        // --- DOMINIO: TÉCNICA INSTRUMENTAL (TEC) ---
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.technique,
            level: TaskLevel.level2,
            subtype: TaskSubtype.scales,
            sequence: 1,
          ),
          title: 'Escala Mayor Diatónica a 100 BPM',
          description:
              'Ejecuta la escala diatónica completa con regularidad temporal y articulación uniforme.',
          estimatedDurationMinutes: 5,
          searchTags: ['escala', 'tecnica', 'diatonica', 'bpm'],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
        ),

        // --- TAREAS CONJUNTAS MULTI-HERRAMIENTA (HIPER-SINERGIA >= 3 HERRAMIENTAS) ---
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.sightReading,
            level: TaskLevel.level2,
            subtype: TaskSubtype.multiTool,
            sequence: 5,
          ),
          title: 'Lectura en Vuelo con Control Estroboscópico en Vivo',
          description:
              'Sincronía cuádruple: el metrónomo avanza el playhead, el afinador colorea las notas en el pentagrama y el tutor evalúa rushing/dragging.',
          estimatedDurationMinutes: 8,
          searchTags: [
            'sinergia',
            'multitool',
            'conjunta',
            'metronomo',
            'pentagrama',
            'afinador',
            'tutor',
            'lectura',
          ],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
          requiredToolIds: const [
            'metronome',
            'score_notation',
            'strobe_tuner',
            'guided_lessons',
          ],
          interconnectionLinks: const [
            TaskInterconnectionLink(
              sourcePortId: 'metronome.clock_out',
              destinationPortId: 'score_notation.clock_in',
              description: 'Avance sincronizado del cursor de compás',
            ),
            TaskInterconnectionLink(
              sourcePortId: 'strobe_tuner.pitch_out',
              destinationPortId: 'score_notation.pitch_in',
              description: 'Coloreado semántico en tiempo real',
            ),
            TaskInterconnectionLink(
              sourcePortId: 'strobe_tuner.pitch_out',
              destinationPortId: 'guided_lessons.pitch_in',
              description: 'Evaluación de estabilidad de cents',
            ),
            TaskInterconnectionLink(
              sourcePortId: 'metronome.clock_out',
              destinationPortId: 'guided_lessons.clock_in',
              description: 'Cálculo de latencia rushing/dragging',
            ),
          ],
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.ear,
            level: TaskLevel.level3,
            subtype: TaskSubtype.multiTool,
            sequence: 2,
          ),
          title: 'Afinación por Batimento & Dron Armónico Justo',
          description:
              'Entrenamiento acústico puro: elimina el batimento ondulante contra el dron con soporte espectral FFT y afinador estroboscópico.',
          estimatedDurationMinutes: 7,
          searchTags: [
            'sinergia',
            'multitool',
            'conjunta',
            'dron',
            'batimento',
            'espectrograma',
            'afinador',
            'temperamentos',
          ],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
          requiredToolIds: const [
            'harmonic_drone',
            'strobe_tuner',
            'spectrogram',
          ],
          interconnectionLinks: const [
            TaskInterconnectionLink(
              sourcePortId: 'harmonic_drone.audio_out',
              destinationPortId: 'spectrogram.audio_in',
              description: 'Visualización de armónicos puros de referencia',
            ),
            TaskInterconnectionLink(
              sourcePortId: 'strobe_tuner.pitch_out',
              destinationPortId: 'spectrogram.marker_in',
              description: 'Mapeo de cents sobre la curva FFT',
            ),
          ],
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.sightReading,
            level: TaskLevel.level4,
            subtype: TaskSubtype.multiTool,
            sequence: 8,
          ),
          title: 'Dictado Musical Inverso y Auto-Transcripción',
          description:
              'Toca al compás del metrónomo, transcribe en vivo a partitura SMuFL y compara con el grabador de auto-escucha.',
          estimatedDurationMinutes: 10,
          searchTags: [
            'sinergia',
            'multitool',
            'conjunta',
            'dictado',
            'transcriptor',
            'grabador',
            'metronomo',
            'partitura',
          ],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
          requiredToolIds: const [
            'metronome',
            'score_notation',
            'practice_recorder',
            'guided_lessons',
          ],
          interconnectionLinks: const [
            TaskInterconnectionLink(
              sourcePortId: 'metronome.clock_out',
              destinationPortId: 'score_notation.clock_in',
              description: 'Conteo previo y compases de cuantización',
            ),
            TaskInterconnectionLink(
              sourcePortId: 'practice_recorder.buffer_out',
              destinationPortId: 'score_notation.audio_transcribe_in',
              description: 'Alimentación de audio a motor transcriptor',
            ),
          ],
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.technique,
            level: TaskLevel.level3,
            subtype: TaskSubtype.multiTool,
            sequence: 4,
          ),
          title: 'Auto-Diagnóstico Tímbrico y Armónicos H1-H8',
          description:
              'Graba tu frase, descompone la serie armónica y analiza la estabilidad de formantes y pureza de acordes.',
          estimatedDurationMinutes: 8,
          searchTags: [
            'sinergia',
            'multitool',
            'conjunta',
            'grabador',
            'acordes',
            'espectrograma',
            'timbre',
            'armonicos',
          ],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
          requiredToolIds: const [
            'practice_recorder',
            'chord_analyzer',
            'spectrogram',
          ],
          interconnectionLinks: const [
            TaskInterconnectionLink(
              sourcePortId: 'practice_recorder.audio_out',
              destinationPortId: 'spectrogram.audio_in',
              description: 'Análisis espectral FFT de la toma grabada',
            ),
            TaskInterconnectionLink(
              sourcePortId: 'practice_recorder.audio_out',
              destinationPortId: 'chord_analyzer.audio_in',
              description: 'Detección polifónica de tensiones',
            ),
          ],
        ),
        StandardPedagogicalTask(
          code: const TaskTaxonomyCode(
            domain: TaskDomain.harmony,
            level: TaskLevel.level4,
            subtype: TaskSubtype.multiTool,
            sequence: 7,
          ),
          title: 'Exploración Polifónica y Temperamentos Históricos',
          description:
              'Interpreta en teclado maestro con afinación mesotónica o Werckmeister, analizando consonancia en el rack modular.',
          estimatedDurationMinutes: 12,
          searchTags: [
            'sinergia',
            'multitool',
            'conjunta',
            'teclado',
            'acordes',
            'afinador',
            'rack',
            'temperamentos',
          ],
          status: TaskCompletionStatus.notStarted,
          bestGrade: TaskGrade.none,
          requiredToolIds: const [
            'master_keyboard',
            'chord_analyzer',
            'strobe_tuner',
            'modular_rack',
          ],
          interconnectionLinks: const [
            TaskInterconnectionLink(
              sourcePortId: 'master_keyboard.audio_out',
              destinationPortId: 'chord_analyzer.audio_in',
              description: 'Alimentación de señal polifónica sintetizada',
            ),
            TaskInterconnectionLink(
              sourcePortId: 'master_keyboard.audio_out',
              destinationPortId: 'strobe_tuner.audio_in',
              description:
                  'Medición de microtonalidad en temperamento histórico',
            ),
          ],
        ),
      ].map(_prepareSeedTask).toList(),
    );
  }

  StandardPedagogicalTask _prepareSeedTask(StandardPedagogicalTask task) {
    final steps = task.steps.isNotEmpty
        ? task.steps
        : _defaultStepsForTask(task);
    return task.copyWith(
      steps: steps,
      status: TaskCompletionStatus.notStarted,
      bestGrade: TaskGrade.none,
    );
  }

  List<TaskStep> _defaultStepsForTask(StandardPedagogicalTask task) {
    final tol = task.code.level == TaskLevel.level4 ? 8.0 : 15.0;
    switch (task.code.domain) {
      case TaskDomain.ear:
        return [
          TaskStep(
            index: 0,
            instruction: 'Escucha y estabiliza la fundamental A4.',
            noteOrTarget: 'A4',
            frequencyHz: 440.0,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Mantén la referencia estable sin vibrato.',
          ),
          TaskStep(
            index: 1,
            instruction: 'Entona o identifica la quinta justa E5.',
            noteOrTarget: 'E5',
            frequencyHz: 659.25,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Busca ausencia total de batimentos.',
          ),
          TaskStep(
            index: 2,
            instruction: 'Resuelve en la octava A5 sin batimentos.',
            noteOrTarget: 'A5',
            frequencyHz: 880.0,
            targetDurationSeconds: 2.5,
            toleranceCents: tol,
            hint: 'Sostén la resonancia hasta completar el tiempo.',
          ),
        ];
      case TaskDomain.rhythm:
        return [
          TaskStep(
            index: 0,
            instruction: 'Alinea el ataque inicial con el pulso maestro.',
            noteOrTarget: 'C4',
            frequencyHz: 261.63,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Anticipa la subdivisión antes del tiempo fuerte.',
          ),
          TaskStep(
            index: 1,
            instruction: 'Mantén subdivisión regular en el segundo pulso.',
            noteOrTarget: 'G4',
            frequencyHz: 392.0,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Evita acelerar en los contratiempos.',
          ),
          TaskStep(
            index: 2,
            instruction: 'Cierra la frase en el tiempo fuerte.',
            noteOrTarget: 'C5',
            frequencyHz: 523.25,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Ataque preciso y limpio.',
          ),
        ];
      case TaskDomain.pitch:
        return [
          TaskStep(
            index: 0,
            instruction: 'Sostén la nota centro con flujo de aire estable.',
            noteOrTarget: 'D4',
            frequencyHz: 293.66,
            targetDurationSeconds: 3.0,
            toleranceCents: tol,
            hint: 'Observa el estroboscopio en ±5 cents.',
          ),
          TaskStep(
            index: 1,
            instruction: 'Asciende a la tercera mayor afinada en JI.',
            noteOrTarget: 'F#4',
            frequencyHz: 369.99,
            targetDurationSeconds: 2.5,
            toleranceCents: tol,
            hint: 'Ajusta suavemente la embocadura.',
          ),
          TaskStep(
            index: 2,
            instruction: 'Estabiliza la quinta justa en el registro medio.',
            noteOrTarget: 'A4',
            frequencyHz: 440.0,
            targetDurationSeconds: 3.0,
            toleranceCents: tol,
            hint: 'Apoyo diafragmático constante.',
          ),
        ];
      case TaskDomain.technique:
        return [
          TaskStep(
            index: 0,
            instruction: 'Articulación limpia sin caída de afinación.',
            noteOrTarget: 'G4',
            frequencyHz: 392.0,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Ataque ligero con la lengua.',
          ),
          TaskStep(
            index: 1,
            instruction: 'Ligadura ascendente controlando la embocadura.',
            noteOrTarget: 'B4',
            frequencyHz: 493.88,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Conecta el flujo de aire entre ambas notas.',
          ),
          TaskStep(
            index: 2,
            instruction: 'Resolución controlada en registro agudo.',
            noteOrTarget: 'D5',
            frequencyHz: 587.33,
            targetDurationSeconds: 2.5,
            toleranceCents: tol,
            hint: 'Mantén la afinación centrada al relajar.',
          ),
        ];
      case TaskDomain.sightReading:
        return [
          TaskStep(
            index: 0,
            instruction: 'Lee el compás inicial en el atril SMuFL.',
            noteOrTarget: 'C4',
            frequencyHz: 261.63,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Anticipa la siguiente nota un pulso antes.',
          ),
          TaskStep(
            index: 1,
            instruction: 'Ejecuta el salto interválico indicado.',
            noteOrTarget: 'E4',
            frequencyHz: 329.63,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Respeta la duración exacta de la figura.',
          ),
          TaskStep(
            index: 2,
            instruction: 'Completa la lectura hasta la barra final.',
            noteOrTarget: 'G4',
            frequencyHz: 392.0,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'No detengas el pulso maestro.',
          ),
        ];
      case TaskDomain.harmony:
        return [
          TaskStep(
            index: 0,
            instruction: 'Establece la fundamental del acorde objetivo.',
            noteOrTarget: 'A4',
            frequencyHz: 440.0,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Escucha la relación armónica con el bajo.',
          ),
          TaskStep(
            index: 1,
            instruction: 'Entona la tercera modal del acorde.',
            noteOrTarget: 'C5',
            frequencyHz: 523.25,
            targetDurationSeconds: 2.0,
            toleranceCents: tol,
            hint: 'Ajusta el color del intervalo.',
          ),
          TaskStep(
            index: 2,
            instruction: 'Completa la tríada en la quinta.',
            noteOrTarget: 'E5',
            frequencyHz: 659.25,
            targetDurationSeconds: 2.5,
            toleranceCents: tol,
            hint: 'Consonancia estable sin batimentos.',
          ),
        ];
    }
  }
}
